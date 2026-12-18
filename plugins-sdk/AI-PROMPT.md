# 一键让 AI 帮你写作业帖插件（复制即用 Prompt）

将以下提示词复制给任意 AI（ChatGPT / Claude / Gemini / Cursor / Antigravity），替换最后一行需求即可直接生成可导入作业帖本地或上传集控后台下发全校的 v2 插件：

```text
请帮我开发一个「作业帖（Zuoyetie）」v2 插件。要求：
1. 输出两个文件（如纯声明式无需脚本则只输出 manifest.json）：
   - manifest.json（schemaVersion: 2，合法 id 如 community.xxx）
   - 可选 runtime.mjs（零依赖 Node.js ESM，从 stdin 读 JSON、向 stdout 输出 PluginActionResult JSON）
2. UI 必须使用作业帖原生 MD3 声明式组件 DSL，严禁使用 Emoji，图标全部使用标准 icon token（如 schedule, countdown, checklist, analytics, barChart, book, school, rocket, sparkle, bolt, done, refresh, copy, bell 等）。
3. 可用 UI 组件：column, row, wrap, grid, statGrid, card, tabs, accordion, scrollBox, spacer, statCard, section, notice, listTile, kvList, table, timeline, countdown, barChart, ringProgress, tagGroup, avatar, emptyState, badge, progress, divider, button, textInput, switchInput, sliderInput, selectInput, checkboxList, homeworkSummary, checkinSummary, text。
4. 可用权限（按最小权限声明）：homework:read, homework:write, subjects:read, checkin:read, checkin:write, dock:page, dock:button, dock:capsule, settings:register, ui:notify, ui:modal, clipboard:write, storage:kv, network:fetch, timer:schedule, theme:read, runtime:node。
5. 可用模板变量：{{settings.<key>}}, {{storage.<key>}}, {{homework.totalCount}}, {{homework.subjectCount}}, {{checkin.leaveCount}}, {{checkin.missingCount}}, {{checkin.seatCount}}, {{date.key}}, {{date.display}}, {{control.orgName}}, {{control.className}}, {{theme.id}}。
6. 可用内置动作（无需写 runtime.mjs）：openModal, openPage, switchToBoard, copySummary, notify, setStorage, incrementStorage, toggleChecklistItem, resetStorage, addHomework, navigateDate。

我的插件需求是：【在这里写你的教室场景需求，例如：做一个英语早读默写打卡与值日表插件】
```
