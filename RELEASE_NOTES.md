## 作业帖 v2.0.6

- 修复设置弹窗左侧栏 16px 圆角超出外层 28px 弹窗边界导致的双层圆角问题，并统一弹窗抗锯齿裁剪。
- 修复添加作业双卡片弹窗外层透明 Dialog 继承边框线导致两张卡片之间出现细白线的问题。
- 修复集控远程推送更新时「立即更新」仍受 18:00–07:00 维护时段限制、无人操作等待过长且缺少自动复检定时器导致的卡住问题；空闲等待缩短为 2 分钟并支持到期自动拉起。
- 桌面端右上角更新提示条、设置集控页与关于页均新增一键「立即重启更新」按钮，同时配合集控服务端支持下发 `restart_update` 签名远程立即重启指令。

配套版本为 [集控服务端 v2.0.5](https://github.com/cyychenyiyicyy/zuoyetie-server/releases/tag/v2.0.5) 和 [Android v2.0.3](https://github.com/cyychenyiyicyy/zuoyetie-android/releases/tag/v2.0.3)。
