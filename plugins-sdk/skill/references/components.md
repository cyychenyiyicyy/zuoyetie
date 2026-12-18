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

## 4. Available Material Rounded Icon Tokens (75+)

- **Core / Classroom**: `extension`, `calendar`, `schedule`, `timer`, `countdown`, `duty`, `checklist`, `book`, `school`, `dashboard`, `groups`, `person`, `edit`, `note`, `bookmark`
- **Charts / Data**: `analytics`, `chart`, `barChart`, `pieChart`, `list`, `table`, `grid`, `timeline`
- **Actions**: `copy`, `export`, `share`, `add`, `remove`, `search`, `filter`, `refresh`, `sync`, `play`, `pause`, `stop`, `open`, `download`, `upload`, `link`
- **Status / Badges**: `check`, `done`, `star`, `sparkle`, `trophy`, `celebration`, `heart`, `thumbUp`, `verified`, `shield`, `lock`, `key`, `info`, `warning`, `error`, `flag`, `bolt`, `rocket`, `campaign`, `bell`
- **Subjects**: `science`, `math`, `language`, `palette`, `sports`, `music`, `mic`, `volume`
- **Weather / Time / Environment**: `sun`, `moon`, `cloud`, `rain`, `snow`, `thermometer`, `air`, `clock`, `alarm`, `pin`, `tree`, `gift`, `tune`, `cloudSync`, `wifi`, `folder`, `file`, `tag`, `help`
