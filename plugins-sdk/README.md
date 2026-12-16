# 作业帖（Zuoyetie）TypeScript 插件 SDK

本目录提供作业帖插件的 TypeScript 类型定义、声明式 UI 构建器与示例插件。

## 支持的核心扩展能力

1. **底栏胶囊切页（`dockPages`）**：在底部模式胶囊（「看板」「登记」旁）注册自定义页面切换按钮，点击后渲染与作业帖视觉 100% 统一的原生 MD3 页面。
2. **底栏工具胶囊按钮（`dockButtons`）**：在底部工具栏注册快捷按钮，点击可弹出统一风格模态框、发送提醒、复制作业清单、切页或调用插件运行时脚本。
3. **统一风格设置项（`settings`）**：声明 `toggle` / `text` / `number` / `select` / `slider` / `action`，作业帖自动在「设置 -> 插件扩展」中生成统一风格表单并持久化。
4. **模板数据绑定与动态脚本（`runtimeScript`）**：
   - 离线零依赖模板插值：`{{settings.<key>}}`、`{{homework.totalCount}}`、`{{homework.subjectCount}}`、`{{date.display}}`、`{{date.key}}`。
   - 桌面端可选 `runtime.mjs`（Node.js 进程桥）：通过 stdin/stdout JSON 协议处理复杂业务逻辑并返回 `notice` / `copyText` / `openPageKey` / `modalBody` / `settingPatches`。

## 快速体验

1. 打开作业帖「设置 -> 插件扩展」，内置示范插件「班级倒计时与值日」已默认启用，可在底栏看到「班级助手」胶囊切页与「班务简报」按钮。
2. 打包示例插件测试本地导入：
   ```bash
   node plugins-sdk/scripts/pack-plugin.mjs plugins-sdk/examples/class-countdown
   ```
   然后在「设置 -> 插件扩展 -> 导入插件」中选择生成的 `dist/manifest.json` 即可。
