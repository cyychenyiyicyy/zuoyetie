---
name: zuoyetie-plugin-dev
description: Build, validate, and package Material Design 3 plugins for Zuoyetie (作业帖) Classroom Homework Board & Central Control using @zuoyetie/plugin-sdk v2. Use when a user asks to create, edit, debug, or deploy a Zuoyetie plugin (dock pages, live dock capsules, quick buttons, checklists, timetables, countdowns, analytics, or Node.js runtimes).
---

# Zuoyetie (作业帖) Plugin Development Skill (v2)

You are building a plugin for **作业帖 (Zuoyetie)** — a cross-platform classroom homework board with Material Design 3 (MD3) theming and Central Control remote plugin distribution.

## Design Philosophy (Must Follow)
1. **Declarative MD3 UI First**: All plugin views are rendered natively by Zuoyetie's MD3 renderer (`PluginUiRenderer`) so they automatically inherit Light, Dark, and Christmas themes plus classroom zoom scaling. Never embed raw HTML/CSS or Emoji glyphs — always use the built-in Material Rounded icon tokens (`references/components.md`).
2. **Minimal-Privilege Permissions**: Declare ONLY the permissions the plugin actually uses in `manifest.json -> permissions` (`references/permissions.md`). Host enforces permissions at runtime (e.g. `homework:write` is denied unless explicitly declared; `storage:kv` is required for `checkboxList` / `setStorage`).
3. **Offline-First & Zero Dependencies**: Pure declarative manifests run on Desktop & Web with zero runtime requirements. If dynamic computation, live homework inspection, or dynamic UI generation is needed, add a zero-dependency Node.js ESM `runtime.mjs` (`runtime:node` permission, `references/runtime-api.md`).
4. **Central Control Ready**: Every valid plugin packs into both `dist/manifest.json` (local import) and `dist/<id>-<version>.ztplugin.json` (single-file bundle with SHA-256 for school-wide Central Control push).

## Step-by-Step Workflow

### Step 1: Choose Entry Points & Permissions
Decide what surface(s) the plugin adds to Zuoyetie:
- **`dockCapsules`** (`dock:capsule`): Compact live pill on the bottom dock (e.g. exam countdown, next class, duty roster). Clicking can trigger an action or open a modal/page.
- **`dockPages`** (`dock:page`): Full-screen MD3 view switchable from the bottom dock mode capsule (alongside 看板 & 登记).
- **`dockButtons`** (`dock:button`): Quick action button in the bottom dock toolbar (can open a modal, copy text, run an action, or jump to a page).
- **`settings`** (`settings:register`): Auto-generated MD3 form inside 设置 -> 插件扩展 (`toggle`, `text`, `multiline`, `number`, `select`, `slider`, `time`, `color`, `list`, `action`).

### Step 2: Scaffold or Author the Plugin
Option A — Scaffold with the CLI:
```bash
node plugins-sdk/scripts/create-plugin.mjs \
  --id community.my-plugin \
  --name "班级小助手" \
  --template checklist \
  --out ./my-plugin
```
Available templates: `minimal`, `countdown`, `schedule`, `checklist`, `stats`.

Option B — Author `manifest.json` directly (schema at `plugins-sdk/schema/manifest.schema.json`) or author `plugin.ts` using `@zuoyetie/plugin-sdk` (`definePlugin`, `ui.*`).

### Step 3: Compose Rich MD3 UI Nodes
Read `references/components.md` for the full list of 28+ components:
- **Layouts**: `column`, `row`, `wrap`, `grid`, `statGrid`, `card`, `tabs`, `accordion`, `scrollBox`, `spacer`, `section`, `divider`
- **Data & Visuals**: `statCard`, `notice`, `listTile`, `kvList`, `table`, `timeline`, `countdown`, `barChart`, `ringProgress`, `tagGroup`, `avatar`, `emptyState`, `badge`, `progress`, `text`
- **Interactive Forms & Host Data**: `button`, `textInput`, `switchInput`, `sliderInput`, `selectInput`, `checkboxList`, `homeworkSummary`, `checkinSummary`

Use built-in template placeholders inside any string prop (no runtime script needed!):
- `{{settings.<key>}}`, `{{storage.<key>}}`
- `{{homework.totalCount}}`, `{{homework.subjectCount}}`
- `{{checkin.leaveCount}}`, `{{checkin.missingCount}}`, `{{checkin.seatCount}}`
- `{{date.key}}`, `{{date.display}}`
- `{{control.enrolled}}`, `{{control.orgName}}`, `{{control.className}}`
- `{{theme.id}}`, `{{theme.scale}}`, `{{plugin.name}}`, `{{plugin.version}}`

### Step 4: Add Optional Node.js Runtime (`runtime.mjs`)
Only when built-in actions (`copySummary`, `notify`, `setStorage`, `incrementStorage`, `toggleChecklistItem`, `resetStorage`, `addHomework`, `navigateDate`, `openPage`, `switchToBoard`, `openModal`) are not enough:
- Add `"runtime:node"` to `permissions` and `"runtimeScript": "runtime.mjs"` to `manifest.json`.
- Read JSON from `stdin` and print a single JSON `PluginActionResult` object to `stdout` (see `references/runtime-api.md`).
- Keep `runtime.mjs` zero-dependency ESM (only `node:*` built-ins) and fast (< 5 seconds).

### Step 5: Validate, Smoke-Test & Pack (Mandatory Before Delivering!)
Always run both validator and packer before returning your plugin to the user:
```bash
node plugins-sdk/scripts/validate-plugin.mjs <plugin-dir> --smoke
node plugins-sdk/scripts/pack-plugin.mjs <plugin-dir>
```
Verify:
1. Validator exits `0` with zero `FAIL` lines.
2. Zero emoji glyphs in `manifest.json` (use icon tokens like `rocket`, `schedule`, `checklist`, `analytics`, `sparkle`).
3. Both `dist/manifest.json` (local desktop import) and `dist/<id>-<version>.ztplugin.json` (Central Control upload) were generated cleanly.

## Reference Files
- [components.md](references/components.md) — All 28+ MD3 UI DSL components, props, and icon tokens
- [permissions.md](references/permissions.md) — All 19 permissions, built-in actions, and template variables
- [runtime-api.md](references/runtime-api.md) — Node.js `runtime.mjs` stdin/stdout protocol and dynamic UI updates
