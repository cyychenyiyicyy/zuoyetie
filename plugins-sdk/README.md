# 作业帖（Zuoyetie）开源插件 SDK v2.0 & AI 开发 Skill

> **`@zuoyetie/plugin-sdk` v2.0.0（MIT License · 零外部依赖）**
> 既方便人类开发者用 TypeScript / JSON 快速构建原生 MD3 教室插件，也内建标准 **Agent Skill（`skill/SKILL.md`）**，方便 Antigravity / Claude Code / Codex / Cursor / DSH 等 AI 编程助手一次性生成、自检并打包可部署到全校集控服务器的插件。
>
> **许可证说明**：本 SDK 与 Skill 采用 **MIT 许可证**。根据作业帖（GPL-3.0）的《[插件例外条款](../PLUGIN-EXCEPTION.md)》，通过本插件接口开发的第三方插件可自由选择任意开源或闭源许可证，不受 GPL 传染限制。

---

## 独立设置页与常驻服务

[开发指南](services.md) 介绍 `settingsPages`、`backgroundServices`、`serviceCommand` 和进程协议。[自习时钟](examples/study-clock/manifest.json) 演示如何在设置侧栏注册页面、在后台计时、同步底栏和接收按钮命令。普通动作的超时为 4 秒，服务每条事件的确认时限为 5 秒。

## 核心特性（与 v2.0 宿主能力严格对齐）

1. **15 项现行最小权限（+2 项预留权限，宿主 + 声明式 UI 双重真实拦截）**：
   - 空权限 = 全部拒绝，不支持 `*` 通配符。
   - **只读作业与登记数据**：`homework:read`（含当日、近期最多 7 日多日作业与科目中文名 `subjectNames`）、`subjects:read`、`checkin:read`（请假/已登记/缺交概况）、`theme:read`；**不开放写作业与写登记权限**。
   - 界面与扩展位：`dock:page`、`dock:button`、`dock:capsule`、`settings:register`（另保留 `banner:top`、`board:widget` 扩展槽位）。
   - 交互与系统：`ui:notify`、`ui:modal`、`clipboard:write`、`storage:kv`（私有持久化键值存储）、`network:fetch`、`timer:schedule`、`runtime:node`（4 秒超时）。
2. **28+ 原生 Material Design 3 声明式组件 + 75+ Material Rounded 图标**：
   - 自动跟随作业帖浅色 / 深色 / 圣诞树主题与全局缩放，永不违和：
   - 布局：`column` / `row` / `wrap` / `grid` / `statGrid` / `card` / `tabs` / `accordion` / `scrollBox` / `spacer` / `section` / `divider`
   - 数据可视化：`statCard` / `notice` / `listTile` / `kvList` / `table` / `timeline` / `countdown` / `barChart` / `ringProgress` / `tagGroup` / `avatar` / `emptyState` / `badge` / `progress` / `text`
   - 表单与宿主数据：`button` / `textInput` / `switchInput` / `sliderInput` / `selectInput` / `checkboxList` / `homeworkSummary` / `checkinSummary`
3. **10 种统一风格设置表单控件**：`toggle` / `text` / `multiline` / `number` / `select` / `slider` / `time` / `color` / `list` / `action`
4. **安全集控分发（声明式默认放行 + 签名验哈希）**：
   - `pack-plugin.mjs` 同时生成本地导入目录 `dist/manifest.json` 和集控单文件包 `dist/<id>-<version>.ztplugin.json`（含 SHA-256）。
   - 集控下发默认仅运行纯声明式插件，客户端自动校验 **Ed25519 签名 + SHA-256** 并记住已装版本（开机不重复下载、取消分配自动卸载）；带 `runtime.mjs` 的 Node 插件需管理员在后台显式放行并开启策略 `allowNodePlugins`。

---

## 目录结构

```text
plugins-sdk/
├── package.json                 # @zuoyetie/plugin-sdk v2.0.0
├── LICENSE                      # MIT (Copyright yiyi / cyychenyiyicyy)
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
│       ├── permissions.md       # 15 项现行权限 + 2 项预留权限、模板变量与 10 个内置动作
│       └── runtime-api.md       # Node.js stdin/stdout 动态运行时协议（4 秒超时）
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
- **全校集控分发**：登录集控管理后台 `/admin/` -> 「远程插件」-> 上传 `dist/<id>-<version>.ztplugin.json` -> 选择下发到全校或指定班级（支持「强制安装」与设置下发）。

---

## 给 AI 编程助手使用（Skill 接入）

- **Antigravity / Claude Code / Codex / Cursor / DSH**：直接将 `plugins-sdk/skill/` 目录引入你的 Agent Skills 目录，告诉 AI 你想做什么教室插件即可，AI 会自动查阅 `components.md` / `permissions.md` / `runtime-api.md` 并调用 `validate-plugin.mjs` 与 `pack-plugin.mjs` 交付成品。
- **网页版 ChatGPT / Gemini / Claude**：复制 [`AI-PROMPT.md`](AI-PROMPT.md) 中的提示词即可生成。
