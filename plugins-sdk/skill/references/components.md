# Zuoyetie Plugin v2 — MD3 Declarative UI Components & Icons

All UI nodes follow `{ "type": "<nodeType>", "props": { ... }, "children": [ ... ] }`.
Every string prop supports `{{...}}` template interpolation.

## 1. Layout & Container Components

| Type | Key Props | Notes |
|---|---|---|
| `column` | `gap` (number, 0-40, default 12) | Vertical flex stack |
| `row` / `wrap` | `gap` (number, 0-32, default 10) | Horizontal wrapping layout |
| `grid` / `statGrid` | `columns` (1-4, default 4), `gap` (6-28, default 14) | Responsive multi-column grid (collapses to 1 col on narrow widths) |
| `card` | `variant`: `'filled' \| 'outlined' \| 'primary'` | Rounded 20px MD3 tonal surface card |
| `section` | `title`, `icon`, `badge` | Titled MD3 section container with header row and children |
| `tabs` | children carry `props.label` & optional `props.icon` | Interactive MD3 ChoiceChip tab bar switching child views |
| `accordion` | `title`, `subtitle`, `icon`, `expanded` (bool) | Collapsible MD3 ExpansionTile container |
| `scrollBox` | `maxHeight` (80-720, default 260) | Bounded scrollable area |
| `spacer` | `height` (4-80, default 12) | Vertical spacing |
| `divider` | none | Subtle horizontal divider |

## 2. Data Visualization & Classroom Display Components

| Type | Key Props | Notes |
|---|---|---|
| `statCard` | `icon`, `label`, `value`, `hint`, `tone` (`primary\|secondary\|tertiary\|error`) | KPI metric tile with tabular numerals |
| `notice` | `title`, `body`, `icon`, `tone` (`primary\|tertiary\|error`) | Highlighted info/warning callout banner |
| `listTile` | `title`, `subtitle`, `icon`, `badge`, `tone`, `actionId`, `actionParams` | Interactive clickable row item |
| `kvList` | `items`: `[{ key, value }]` | Clean key-value summary table |
| `table` | `columns`: `string[]`, `rows`: `string[][]` | Horizontal-scrollable MD3 DataTable (great for timetables & duty schedules) |
| `timeline` | `items`: `[{ time, title, subtitle?, status?: 'done'\|'active'\|'upcoming' }]` | Vertical classroom schedule timeline with status dots |
| `countdown` | `title`, `subtitle`, `targetDate` (`YYYY-MM-DD`), `fallbackDays` | Live auto-ticking countdown hero card |
| `barChart` | `items`: `[{ label, value, display? }]` | Proportional horizontal MD3 bar chart |
| `ringProgress` | `value` (0.0-1.0), `label`, `hint` | Circular progress gauge with percentage center |
| `tagGroup` | `tags`: `(string \| { label, tone })[]` | Wrapping pill badges |
| `avatar` | `label`, `icon` | MD3 circular avatar + label |
| `emptyState` | `title`, `subtitle`, `icon` | Centered empty placeholder |
| `badge` | `text`, `tone` | Single tonal pill |
| `progress` | `value` (0.0-1.0) | Linear MD3 progress bar |
| `text` | `text`, `size` (11-32), `bold` (bool), `muted` (bool) | Body/heading text |

## 3. Interactive Inputs & Host Data Components

| Type | Key Props | Notes |
|---|---|---|
| `button` | `label`, `actionId`, `icon`, `variant` (`filled\|tonal\|outlined`), `actionParams` | Dispatches action with `params.form` attached from any inputs in the view |
| `textInput` | `name`, `label`, `placeholder`, `defaultValue`, `multiline` (bool) | Collected into `params.form[name]` when a button is clicked |
| `switchInput` | `name`, `label`, `subtitle`, `storageKey`, `defaultValue` | If `storageKey` is set, immediately persists via `setStorage` (`storage:kv`) |
| `sliderInput` | `name`, `label`, `min`, `max`, `defaultValue` | Numeric slider collected into `params.form[name]` |
| `selectInput` | `name`, `label`, `options`: `[{ value, label }]`, `defaultValue` | Dropdown selector collected into `params.form[name]` |
| `checkboxList` | `storageKey` (default `'checklist'`), `items`: `[{ id, label, subtitle? }]` | Interactive persistent checklist (requires `storage:kv` permission) |
| `homeworkSummary` | none | Renders native subject-colored homework cards for `activeDate` (`homework:read`) |
| `checkinSummary` | none | Renders live seat check-in / leave / missing count summary (`checkin:read`) |

