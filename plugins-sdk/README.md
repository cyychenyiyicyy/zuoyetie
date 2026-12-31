# 作业帖（Zuoyetie）开源插件 SDK v3.0 & 单文件 `.ztp` 插件包

统一扩展 API 1 的创作示例、跨端打包、权限与预览见 [SCENES.md](SCENES.md)。

> **`@zuoyetie/plugin-sdk` v3.0.0（MIT License · 零外部依赖）**
> 既方便人类开发者用 TypeScript / JSON 快速构建原生 MD3 教室插件并打包为类 ClassIsland `.cipx` 的单文件 **`.ztp` 插件包**，也内建标准 **Agent Skill（`skill/SKILL.md`）**。
>
> **许可证说明**：本 SDK 与 Skill 采用 **MIT 许可证**。根据作业帖（GPL-3.0）的《[插件例外条款](../PLUGIN-EXCEPTION.md)》，通过本插件接口开发的第三方插件可自由选择任意开源或闭源许可证，不受 GPL 传染限制。

---

## v3.0 全平台能力开放与单文件 `.ztp` 插件包

1. **单文件 `.ztp` 插件包（标准 ZIP 归档）**：
   - 运行 `node plugins-sdk/scripts/pack-plugin.mjs <插件目录>` 即可打包出单个 `<id>-<version>.ztp` 文件（内含 `manifest.json`、运行时脚本、图标与资源、`package-meta.json` SHA-256 清单），就像 ClassIsland 的 `.cipx` 一样直接分发与一键导入（同时兼容 `.zytplugin`、`manifest.json` 目录与 `.ztplugin.json` 集控包）。
   - `validate-plugin.mjs` 也支持直接校验 `.ztp` 文件。
   - 在作业帖「设置 → 插件扩展」中不仅可直接导入 `.ztp`，还支持将已装插件一键导出为 `.ztp`。
2. **28 项细粒度显式权限（全平台能力开放 + 敏感权限按版本确认授权）**：
   - 空权限 = 全部拒绝，不支持 `*` 通配符。
   - **完整数据读写**：`homework:read` / `homework:write`、`subjects:read` / `subjects:write`、`checkin:read` / `checkin:write`、`theme:read` / `theme:write`、`settings:read` / `settings:write`。
   - **生命周期钩子与操作拦截（`hooks:listen` / `hooks:intercept`）**：支持 `cardStyle.beforeSetBackground`、`cardStyle.beforeAddSticker`、`cardStyle.beforeSave`、`homework.beforeAdd/afterAdd/beforeUpdate/afterUpdate/beforeDelete/afterDelete`、`theme.beforeChange/afterChange`、`sync.beforePush/afterPush/onPull`、`app.onStartup`。作业事件来自编辑器并要求作业读取权限，主题事件来自主题选择与切换并要求主题读取权限，同步事件来自插件自定义同步操作。拦截钩子返回 `{ allow: false, rejectTitle, rejectMessage, modalBody }` 即可阻止操作。编辑器和主题选择会弹出提示，同步面板会显示失败原因。
   - **自定义远程连接与云同步引擎（`sync:provider` + `syncProviders`）**：插件可注册专属同步引擎，直接呈现在「设置 → 连接与同步 → 独立同步」中，支持一键测试连接、推送作业快照、拉取合并作业。推送仅发送版本、导出时间及 days。拉取响应的 syncResult.days 应按日期、科目编号分组，每条作业须有稳定的 id 和非空 book。默认替换返回的完整日期，设置 replaceDates 为 false 时按编号合并。未知科目、重复编号、空科目或冲突的本地更改会中止拉取。
   - **全界面插槽（`ui:slots` / `uiSlots`）与组件接管（`ui:override` / `uiOverrides`）**：
     - 10 大扩展插槽：`titleBar.trailing`、`board.top`、`board.bottom`、`subjectCard.header`、`subjectCard.footer`、`dock.leading`、`dock.trailing`、`editor.top`、`editor.footer`、`miniWindow.top`。
     - 10 大可完整替换组件：`titleBar`、`boardEmpty`、`boardView`、`subjectCard`、`aiOrderCard`、`bottomDock`、`checkinBoard`、`miniWindow`、`syncPanel`、`homeworkEditorExtra`（可按 Ctrl + 逗号进入插件设置并解除本地接管）。
