# Zuoyetie Plugin v2.0 — Permissions, Template Variables & Built-in Actions

## 1. Permissions Matrix (17 Strictly Enforced Permissions)

> **Security Invariants (v2.0)**:
> - Empty `permissions: []` means **deny all** (no wildcard `*`).
> - Homework & check-in data are **strictly read-only** (`homework:write` and `checkin:write` do not exist and are rejected).
> - Both runtime actions AND declarative UI components (`homeworkSummary`, `checkinSummary`, `checkboxList`) enforce declared permissions.

| Permission | Purpose | Enforced By Host |
|---|---|---|
| `homework:read` | Read active day & recent 7-day homework items + subject display names (`copySummary`, `homeworkSummary`, template `homework.*`, runtime `homework`/`recentDays`/`subjectNames`) | Yes (UI + Action + Runtime) |
| `subjects:read` | Read subject definitions, books & quick phrases | Yes |
| `checkin:read` | Read check-in leave, registered & missing statistics (`checkinSummary`, template `checkin.*`, runtime `checkin`) | Yes (UI + Action + Runtime) |
| `dock:page` | Register full-screen page(s) in bottom dock switcher | Manifest / UI |
| `dock:button` | Register quick action button(s) in bottom dock toolbar | Manifest / UI |
| `dock:capsule` | Register compact live status pill(s) on bottom dock | Manifest / UI |
| `banner:top` | Reserved slot for top bar info strip | Reserved |
| `board:widget` | Reserved slot for board area widget | Reserved |
| `settings:register` | Register settings forms and settingsPages destinations | Manifest / UI |
| `ui:notify` | Display floating root-overlay snackbar notifications (`notify`) | Yes |
| `ui:modal` | Open custom MD3 dialogs via `openModal` or `modalBody` | UI |
| `clipboard:write` | Copy text to system clipboard via `copyText` | UI |
| `storage:kv` | Read & write persistent per-plugin key-value store (`checkboxList`, `setStorage`, `incrementStorage`, `toggleChecklistItem`, `resetStorage`, `storagePatches`, template `storage.*`) | Yes (UI + Action + Runtime) |
| `network:fetch` | Make outbound HTTP requests inside `runtime.mjs` | Declared |
| `timer:schedule` | Schedule backgroundServices with runtime:node, network:fetch and host approval | Yes |
| `theme:read` | Access current theme, scale, and Central Control org/class info in runtime `context` | Yes |
| `runtime:node` | Execute local Node.js ESM `runtimeScript` (under Central Control, additionally requires policy `allowNodePlugins: true` AND admin per-plugin approval) | Yes |

## 2. Template Placeholders (Offline, Zero-Runtime)

Use inside any string field of `dockPages`, `dockCapsules`, `dockButtons`, or `notify` messages:

- `{{settings.<key>}}` — Current value of plugin setting `<key>`
- `{{storage.<key>}}` — Persisted value in plugin private KV storage (**requires `storage:kv`**)
- `{{homework.totalCount}}` — Number of homework items on `activeDate` (**requires `homework:read`**)
- `{{homework.subjectCount}}` — Number of subjects with homework on `activeDate` (**requires `homework:read`**)
- `{{checkin.leaveCount}}` — Leave student count on `activeDate` (**requires `checkin:read`**)
- `{{checkin.missingCount}}` — Total missing homework count on `activeDate` (**requires `checkin:read`**)
- `{{checkin.seatCount}}` — Total configured classroom seats (**requires `checkin:read`**)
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
