<div align="center">

<img src="assets/icons/icon256.png" alt="Zuoyetie Logo" width="108" height="108" />

# 作业帖 · Zuoyetie

**专为教室大屏打造的跨平台原生每日作业看板**

采用 **Flutter 3.50+ · Skia · Clean Architecture · Riverpod** 原生构建  
离线优先 · 触屏极速录入 · 自由卡片贴纸 · 多 Provider AI 语音辅助 · 支持 Windows 与全部主流 Linux 发行版

<p>
  <a href="https://github.com/cyychenyiyicyy/zuoyetie/releases/latest">
    <img src="https://img.shields.io/github/v/release/cyychenyiyicyy/zuoyetie?style=flat-square&color=2E7D52&label=Release" alt="Latest Release" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-GPL--3.0%20%2B%20Plugin%20Exception-0E7490?style=flat-square" alt="GPL-3.0 + Plugin Exception" />
  </a>
  <a href="https://github.com/cyychenyiyicyy/zuoyetie/actions/workflows/desktop-ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/cyychenyiyicyy/zuoyetie/desktop-ci.yml?branch=main&style=flat-square&label=Desktop%20CI" alt="Desktop CI" />
  </a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Linux-3B82F6?style=flat-square" alt="Platforms" />
  <img src="https://img.shields.io/badge/Flutter-3.50%2B-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter 3.50+" />
</p>

