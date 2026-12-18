# 作业帖（Zuoyetie）开源插件 SDK v2 & AI 开发 Skill

> **`@zuoyetie/plugin-sdk` v2.0.0（MIT License · 零外部依赖）**
> 既方便人类开发者用 TypeScript / JSON 快速构建原生 MD3 教室插件，也内建标准 **Agent Skill（`skill/SKILL.md`）**，方便 Antigravity / Claude Code / Codex / Cursor / DSH 等 AI 编程助手一次性生成、自检并打包可部署到全校集控服务器的插件。

---

## 核心特性

1. **19 项细粒度权限体系**（宿主真实拦截）：
   - 数据权限：`homework:read`、`homework:write`、`subjects:read`、`checkin:read`、`checkin:write`、`theme:read`
   - 界面与扩展位：`dock:page`、`dock:button`、`dock:capsule`、`banner:top`、`board:widget`、`settings:register`
   - 交互与系统：`ui:notify`、`ui:modal`、`clipboard:write`、`storage:kv`（私有持久化键值存储）、`network:fetch`、`timer:schedule`、`runtime:node`
2. **28+ 原生 Material Design 3 声明式组件 + 75+ Material Rounded 图标**：
   - 自动跟随作业帖浅色 / 深色 / 圣诞树主题与全局缩放，永不违和：
   - 布局：`column` / `row` / `wrap` / `grid` / `statGrid` / `card` / `tabs` / `accordion` / `scrollBox` / `spacer` / `section` / `divider`
   - 数据可视化：`statCard` / `notice` / `listTile` / `kvList` / `table` / `timeline` / `countdown` / `barChart` / `ringProgress` / `tagGroup` / `avatar` / `emptyState` / `badge` / `progress` / `text`
   - 表单与宿主数据：`button` / `textInput` / `switchInput` / `sliderInput` / `selectInput` / `checkboxList` / `homeworkSummary` / `checkinSummary`
3. **10 种统一风格设置表单控件**：`toggle` / `text` / `multiline` / `number` / `select` / `slider` / `time` / `color` / `list` / `action`
4. **双模式发布（本地导入 + 集控一键全校推送）**：
   - `pack-plugin.mjs` 同时生成本地导入目录 `dist/manifest.json` 和集控单文件包 `dist/<id>-<version>.ztplugin.json`（含 SHA-256 校验与内嵌 `runtimeSource`），直接在集控管理后台「插件仓库」上传即可按全局 / 班级 / 单机自动安装！

---

## 目录结构

```text
plugins-sdk/
├── package.json                 # @zuoyetie/plugin-sdk v2.0.0
├── LICENSE                      # MIT
├── sdk/
│   ├── index.ts                 # 完整 TypeScript 类型 + ui.* 构建器
│   └── index.mjs                # 零依赖 ESM 运行时与 manifest 校验器
├── schema/
│   └── manifest.schema.json     # JSON Schema Draft 2020-12（IDE / AI 自动补全）
├── scripts/
│   ├── create-plugin.mjs        # 脚手架：5 套教室插件模板一键生成
│   ├── validate-plugin.mjs      # 校验器：Schema / 权限 / 图标 / 无 Emoji / 运行时冒烟
│   └── pack-plugin.mjs          # 打包器：输出本地 dist/ 与集控 .ztplugin.json
├── skill/                       # 标准开源 AI Agent Skill
│   ├── SKILL.md                 # AI 助手可直接加载的完整开发工作流
│   └── references/
│       ├── components.md        # 28+ MD3 组件与 75+ 图标速查表
│       ├── permissions.md       # 19 项权限、模板变量与 11 个内置动作
│       └── runtime-api.md       # Node.js stdin/stdout 动态运行时协议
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

# 3. 打包生成本地导入目录与集控单文件包
node plugins-sdk/scripts/pack-plugin.mjs ./my-duty-plugin
```

- **单机导入**：在作业帖「设置 -> 插件扩展 -> 导入插件」选择 `dist/manifest.json`。
- **全校集控分发**：登录集控管理后台 `/admin/` -> 「远程插件」-> 上传 `dist/<id>-<version>.ztplugin.json` -> 选择下发到全校或指定班级（支持「强制安装」锁定启用）。

---

## 给 AI 编程助手使用（Skill 接入）

- **Antigravity / Claude Code / Codex / Cursor / DSH**：直接将 `plugins-sdk/skill/` 目录引入你的 Agent Skills 目录，告诉 AI 你想做什么教室插件即可，AI 会自动查阅 `components.md` / `permissions.md` / `runtime-api.md` 并调用 `validate-plugin.mjs` 与 `pack-plugin.mjs` 交付成品。
- **网页版 ChatGPT / Gemini / Claude**：复制 [`AI-PROMPT.md`](AI-PROMPT.md) 中的提示词即可生成。
