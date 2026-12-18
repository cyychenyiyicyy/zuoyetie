# Zuoyetie Plugin v2 — Permissions, Template Variables & Built-in Actions

## 1. Permissions Matrix (19 Granular Permissions)

| Permission | Purpose | Enforced By Host |
|---|---|---|
| `homework:read` | Read active day's homework counts & items (`copySummary`, `homeworkSummary`, `runtime` payload `homework`) | Yes |
| `homework:write` | Add homework items via built-in `addHomework` action or runtime `addHomework` return field | Yes (strictly blocked without permission) |
| `subjects:read` | Read subject definitions, books & phrases | Yes |
| `checkin:read` | Read check-in leave & missing statistics (`checkinSummary`, runtime payload `checkin`) | Yes |
| `checkin:write` | Update check-in status | Reserved |
| `dock:page` | Register full-screen page(s) in bottom dock switcher | Manifest / UI |
| `dock:button` | Register quick action button(s) in bottom dock toolbar | Manifest / UI |
| `dock:capsule` | Register compact live status pill(s) on bottom dock | Manifest / UI |
| `banner:top` | Display top bar info strip | Reserved |
| `board:widget` | Render board area widget | Reserved |
| `settings:register` | Render auto-generated MD3 settings form in 设置 -> 插件扩展 | Manifest / UI |
| `ui:notify` | Display bottom snackbar toast notifications | UI |
| `ui:modal` | Open custom MD3 dialogs via `openModal` or `modalBody` | UI |
| `clipboard:write` | Copy text to system clipboard via `copyText` | UI |
| `storage:kv` | Read & write persistent per-plugin key-value store (`setStorage`, `incrementStorage`, `toggleChecklistItem`, `storagePatches`) | Yes |
| `network:fetch` | Make outbound HTTP requests inside `runtime.mjs` | Declared |
| `timer:schedule` | Periodic background refresh | Declared |
| `theme:read` | Access current theme, scale, and Central Control org/class info | Yes |
| `runtime:node` | Execute local Node.js ESM `runtimeScript` | Yes (runtime is skipped if missing) |

## 2. Template Placeholders (Offline, Zero-Runtime)

Use inside any string field of `dockPages`, `dockCapsules`, `dockButtons`, `notify` messages, or `addHomework` params:

- `{{settings.<key>}}` — Current value of plugin setting `<key>`
- `{{storage.<key>}}` — Persisted value in plugin private KV storage
- `{{homework.totalCount}}` — Number of homework items on `activeDate`
- `{{homework.subjectCount}}` — Number of subjects with homework on `activeDate`
- `{{checkin.leaveCount}}` — Leave student count on `activeDate`
- `{{checkin.missingCount}}` — Total missing homework count on `activeDate`
- `{{checkin.seatCount}}` — Total configured classroom seats
- `{{date.key}}` — Active date key (`YYYY-MM-DD`)
- `{{date.display}}` — Human-readable Chinese date (e.g. `12月18日 周五`)
- `{{control.enrolled}}` — `'true'` or `'false'`
- `{{control.orgName}}` — Connected school/service name (or `'作业帖'`)
- `{{control.className}}` — Connected class name (or `'本机教室'`)
- `{{theme.id}}` — `'light'`, `'dark'`, or `'christmas'`
- `{{theme.scale}}` — Current display scale percentage (e.g. `'110%'`)
- `{{plugin.name}}`, `{{plugin.version}}` — Plugin metadata

## 3. Built-in Host Actions (Work Without Any `runtime.mjs`!)

| `actionId` | `actionParams` | Required Permission |
|---|---|---|
| `openModal` | Uses `modalTitle` + `modalBody` declared on the button/capsule | `ui:modal` |
| `openPage` | `{ "pageKey": "<pluginId>::<pageId>" }` | `dock:page` |
| `switchToBoard` | `{}` | none |
| `copySummary` | `{}` (uses `settings.headerPrefix` if defined) | `homework:read` |
| `notify` | `{ "message": "提示文案 {{homework.totalCount}}" }` | `ui:notify` |
| `setStorage` | `{ "key": "myKey", "value": ..., "notice": "可选提示" }` | `storage:kv` |
| `incrementStorage` | `{ "key": "counter", "delta": 1, "notice": "可选提示" }` | `storage:kv` |
| `toggleChecklistItem` | `{ "storageKey": "checklist", "itemId": "item1" }` | `storage:kv` |
| `resetStorage` | `{}` | `storage:kv` |
| `addHomework` | `{ "subject": "math", "book": "练习册", "detail": "P10", "due": "明早", "note": "" }` | `homework:write` |
| `navigateDate` | `{ "date": "2026-12-18" }` | none |

## 4. Supported Setting Types (`manifest.json -> settings[]`)

- `toggle` (boolean switch)
- `text` (single-line text input)
- `multiline` (multi-line text area)
- `number` (numeric field)
- `select` (dropdown with `options: [{ value, label }]`)
- `slider` (numeric range with `min`, `max`, `step`)
- `time` (`HH:mm` time text input)
- `color` (`#RRGGBB` color swatch + hex input)
- `list` (comma/newline separated list)
- `action` (button inside settings that triggers `actionId` with label `actionLabel`)