## 3.5 Free-Style Board Cards (`boardCards`) & Custom Styling Primitives

Plugins with the `board:widget` permission may declare up to 8 `boardCards` in `manifest.json` (and dynamically create/update/remove them at runtime via `boardCardUpdates` returned from actions or `backgroundServices`).

Each `boardCards[]` entry supports:
- `id`: unique card ID (`^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$`)
- `title`, `icon`: optional built-in header row (omit `title` for a 100% custom headerless card!)
- `placement`: `'lightest'` (default) | `'first'` | `'last'`
- `weight`: relative vertical flex weight (`2.0`–`24.0`, default `5.5`)
- `maxSubjects`: hide card when board has more than N subjects (`0` = always show)
- `showWhenEmpty`: also render on empty-day board hero (`false` by default)
- `style`: full box styling (`background`, `gradient`, `backgroundImage`, `borderColor`, `borderWidth`, `radius`, `padding`, `shadow`, `textColor`, `accentColor`, `clip`)
- `artViewBox`, `artBack`, `artFront`: declarative vector/animated `ArtSurface` layers (same drawing DSL as theme packs)
- `body`: arbitrary `PluginUiNode` tree
- `actionId` / `actionParams` / `modalTitle` / `modalBody`: optional whole-card tap interaction

Custom styling UI primitives (usable inside `boardCards`, `dockPages`, `modals`, etc.):

| Type | Key Props | Notes |
|---|---|---|
| `box` / `container` | `background`, `gradient`, `backgroundImage`, `borderColor`, `borderWidth`, `radius`, `padding`, `margin`, `shadow`, `width`, `height`, `minHeight`, `alignment`, `opacity`, `clip`, `actionId` | Arbitrary styled container with full color (`#RRGGBB`, `#AARRGGBB`, `rgba(...)`, or theme tokens like `primary`, `surface`), gradients, borders, shadows, and local/data-URI images |
| `hstack` | `gap`, `align`, `justify` (`start\|center\|end\|spaceBetween\|spaceAround\|spaceEvenly`) | Strict single-line horizontal flex row (children may set `props.flex`) |
| `vstack` | `gap`, `align` (`start\|center\|end\|stretch`), `justify` | Custom vertical flex column |
| `stack` | `alignment`, `width`, `height` | Overlapping layers; children may set `props.top/right/bottom/left/fill` |
| `art` / `canvas` | `layers`, `viewBox` (`[w, h]`), `width`, `height` | Inline vector/animated `ArtSurface` graphic |
| `icon` | `icon`, `size`, `color` | Standalone Material Rounded icon |
| `image` | `src` (plugin-relative asset path or `data:image/...` URI), `width`, `height`, `radius`, `fit`, `opacity` | Sandboxed image renderer (blocks traversal & remote hotlinking) |

Standard nodes (`card`, `text`, `badge`, `button`, `divider`, `progress`, `column`, `row`/`wrap`, `spacer`) also honor custom style overrides (`color`, `background`, `gradient`, `borderColor`, `borderWidth`, `radius`, `padding`, `fontSize`, `weight`, `align`, `letterSpacing`, `height`, `italic`).

## 4. Available Material Rounded Icon Tokens (75+)

- **Core / Classroom**: `extension`, `calendar`, `schedule`, `timer`, `countdown`, `duty`, `checklist`, `book`, `school`, `dashboard`, `groups`, `person`, `edit`, `note`, `bookmark`
- **Charts / Data**: `analytics`, `chart`, `barChart`, `pieChart`, `list`, `table`, `grid`, `timeline`
- **Actions**: `copy`, `export`, `share`, `add`, `remove`, `search`, `filter`, `refresh`, `sync`, `play`, `pause`, `stop`, `open`, `download`, `upload`, `link`
- **Status / Badges**: `check`, `done`, `star`, `sparkle`, `trophy`, `celebration`, `heart`, `thumbUp`, `verified`, `shield`, `lock`, `key`, `info`, `warning`, `error`, `flag`, `bolt`, `rocket`, `campaign`, `bell`
- **Subjects**: `science`, `math`, `language`, `palette`, `sports`, `music`, `mic`, `volume`
- **Weather / Time / Environment**: `sun`, `moon`, `cloud`, `rain`, `snow`, `thermometer`, `air`, `clock`, `alarm`, `pin`, `tree`, `gift`, `tune`, `cloudSync`, `wifi`, `folder`, `file`, `tag`, `help`
