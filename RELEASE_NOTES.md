## 作业帖 v1.7.1

### 统信 UOS 20 桌面版启动兼容

- 安装包和便携包在 UOS 20 上默认使用 Flutter 软件渲染，减少对显卡驱动的依赖。优先保留托盘和自绘标题栏。
- 启动后 20 秒内异常退出时，自动尝试系统窗口并停用托盘，再失败则尝试 Mesa 软件渲染。兼容模式下关闭窗口会退出程序。
- 可从桌面快捷菜单选「兼容模式」，也可运行 `zuoyetie --safe-mode`。若仍无法启动，请查看 `~/.local/state/zuoyetie/startup.log`。日志仅在本机记录退出码、渲染模式和系统依赖等信息。

### 自 v1.6.0 以来的其他变化

- 增加作业同步和图层编辑，支持选择普通窗口、最大化或全屏启动。
- Linux 安装包补齐图形、录音和字体依赖，更新程序等待原进程退出后再打开安装包。

### 下载

- 统信、Debian 和 Ubuntu 的 x86-64 电脑请下载 `zuoyetie_1.7.1_amd64.deb`。在下载目录中运行 `sudo apt install ./zuoyetie_1.7.1_amd64.deb` 可一并安装依赖，原有作业数据保留。
- Linux x86-64 便携版请下载 `Zuoyetie-1.7.1-linux-x64.tar.gz`，解压后运行 `./zuoyetie`。
- Windows x64 请下载 `Zuoyetie-1.7.1-Setup-x64.exe`。

Linux 包仅适用于 x86-64。自动化验证覆盖 Debian 10、Debian 12 和 Ubuntu 24.04，尚未在报障的 UOS 20E 设备上验证。