3. **独立设置页与常驻服务**：
   - [开发指南](services.md) 介绍 `settingsPages`、`backgroundServices`、`serviceCommand` 和进程协议。[自习时钟](examples/study-clock/manifest.json) 演示如何在设置侧栏注册页面、在后台计时、同步底栏和接收按钮命令。

---

## 目录结构

```text
plugins-sdk/
├── package.json                 # @zuoyetie/plugin-sdk v3.0.0
├── LICENSE                      # MIT (Copyright yiyi / cyychenyiyicyy)
├── sdk/
│   ├── index.ts                 # 完整 TypeScript 类型 + ui.* 构建器
│   └── index.mjs                # 零依赖 ESM 运行时与 manifest 校验器
├── schema/
│   └── manifest.schema.json     # JSON Schema Draft 2020-12（IDE / AI 自动补全）
├── scripts/
│   ├── create-plugin.mjs        # 脚手架：5 套教室插件模板一键生成
│   ├── validate-plugin.mjs      # 校验器：Schema / 权限 / 图标 / 无 Emoji / 运行时冒烟
│   └── pack-plugin.mjs          # 打包器：输出本地 .ztp 与集控 .ztplugin.json
├── skill/                       # 标准开源 AI Agent Skill
│   ├── SKILL.md                 # AI 助手可直接加载的完整开发工作流
│   └── references/
│       ├── components.md        # 28+ MD3 组件与 75+ 图标速查表
│       ├── permissions.md       # 28 项权限、模板变量与内置动作
│       └── runtime-api.md       # Node.js stdin/stdout 动态运行时协议（普通动作默认 6 秒超时）
├── AI-PROMPT.md                 # 普通用户直接复制给任意 AI 的一句话写插件提示词
└── examples/
    ├── study-sprint/            # 自习冲刺（选项卡 + 核对清单 + 私有存储 + Node 运行时）
    ├── class-schedule/          # 课程表与作息时间轴（纯声明式零脚本）
    └── homework-stats/          # 作业负荷与提交率分析（柱状图 + 环形图 + 登记联动）
```

---

## 开发者 3 分钟上手

```bash
# 1. 用模板脚手架创建新插件（模板：minimal / countdown / schedule / checklist / stats）
node plugins-sdk/scripts/create-plugin.mjs \
  --id community.duty-helper \
  --name "班级值日助手" \
  --template checklist \
  --out ./my-duty-plugin

# 2. 校验插件清单并对 runtime.mjs 做冒烟测试
node plugins-sdk/scripts/validate-plugin.mjs ./my-duty-plugin --smoke

# 3. 打包生成本地 .ztp与集控单文件包
node plugins-sdk/scripts/pack-plugin.mjs ./my-duty-plugin
```

- **单机导入（推荐）**：在作业帖「设置 -> 插件扩展 -> 导入插件」直接选择单文件 `dist/<id>-<version>.ztp`（也兼容开发期直接选择 `manifest.json`）。
- **全校集控分发**：登录集控管理后台 `/admin/` -> 「远程插件」-> 上传 `dist/<id>-<version>.ztplugin.json` -> 选择下发到全校或指定班级（支持「强制安装」与设置下发）。

---

## 给 AI 编程助手使用（Skill 接入）

- **Antigravity / Claude Code / Codex / Cursor / DSH**：直接将 `plugins-sdk/skill/` 目录引入你的 Agent Skills 目录，告诉 AI 你想做什么教室插件即可，AI 会自动查阅 `components.md` / `permissions.md` / `runtime-api.md` 并调用 `validate-plugin.mjs` 与 `pack-plugin.mjs` 交付成品。
- **网页版 ChatGPT / Gemini / Claude**：复制 [`AI-PROMPT.md`](AI-PROMPT.md) 中的提示词即可生成。
