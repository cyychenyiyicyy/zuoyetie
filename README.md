# 作业帖（Zuoyetie）

独立跨平台原生教室大屏每日作业看板，采用 **Flutter 3.50+ / Clean Architecture / Riverpod** 全面重构，彻底脱离原 ClassTool Electron 单文件 HTML 架构，首批支持 **Linux（统信 UOS 20 / Debian 10+）** 与 **Windows**。

完整架构与性能设计说明见 [ARCHITECTURE.md](ARCHITECTURE.md)。

---

## 1.2 使用指南

- 教室触屏录入时，点「添加作业」选科目和作业本。点数字和短横线可录入连续页码，点「页码」切换序号，按住退格键清空。「快捷内容」中有常用要求和历史页码。课时本可以直接选章节和课时，也可以点选课时号。
- 截止时间、备注和题号通过弹窗点选，点选后按「应用」。从右上角更多菜单可连续添加或进入自定义作业。点「已添加」可修改、删除同科作业。
- **设置 → 卡片样式 → 设计卡片 → 贴纸** 可添加内置插画或多选 PNG、WebP、JPG。每张卡最多 16 张贴纸，单张原图不超过 15 MB。贴纸会缩至最长边不超过 400 像素，透明背景保留。默认靠右留白，可通过「为贴纸留出右侧空间」关闭。拖动图片移动位置，拖右下角缩放，点缩略图选择被遮挡的贴纸，还能旋转、调透明度、复制、调整前后次序和移除。点「保存样式」后对本科目生效。


- 打开 **设置 → 科目与作业本**，新增科目或修改名称、简称、配色和图标。删除后停止在轮盘显示，历史记录保留，可展开「已删除科目」恢复。至少保留一个科目。
- 点 **作业本设置** 管理当前科目的页码本、课时本及高频任务词。调整顺序后按手动顺序显示。无教材目录的科目可点选课时号。重命名只影响此后的快捷选项。
- 打开 **设置 → 卡片样式 → 设计卡片**，选择主题贴纸或本地图片，调整底色、强调色、圆角、内边距、间距和阴影。在预览中拖动元素，或通过右侧列表调整可见性、坐标、宽度、大小、颜色、对齐、粗细、不透明度和层次。作业字段按每条作业重复，位置相对各行独立计算。保存后应用到看板与 PNG，取消则保留原样。
- 卡片默认按文字宽度排版。科目、作业本和备注共用左边线，页码跟随书名，数量与截止时间靠右。旧版手动布局保留。点「自动排版」恢复默认对齐与字段位置，保留图片、贴纸、配色、字号和显隐设置，确认后再保存。
- 本地背景图和贴纸随 JSON 备份导出。云同步仅包含布局、科目和主题等数据，排除图片内容。合并时已有本地自定义设置优先。旧客户端可能无法识别自定义科目，升级前请备份。
- 宣传片图标源文件为 `assets/icons/brand.svg`。准备好 @resvg/resvg-js 2.6.2 后运行 `node tool/export_icons.cjs` 可导出应用、托盘及安装包图标。

## 核心特性

| 模块 | 能力说明 |
|---|---|
| **三列自适应看板** | LPT 贪心三列平衡 + 解析式 `autoFit`（0.75–1.0）防溢出、白板（浅色）/ 黑板（深色）双主题（深色白色图标 + 浅色科目色图标）、统一纸张卡片 + 20 套外置 WebP 主题与贴纸、按截止紧迫度自动高亮、AI 推荐完成顺序卡 |
| **极速录入体验** | 底部固定像素三段式希沃风工具栏、原地不动的双环选科菜单（每组十科双同心弧 + 弹射动效）、两步快捷向导（模式 A 页码/序号键盘 + 智能续页、模式 B 9 科 250 课时目录与上次/下一课标记、模式 C 分科智能组合、120 题号多条款备注器）+ 自定义编辑 + 7 秒撤销 |
| **原生流畅优化** | Linux 入口默认关闭 Impeller 强制 Skia（规避无 GPU 教室机软渲染劣化，支持 `ZUOYETIE_IMPELLER=1` 覆写）；字号滑杆拖动零落盘、松手提交；每张卡片独立 `RepaintBoundary` 隔离重绘；全部弹窗采用磨砂透底遮罩 |
| **桌面壳与单窗小窗** | 单窗无缝变形为无边框置顶紧凑小窗（记忆位置尺寸、9–18px 二分自适应免滚动条、可一键还原）；系统托盘常驻、单实例保护、全屏切换、Windows/Linux 开机后台静默自启（`--background`） |
| **平滑数据兼容** | 向后读取 `data.json` v1 格式与原子写盘（`.tmp` → `.bak` → rename）；首次启动自动从旧版 `Class Tool` / `作业贴` 目录只读迁移历史作业 |
| **云同步与分享** | Gitee v5 双层 Base64 云同步（5 分钟防抖自动上传 + 每日快照 + 仅增量合并，与网页版互通）、脱敏 JSON 备份导入导出、Markdown 导出、原生 `RepaintBoundary` 2x 高清 PNG 分享图导出 |
| **贴云 AI 与 24/7 实验室** | 贴云 6 位授权码激活、ASR/LLM 自由路由（贴云 / MiniMax BYOK / 自定义 OpenAI 兼容）、全局语音输入、AI 口述拆解、全天课堂监听（完整 Dart 重写 80Hz HPF + 16kHz VAD DSP + 严格防幻觉原话/数字校验） |
| **签名更新与热更** | 纯 Dart Ed25519 签名校验（沿用 `KEYRING k1`）检测原生整包新版本，同时支持教材课时目录与素材静默云端热更至 `hot_assets/` |

---

## 本地开发与验证

需要 **Flutter Stable 3.50.1+**（Dart 3.14+）：

```bash
# 1. 安装依赖与静态检查
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test

# 2. 本地无依赖结构与资产契约自检
node tool/verify_project.cjs

# 3. 运行桌面端
flutter run -d windows
flutter run -d linux
```

> **Windows 提示**：若将 Flutter SDK 放在工作区低完整性目录内，Windows 可能会以 `0xC0000142` 阻止 `dart.exe` 初始化；建议将 Flutter SDK 安装在标准目录（如 `C:\flutter`）并加入 `PATH`，或直接通过 [Desktop CI](.github/workflows/desktop-ci.yml) 在云端运行全量检查、Debian 10（glibc ≤ 2.28）`.deb` 打包与 Windows x64 构建。

---

## 发布与 CI 闸门

[.github/workflows/desktop-ci.yml](.github/workflows/desktop-ci.yml) 自动执行三道流水线：

1. `analyze-and-test`：`flutter analyze` + `flutter test` + 真实字体截图；
2. `build-linux-uos20`：在 `debian:buster` 容器构建 Linux Release，对主程序与所有 `.so` 执行 `objdump -T` **GLIBC ≤ 2.28 硬闸门校验**，并打包 `xz` 压缩的 UOS 20 兼容 `.deb`；
3. `build-windows`：在 `windows-latest` 构建 Windows x64 Release 压缩包及 SHA-256 校验文件。

feature/card-studio 分支复用 preview-latest 预发布附件。文件名包含本次运行编号与重试序号，截图打包为 ZIP，保留旧附件。
