# 作业帖（Zuoyetie）第三方依赖与非代码素材许可声明

本文档列明作业帖（桌面端与安卓端，自 `v2.0.0` 起采用 GNU GPL-3.0 + 插件例外条款）所使用的第三方依赖包与随应用打包的非代码素材的许可与来源说明。

---

## 一、Dart / Flutter 依赖完整审计（含全部传递依赖）

经对桌面端 `pubspec.lock` 及安卓端 `pubspec.yaml` 中全部 **87 个** pub.dev 托管包（含直接依赖与传递依赖）逐一核查，结果如下：

| 许可证类型 | 数量 | 与 GPL-3.0 兼容性 |
| --- | --- | --- |
| BSD-3-Clause | 72 | 完全兼容（FSF 认可） |
| MIT | 10 | 完全兼容（FSF 认可） |
| Apache-2.0 | 5 | 完全兼容（FSF 认可） |
| 与 GPL-3.0 冲突的包 | **0** | 无冲突 |

### 主要直接依赖清单

| 包名 | 许可证 | 适用端 |
| --- | --- | --- |
| `flutter` / `flutter_localizations` | BSD-3-Clause | 桌面端 / 安卓端 |
| `material_ui` | BSD-3-Clause | 桌面端 |
| `flutter_riverpod` | MIT | 桌面端 |
| `collection` / `path` / `http` / `crypto` | BSD-3-Clause | 桌面端 / 安卓端 |
| `cryptography` | Apache-2.0 | 桌面端 / 安卓端 |
| `file_selector` / `path_provider` | BSD-3-Clause | 桌面端 / 安卓端 |
| `record` | BSD-3-Clause | 桌面端 |
| `tray_manager` / `window_manager` | MIT | 桌面端 |
| `flutter_secure_storage` | BSD-3-Clause | 安卓端 |
| `open_filex` | BSD-3-Clause | 安卓端 |

服务端（`zuoyetie-server`）与插件 SDK（`@zuoyetie/plugin-sdk`）均**零第三方 npm 运行时依赖**，仅依赖 Node.js 24 标准库。

完整开源代码许可证文本可在应用内「设置 → 关于 → 开源项目与第三方许可证」中查看。

---

## 二、非 pub 依赖随包素材声明

| 路径 | 内容说明 | 来源与许可状态 |
| --- | --- | --- |
| `assets/icons/brand.svg` 及派生应用/托盘图标 (`icon*.png`, `tray*`) | 作业帖应用图标与托盘图标 | 项目作者 `yiyi (cyychenyiyicyy)` 原创绘制，随项目主许可证（GPL-3.0，v1.9.0 及以前为 MIT）发布。 |
| `assets/icons/author_avatar.png` | 开屏底部作者圆形头像（`HidaTerm`） | 作者本人 GitHub 头像（`cyychenyiyicyy`），仅作本软件署名展示用途，**不随 GPL-3.0 授权第三方用于冒充作者身份**。 |
| `assets/books/books-*.json` | 9 科 250 课时教材目录索引（课次序号、课题名称） | 由作者根据公开出版的高中教材目录手工整理的结构化索引数据，仅用于教室布置作业时快速点选课题；其中涉及的教材名称与课文标题著作权归原出版社与原作者所有，本仓库不含任何教材正文内容。 |
| `assets/bg-tex/*.webp` | 20 套卡片水光气泡背景纹理与贴纸插画（共 40 个 `.webp` 文件） | **【授权来源待进一步核实】** 沿用自早期版本内置素材包，目前缺乏独立的原始画师/上游开源许可记录，请勿默认将其视为本项目原创 GPL-3.0 素材进行独立二次商业分发；后续版本如需再分发建议替换为明确 CC0 / 原创素材。 |
| 字体（Material Icons / 系统 CJK 与 Emoji 字体） | 图标字体与界面中文字体 | Material Icons 随 Flutter SDK（Apache-2.0）分发；运行界面中文字体与 Emoji 依赖操作系统本地字体（Linux `.deb` 声明依赖 `fonts-noto-cjk \| fonts-wqy-zenhei` 与推荐 `fonts-noto-color-emoji`，对应 SIL OFL-1.1 / Apache-2.0）。CI 预览截图临时下载的 Noto Sans CJK 字体（SIL OFL-1.1）不打包进安装包。 |
