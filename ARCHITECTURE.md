# 作业帖（Zuoyetie）底层架构设计

本项目是原 ClassTool 作业帖（`projects/yitie`）完全独立出来的跨平台 Flutter 原生重构版本，彻底摆脱 Electron + 单文件 ES5 HTML 历史包袱，全面支持 **Linux（x64 主流发行版）** 与 **Windows**，并保持向 macOS / Android / iOS 扩展的清晰分层。

---

## 1. 架构分层（Clean Architecture + Riverpod）

```
lib/
├── core/            # 无外部依赖的纯基础层：常量、10 科配置、20 套气泡主题、MD3 Token、日期与页码解析器
├── domain/          # 领域实体（与现有 data.json 100% 兼容）+ Repository 抽象接口
├── data/            # 数据与平台实现：原子落盘 + ClassTool 旧数据迁移、教材/热更资源、HTTPS 版本化快照 同步、贴云/BYOK AI、16kHz VAD DSP、Ed25519 签名更新
├── application/     # 业务编排与状态管理（Riverpod）：看板控制器、LPT 平衡算法、单窗小窗切换与托盘/自启、AI Lab 24/7 状态机、更新调度
└── presentation/    # 纯 Flutter 原生视图：三列看板、冬日飘雪 CustomPainter、固定像素三段底栏、双环选科菜单、两步/四步录入向导、紧凑小窗模式、设置/统计/AI 对话框
```

依赖方向严格单向：`presentation -> application -> domain <- data`，所有跨层交互通过 `domain/repositories/` 接口解耦，确保核心业务逻辑、LPT 布局求解、VAD DSP 与 作业服务端/AI协议均可脱离 UI 做高速单元测试。

---

## 2. 针对实测瓶颈的流畅度设计

结合《作业帖 Flutter 原生重构可行性评估》中的实测结论，本项目在底层做了五项硬性性能设计：

1. **Linux 默认 Skia 渲染（规避无 GPU 软渲染劣化）**
   - `linux/runner/my_application.cc` 默认调用 `fl_dart_project_set_enable_impeller(project, FALSE)`，仅当环境变量 `ZUOYETIE_IMPELLER=1` 时启用 Impeller，避免教室无 GPU 机器（Mesa llvmpipe / SwiftShader）上的首屏与帧率回退（Flutter issue #196193）。
2. **字号调节零落盘、零整树重排**
   - 拖动底栏字号滑杆时仅更新局部 `ValueNotifier<double>` 预览，**松手（`onChangeEnd`）** 才持久化 `prefs.scale` 并触发 LPT 重算；将原版约 5 fps 的拖动卡顿彻底消除。
3. **独立 `RepaintBoundary` 图层隔离**
   - 每个科目卡片、底栏均包裹独立 `RepaintBoundary`，局部刷新或编辑单科不会波及整屏重绘；弹窗采用半透明磨砂遮罩叠加于主看板之上。
4. **纯代码矢量主题绘制（零外部纹理依赖）**
   - 20 套气泡主题与圣诞树冬日主题全部采用 Flutter Canvas 纯代码矢量绘制并配合 `RepaintBoundary` 缓存，彻底移除了历史 `assets/bg-tex/*.webp` 外部图片资源。
5. **所有弹窗与重模块懒加载**
   - 设置、背景市场、本周总览、日历、长按口述、AI 识别 均为打开时按需挂载，不拖慢启动首屏。

---

## 3. 桌面壳与运维演进策略

- **单窗紧凑置顶小窗**：弃用 Linux 端不稳定的原生多窗口方案，点击「小窗模式」时主窗口平滑收缩为无边框置顶紧凑窗口（`260×380` 起，记忆上次位置与尺寸，支持 9–18px 二分自适应免滚动条排版），一键还原大屏看板，跨平台零崩。
- **数据 100% 平滑接管**：应用优先读写独立数据目录 `<userData>/zuoyetie/data/data.json`（原子写入 `.tmp` → `.bak` → rename）；首次启动若本目录为空，自动探测并只读迁移旧版 `Class Tool/data/data.json` 或 `作业贴/data/data.json`，原目录数据零破坏。
- **整包签名更新 + 素材/目录数据热更**：
  - 原生二进制走跨平台 Release 整包更新，2.0 起使用 Ed25519 公钥（`KEYRING k2`）与规范签名校验；
  - 教材课时目录、卡片主题、话术配置支持下载至 `<userData>/zuoyetie/hot_assets/` 覆盖内置资源，实现轻量内容热更。
- **Linux 全发行版兼容（glibc 2.28）CI 硬闸门**：
  - `.github/workflows/desktop-ci.yml` 的 Linux 构建任务在 Debian 10 兼容环境构建，并对最终二进制及所有 `.so` 执行 `objdump -T` 检查，任何超过 `GLIBC_2.28` 的符号立即阻断发布；同时产出通用 `.deb` 安装包与跨发行版 `.tar.gz` 便携包。