[核心亮点](#核心亮点) · [界面预览](#界面预览) · [下载与安装](#下载与安装) · [AI 与云端配置](#ai-与云端配置) · [快捷键](#快捷键一览) · [从源码构建](#从源码构建) · [开源协议](#开源协议)

</div>

---

## 配套仓库

| 项目 | 用途 | 许可证（v2.0.0+） |
| --- | --- | --- |
| [Android 手机端](https://github.com/cyychenyiyicyy/zuoyetie-android) | 局域网 HTTP / HTTPS 接入集控多班级、查看/编辑作业、缺交登记与公告 | GPL-3.0 + 插件例外 |
| [集控中心服务端](https://github.com/cyychenyiyicyy/zuoyetie-server) | 高性能 SQLite 集控服务器、MD3 管理后台、大屏网页看板 `/` 与手机网页 `/m/`、一行命令部署与签名更新分发 | AGPL-3.0 |
| [开源插件 SDK & AI Skill](plugins-sdk/README.md) | `@zuoyetie/plugin-sdk` v2.0、15 项现行严格只读权限（+2 项预留权限）、28+ MD3 组件、脚手架/校验/打包 CLI 与标准 `SKILL.md` | MIT |

主仓库的 companions 目录通过 Git 子模块固定兼容版本。两项配套项目独立构建和发布。只开发桌面端时无需下载子模块。

- **集控模式（学校/机构推荐）**：在「设置 → 集控中心」通过 **6 位配对码（后台一键审批）、`ZYT1:` 一键粘贴码、服务地址选班绑定或零接触 `enrollment.json`** 接入集控服务器；接入后顶栏显示学校/服务名称与班级，**AI 与云同步自动接管锁定**，支持顶部滚动公告条、即时弹窗通知、三层策略锁定、远程插件分发以及**集控服务器缓存加速的强制/指定版本更新**。
- **独立模式（单机/个人）**：未加入集控时，可在「设置 → 作业同步」自由使用 **WebDAV 通用云同步**（坚果云 / Nextcloud / AList / NAS）或旧版服务端，并在「设置 → AI 接入」自配多 Provider 接口。

长按「添加作业」开始口述，松开后自动转写并显示可编辑的识别结果，确认后才添加。全天模式在功能区「AI 识别」内单独开启。更新及许可移至「关于」。

## 这是什么

**作业帖（Zuoyetie）** 是一款面向教室希沃白板、多媒体一体机与日常桌面端设计的**开源原生每日作业看板**。

它彻底告别浏览器标签页和卡顿的单页壳，针对教室真实触屏场景打磨交互：老师和课代表无需打字即可在几秒内点选科目、作业本、页码或教材课时并自动排布上墙；全屏展示清晰护眼，一键切换置顶小窗，同时支持自配 OpenAI 兼容多模型接口或自部署云端服务实现口述拆解与全天课堂自动识别。

---

## 插件设置页与后台服务

桌面插件可以在设置侧栏注册多个独立页面，运行常驻 Node 服务，通过事件和命令与界面联动。可从 [自习时钟](plugins-sdk/examples/study-clock/manifest.json) 开始，具体步骤见 [开发指南](plugins-sdk/services.md)。本地运行脚本和后台服务需要分别授权。

## 主题设计器与主题包

桌面端打开 **设置 → 显示与外观 → 设计主题**，可以画线、拖动作业卡位、编辑源码和播放动画。也可以通过 **导入主题包** 打开本地 `.zytheme` 或 `.json`，预览后确认应用。主题保存在本机，随时可以导出分享，切换主题会保留卡片工坊的设计。

- [暖冬圣诞](assets/themes/christmas.zytheme) 使用普通路径、分组、渐变、重复和动画绘制村庄、松树与灯串。选择内置包后点 **导出模板** 即可获得可修改的副本。
- [深空轨道](docs/orbital.zytheme) 使用同一套画布工具绘制行星与绕行的卫星，作业卡片分布在轨道周围。
- [海玻璃](docs/sea-glass.zytheme) 保留自动分栏，按科目设置卡片配色。

[主题包设计指南](docs/theme-packs.md) 包含一份可直接导入的风筝示例和完整字段说明。

## 界面预览

推送到 `main` 只运行验证与构建。预览构建仅保存为 CI 产物，不进入应用更新通道。下方图片取自最近上传的预览，可能早于当前源码。

<table>
  <tr>
    <td align="center" width="50%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/01-board-light.png" alt="白板浅色模式" />
      <br />
      <sub><b>白板（浅色）看板</b> · 三列 LPT 自适应平衡 + 气泡主题卡片</sub>
    </td>
    <td align="center" width="50%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/02-board-dark.png" alt="黑板深色模式" />
      <br />
      <sub><b>黑板（深色）看板</b> · 低眩光教室板面 + 紧迫截止高亮</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/04-dual-ring.png" alt="双环选科轮盘" />
      <br />
      <sub><b>原地双环选科轮盘</b> · 十科双同心弧弹射 + 零黑屏遮罩</sub>
    </td>
    <td align="center" width="50%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/13-card-studio.png" alt="分科卡片工坊" />
      <br />
      <sub><b>分科卡片工坊</b> · 拖拽排版、底色强调色、文字对齐自定义</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>展开查看更多界面截图（少量作业优化 / 作业同步及 AI 接入 / 自由贴纸 / 置顶小窗）</b></summary>
<br />
<table>
  <tr>
    <td align="center" width="50%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/33-sparse-board.png" alt="少科满高自适应看板" />
      <br />
      <sub><b>少科满高自适应看板</b> · 按原版列平衡撑满垂直区域 + 适度宽幅与放大</sub>
    </td>
    <td align="center" width="50%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/19-cloud.png" alt="作业同步" />
      <br />
      <sub><b>作业同步</b> · 和手机共用服务端地址与授权码</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%"><img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/37-ai-settings.png" alt="AI 接入" /><br /><sub><b>AI 接入</b> · 选择自配接口或使用服务端</sub></td>
    <td align="center" width="50%"><img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/17-ai-entry.png" alt="识别结果" /><br /><sub><b>口述作业</b> · 按住说话，松开后核对、编辑和确认</sub></td>
  </tr>
  <tr>
    <td align="center" width="62%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/22-stickers.png" alt="自由贴纸与本地图片" />
      <br />
      <sub><b>贴纸图层</b> · 统一管理主题贴纸与本地图片，手柄缩放和旋转</sub>
    </td>
    <td align="center" width="38%">
      <img src="https://github.com/cyychenyiyicyy/zuoyetie/releases/download/preview-latest/07-mini-window.png" alt="紧凑置顶小窗" width="260" />
      <br />
      <sub><b>单窗无缝小窗置顶</b> · 讲评课件时浮于顶层，字号二分自适应</sub>
    </td>
  </tr>
</table>
</details>

---

## 核心亮点

| 模块 | 能力说明 |
|---|---|
| **满高列平衡看板** | 延续原版 ClassTool 列平衡核心算法：**无论 1 科还是 9 科，卡片均按内容权重比例撑满看板高度**，消除底部空白；多科三列 LPT 贪心均衡 + 解析式 `autoFit` 防溢出，卡片超长时内部平滑滚动 |
| **触屏极速录入** | 底部固定像素三段式希沃风工具栏 + 双环选科轮盘；内置 **9 科 250 课时教材目录**、数字页码键盘与智能续页、120 题号备注构建器；主页直达 **「自定义填写作业」**，单按钮即可在页码 / 序号 / 自己填写间轮换并保留草稿 |
| **自由卡片与贴纸工坊** | 内置 20 套程序绘制的气泡主题与插画；每科支持独立设计底色、圆角、阴影、字段布局与最多 **16 张本地透明贴纸**（拖动、缩放、旋转、图层排序与右侧文字避让） |
| **双方案灵活 AI 接入** | **方案一（自配多 Provider）**：填写多个 OpenAI 兼容 LLM 与 ASR 接口密钥，支持顺序调整，**当首选模型不可用时自动顺延切换至下一个 Provider**，支持 JSON 一键导入导出；**方案二（自部署云端）**：填写自部署服务器地址与授权码，无私有硬编码依赖 |
| **应用内更新与加速下载** | 内置 GitHub Releases 检查更新，仅接收签名正式版，支持 **「加速下载」**（多加速节点自动轮询并支持自定义加速前缀，异常自动回退直连），支持应用内流式进度下载、自动 SHA-256 校验与一键启动安装 |
| **24/7 课堂 AI 识别** | 纯 Dart 实时音频流水线（80Hz 高通滤波 + 16kHz VAD 语音活动检测），配合严格**防幻觉原话与数字落地校验**，过滤收发卷等非作业口令，自动整理上墙 |
| **无边框壳与单窗小窗** | 隐藏系统原生标题栏，采用沉浸式可拖拽顶栏与右上角自绘最小化 / 最大化 / 关闭按钮；支持单窗无缝变形为置顶小窗（记忆位置尺寸、9–18px 二分自适应）、系统托盘常驻、单实例保护与开机前台自启 |
| **全 Linux 与老旧硬件友好** | Linux 默认关闭 Impeller 强制 **Skia 渲染**（兼容老旧核显/软渲染，支持 `ZUOYETIE_IMPELLER=1` 覆写）；基于 `GLIBC ≤ 2.28` 兼容基线构建，同时提供通用 `.deb` 与跨发行版 `.tar.gz` 便携包 |
| **隐私优先与数据互通** | 完全离线可用；本机使用日志**默认关闭**且仅存本地、绝不上传；支持原子写盘、脱敏 JSON 备份、Markdown / 2x 高清 PNG 分享图导出与 服务端同步 |

---

## 下载与安装

前往 [**GitHub Releases**](https://github.com/cyychenyiyicyy/zuoyetie/releases/latest) 下载对应平台的正式安装包：

| 平台 | 推荐安装包 | 安装与升级说明 |
|---|---|---|
| **Windows 10 / 11 (x64)** | `Zuoyetie-x.y.z-Setup-x64.exe` | 双击一键安装至当前用户 `LocalAppData\Programs\Zuoyetie`，无需管理员权限；覆盖升级前请先从托盘退出，卸载时自动保留历史作业与设置 |
| **Linux x64（Debian / Ubuntu / Mint / Deepin 等）** | `zuoyetie_x.y.z_amd64.deb` | 包含 EGL、OpenGL、中文字体和录音工具的依赖声明。联网执行 `sudo apt install ./zuoyetie_*.deb` |
| **Linux x64（Fedora / Arch / openSUSE 及任意发行版）** | `Zuoyetie-x.y.z-linux-x64.tar.gz` | 通用免安装便携包，解压后直接运行 `./zuoyetie`，或运行 `./install.sh` 注册桌面图标到 `~/.local` |

> [!TIP]
> **首次使用引导**：初次启动会展示可跳过的开屏 Logo 动画，随后通过四步引导自由选择常用科目、配置作业本与常用词、预览浅/深色主题与字号。已有旧版 `Class Tool` / `作业贴` 数据的电脑将自动只读迁移历史作业。

---

## 从 2.0 开始更新

> [!IMPORTANT]
> **v1.9 及更早版本无法通过集控推送自动升至 2.0**：旧版不具备用户目录迁移与静默更新能力。从旧版进入 2.0 时，每台教室机须先人工安装一次（Linux 运行 `sudo apt install ./zuoyetie_*.deb` 或由普通用户执行集控一行安装脚本 `install.sh`；Windows 运行标准用户安装包或一行脚本 `install.ps1`）。进入 2.0 后才具备免密用户目录静默更新与自动回滚能力。

进入 2.0 后，关于页选择“检查更新”再点“立即更新并自动重启”。界面显示下载来源、字节数、速度、校验及切换阶段，下载中可取消（若集控已锁定设置或关闭更新，则由管理员统一控制）。Linux 只使用 tar.gz，Windows 只使用 ZIP。deb 和 Setup 仅用于首次部署。

Linux 版将新版解压到当前用户目录，校验通过才切换到 `~/.local/share/zuoyetie/app`。从 /opt 启动的 2.0 在首次成功更新时迁移，保留旧版作为 app.prev，配置和作业仍在原用户配置目录。原系统包不自动卸载。新版本启动后需在 90 秒内完成进程启动并存活超过 3 秒后写入健康标记，否则更新助手尝试回退并重启旧版；同一坏包回滚后会自动抑制重试，直到管理员撤回或更换安装包。Windows 在当前用户的应用目录旁保留上一版（不含进程退出后的系统级崩溃看门狗，且仅在首次启动校验期内自动回退）。

集控启用“最新版本”或指定版本后，每次启动读取学校签名策略。默认在启动后 30 分钟空闲窗口内尝试静默安装；「立即静默更新」与「指定时段」均需满足允许重启时段且无人操作。下载慢、用户已开始操作或策略被撤回时暂缓，未完成的更新不会强制退出看板。可在集控设置查看进度与结果。桌面端和服务端应配套升级，旧服务端不提供完整签名时客户端拒绝新指令。2.0 起公开更新使用新的 `k2` 公钥验签（旧版 v1.9.0 客户端需先人工安装一次 2.0），正式构建由 CI 的 `UPDATE_SIGNING_KEY` 提供对应 Ed25519 PEM 私钥，缺失或不匹配时停止发布。

参见 [2.0 验证记录与试点条件](PILOT-2.0.md)。真机验证与一周单班试点通过前不发布 2.0。

## 统信 UOS 20 启动兼容

Linux 安装包和便携包面向 x86-64。UOS 20 默认使用 Flutter 软件渲染并保留托盘。若启动 20 秒内异常退出，程序会用系统窗口、无托盘的兼容模式重试，最后尝试 Mesa 软件渲染。兼容模式会显示主窗口，即使开机参数带有 `--background`，关闭窗口时直接退出。

可在桌面快捷菜单中选择「兼容模式」，或运行 `zuoyetie --safe-mode`。若已运行，请先从托盘彻底退出。便携版使用 `./zuoyetie --safe-mode`。设定 `FLUTTER_LINUX_RENDERER=opengl` 可手动测试原始渲染路径。

启动异常时，最近一次失败的退出码、渲染模式、系统版本和依赖信息会保存在 `$XDG_STATE_HOME/zuoyetie/startup.log`，默认路径为 `~/.local/state/zuoyetie/startup.log`。日志不记录命令行参数、作业内容或授权码，不会上传。

## 网页版与启动设置

v2.0 起已移除旧版 Flutter Web 入口，所有浏览器访问统一由集控服务器内置提供：
- 教室/电脑大屏访问服务端根路径 `/`（标准 MD3 大屏看板）
- 手机/家长浏览器访问 `/m/`（在线界面，采用与安卓相同的看板和登记分区，且不含管理后台入口）

桌面「设置 → 显示与外观」可配置 **开机自动启动（前台展示）** 与 **启动时窗口状态**（普通窗口 / 最大化 / 全屏，内置 Linux 冷启动最大化尺寸自检纠正与小窗记忆恢复）。集控模式下还可由信息老师统一开启全校前台自启与窗口策略。

## AI 与云端配置

打开 **设置 → AI 接入**，可在两种方案间自由切换：

### 方案一：自配接口（多 Provider + 顺序自动降级 + JSON 导入）

1. 分别添加任意数量的 **OpenAI 兼容大语言模型（LLM）** 与 **语音识别（ASR）** 接口（内置 DeepSeek、OpenAI、硅基流动、Groq、MiniMax、Ollama 本地等一键填充模板）。
2. 通过列表右侧的 **上移 / 下移** 按钮调整优先级（`#1 优先` → `#2 备选` → `#3 备选`），运行时若靠前的模型限流、超时或返回异常，系统将**自动顺延尝试下一个已启用的 Provider**。
3. 支持点击 **「更多选项 → 导入 JSON 配置」** 批量导入，配置文件格式如下：

```json
{
  "ai": {
    "mode": "providers",
    "speech": 1,
    "llmProviders": [
      {
        "name": "DeepSeek 主线路",
        "baseUrl": "https://api.deepseek.com",
        "apiKey": "sk-your-deepseek-key",
        "model": "deepseek-chat",
        "enabled": true
      },
      {
        "name": "OpenAI 备用线路",
        "baseUrl": "https://api.openai.com/v1",
        "apiKey": "sk-your-openai-key",
        "model": "gpt-4o-mini",
        "enabled": true
      }
    ],
    "asrProviders": [
      {
        "name": "OpenAI Whisper",
        "baseUrl": "https://api.openai.com/v1",
        "apiKey": "sk-your-openai-key",
        "model": "whisper-1",
        "endpointPath": "/v1/audio/transcriptions",
        "enabled": true
      }
    ]
  }
}
```

### 方案二：自部署云端服务

如果你在学校或个人服务器部署了作业帖代理后端，在「设置 → AI 接入」选择 **「使用服务端」**。若已连接作业同步，可点「填入作业同步的地址和授权码」，检查后保存。也可独立填写以下两项。
- **服务端地址**，例如 `https://homework.example.org`
- **授权码**，支持通过 `/v1/activate` 换取授权令牌，也支持服务端直接校验 Bearer 授权码。

> [!NOTE]
> 作业同步不会上传本机保存的 AI 配置。导出作业备份会剔除密钥。单独导出的 AI 配置可能包含凭证，请妥善保管。

---

## 快捷键一览

| 快捷键 | 功能 |
|---|---|
| `N` | 展开 / 收起双环选科轮盘 |
| `←` / `→` | 切换前一天 / 后一天作业 |
| `T` | 一键回到今天 |
| `D` | 循环切换白板、黑板、暖冬圣诞和本机主题包 |
| `F` 或 `F11` | 切换全屏 / 窗口模式 |
| `+` / `-` | 微调整屏看板字号缩放（80%–180%） |
| `Esc` | 关闭当前轮盘或浮层 |

---

## 从源码构建

### 环境要求

- **Flutter Stable 3.50.1+**（Dart 3.13+）
- **Windows**：Visual Studio 2022（Desktop development with C++），打包安装器需 Inno Setup 6
- **Linux**：`clang`、`cmake`、`ninja-build`、`pkg-config`、`libgtk-3-dev`、`libx11-dev`、`libxi-dev`、`liblzma-dev`

### 开发与测试命令

```bash
# 1. 克隆仓库并安装依赖
git clone https://github.com/cyychenyiyicyy/zuoyetie.git
cd zuoyetie
flutter pub get

# 2. 静态检查、单元测试与结构契约自检
flutter analyze
flutter test
node tool/verify_project.cjs

# 3. 运行桌面端
flutter run -d windows
flutter run -d linux

# 4. 构建 Release 产物
flutter build windows --release
flutter build linux --release
```

更多分层架构、渲染优化与持久化设计细节请参阅 [ARCHITECTURE.md](ARCHITECTURE.md)。

---

Deb 包由 Actions 在 Debian 10、Debian 12 和 Ubuntu 24.04 最小容器中安装，禁用推荐依赖后逐个检查可执行文件及共享库，再通过 Xvfb 验证默认、Flutter 软件渲染和无托盘兼容模式下的首帧与窗口可见性。使用语音功能时需要麦克风以及可用的 PulseAudio 或 PipeWire Pulse 服务。

## CI 自动化与质量闸门

项目通过 [Desktop CI](.github/workflows/desktop-ci.yml) 在每次提交与正式发版时自动执行三道验证：

1. **`analyze-and-test`**：运行严格模式 `flutter analyze`、`flutter test` 与真实 Noto CJK 字体 UI 回归截图渲染。
2. **`build-linux`**：在低版本 glibc 兼容容器内编译 Linux Release，对主程序与所有 `.so` 执行 `objdump -T` **`GLIBC ≤ 2.28` 硬闸门检查**，并打包通用 `.deb`（`xz` 压缩）与跨发行版 `.tar.gz` 便携包及解包自检。
3. **`build-windows`**：在 `windows-latest` 构建 Windows x64 Release 与 Inno Setup 6 品牌安装器，并在干净环境中自动完成**静默安装 → 同版覆盖安装 → 卸载**端到端回归测试。

---

## 参与贡献与开源协议

欢迎提交 Issue 反馈教室真实使用中的问题，或发起 Pull Request 共同完善作业帖！

- **本仓库许可证（v2.0.0 起）**：[**GNU GPL-3.0**](LICENSE) + [**插件例外条款**](PLUGIN-EXCEPTION.md)（通过标准插件接口开发的第三方插件可自由选择任意开源或闭源许可证；修改作业帖本体再分发需遵守 GPL-3.0）。
- **插件 SDK 与 AI Skill（`plugins-sdk/`）**：继续采用 [**MIT License**](plugins-sdk/LICENSE)（版权归 `yiyi (cyychenyiyicyy)`），不设任何门槛。
- **版本分界线**：已经以 MIT 发布的旧版本（桌面端 `v1.9.0` 及以前、服务端 `v1.2.0` 及以前、安卓端 `v1.1.0` 及以前）**永久按 MIT 许可证计算**，不受本次许可证变更新规影响；新许可证仅自 `v2.0.0` 起生效。
- **第三方依赖与素材声明**：详见 [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md)。
- 图标源文件位于 [`assets/icons/brand.svg`](assets/icons/brand.svg)，使用 `node tool/export_icons.cjs` 可重新生成各端图标。

<div align="center">
  <br />
  <sub>Made with Flutter for classrooms everywhere · Copyright © 2026 yiyi (cyychenyiyicyy)</sub>
</div>
