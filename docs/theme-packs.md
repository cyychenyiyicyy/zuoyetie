# 作业帖主题包设计指南

在 Windows 或 Linux 桌面端打开 **设置 → 显示与外观**。选择内置「暖冬圣诞」，点 **导出模板**，即可获得含圣诞树布局、村庄夜景、飘雪和节日控件的完整配置。也可以从 [海玻璃](sea-glass.zytheme) 的分栏示例开始。

1. 用文本编辑器打开文件，修改 `id` 和 `name`。保存为 UTF-8 JSON，扩展名用 `.zytheme` 或 `.json`。
2. 点 **导入主题包**。预览使用三科示例作业。确认后应用，取消不写入。重新导入相同 ID 会提示替换，改 ID 可保留两个版本。
3. 点主题卡片或按 `D` 切换。选中自定义主题后可以导出或移除。移除当前主题会回到白板，原始导入文件保留。

## 一个可以直接用的例子

```json
{
  "schema": 1,
  "id": "winter-ink",
  "name": "冬夜蓝",
  "base": "dark",
  "colors": { "primary": "#9ADBF9", "onPrimary": "#062F43" },
  "board": { "layout": "tree", "scene": "village", "snow": 0.5 },
  "tree": { "date": "#FFDF9B", "border": "#8BCAC9" },
  "subjects": { "math": { "accent": "#175393", "fill": "#F4FBFF" } }
}
```

把 `layout` 改为 `columns`，即可在相同雪景上使用分栏卡片。把 `snow` 改为 0 停止飘雪。系统开启减少动态效果时也会暂停动画。

## 清单字段

只需提供 `schema`（数字 1）、`id` 和 `name`。ID 以小写英文字母开头，允许小写字母、数字、下划线和连字符，共 1–48 个字符。`light`、`dark`、`christmas`、`winter` 为保留值。内置主题导出后自动加 `my-` 前缀。

| 字段 | 类型与用途 |
| --- | --- |
| `name`、`author`、`version`、`description` | 单行文本，分别最多 40、50、24、160 个字符。版本用字符串，如 `"1.2"` |
| `base` | `light`（默认）或 `dark`，提供未指定的配色与明暗模式 |
| `colors` | 全局颜色。用 `#RRGGBB` 或 `#AARRGGBB`，透明度在最前。建议正文、卡片和按钮用实色 |
| `chrome` | 字体、工具栏和控件外观 |
| `board`、`tree` | 看板布局、背景和圣诞树纸签 |
| `card`、`subjects`、`parts` | 卡片通用样式、按科目覆盖、按内容元素排版 |

### 全局颜色

| 作用 | `colors` 的键 |
| --- | --- |
| 背景、不同层级的容器 | `surface`、`surfaceContainerLow`、`surfaceContainer`、`surfaceContainerHigh`、`surfaceContainerHighest` |
| 文字、边框 | `onSurface`、`onSurfaceVariant`、`outline`、`outlineVariant` |
| 主按钮与选中区 | `primary`、`onPrimary`、`primaryContainer`、`onPrimaryContainer` |
| 辅助色 | `secondaryContainer`、`onSecondaryContainer`、`tertiaryContainer`、`onTertiaryContainer` |
| 错误状态 | `error`、`errorContainer`、`onErrorContainer` |
| 浮层与交互 | `inverseSurface`、`inverseOnSurface`、`scrim`、`stateLayer`、`stateLayerStrong` |
| 截止时间 | `dueToday`、`dueNight`、`dueTomorrow`、`dueLater`、`dueCustom` |

### 控件与看板

- `chrome.style` 可填 `standard` 或 `festive`，后者使用节日标题栏和按钮，带有固定的插画配色。`font` 为本机已有字体的名称，最长 64 个字符。`dock` 设置底栏底色。
- `chrome` 中的圆角以逻辑像素计。可设 `dockRadius`（0–100）、`dialogRadius`（0–48）、`buttonRadius`、`inputRadius`、`chipRadius`（均为 0–40）。
- `board.layout` 可选 `columns`（默认分栏）或 `tree`（圣诞树）。`gutter` 控制分栏间距，范围 4–32。
- `board.scene` 可选 `plain`（默认）、`winter`（暖冬松枝）或 `village`（雪夜村庄）。从下至上叠放场景、`top` 至 `bottom` 的渐变、`png` 背景图、飘雪和作业。使用透明渐变可保留下层场景。
- `board.png` 填静态 PNG 文件的 Base64 文本，省略 data URI 前缀。单边最多 4096 像素，总计最多 8388608 像素。`opacity` 调整图像不透明度（0–1）。`snow` 为飘雪密度（0–2，默认 0），`snowColor` 控制雪花颜色。
- `tree.branchDark` 与 `branchLight` 决定松枝的深浅色，`wire`、`glow`、`bulb` 分别控制灯线、光晕和灯泡，`star` 与 `starShade` 控制树顶星星的两面。
- `tree` 可设置日期 `date`、科目统计 `summary`、纸签边框 `border`、高亮边框 `highlight`、期限 `due`、备注 `note`、图标 `icon`。标题分三组取色，`red` 用于语文、物理、历史，`blue` 用于英语、化学、地理，其余用 `green`。

### 卡片与科目

`card` 的每个字段都可省略。分栏先使用卡片工坊的样式，再依次套用 `card`、`subjects.<科目ID>` 和 `parts` 对应字段。切换主题后工坊原始数据保持不变。

| 字段 | 可用值 |
| --- | --- |
| `fill`、`accent`、`ink` | 底色、科目强调色、正文色 |
| `radius`、`border`、`shadow` | 圆角 0–48、边框 0–6、阴影模糊半径 0–30 |
| `padding`、`gap`、`heading` | 按正文字号倍数计算的内边距 0.2–2、行间距 0–3、标题区高度 0–18 |
| `texture`、`stripe`、`divider` | 纹理不透明度 0–1，顶部色条与分隔线用布尔值 |
| `illustrations` | 布尔值，仅在 `card` 下设置。启用节日科目插画与选科徽章，插画自带背景和装饰色 |

树形纸签采用独立布局，读取卡片的 `fill`、`ink`、`accent`、`radius` 和 `tree` 配色。按科目设置的强调色优先于纸签分组色。

`subjects` 最多 64 项，使用科目 ID，支持 `chinese`、`math`、`english`、`physics`、`chemistry`、`biology`、`politics`、`history`、`geography`、`other` 或自建科目 ID。

分栏的 `parts` 可选 `sticker`、`icon`、`title`、`count`、`caption`、`number`、`book`、`detail`、`lesson`、`due`、`source`、`note`。文本元素支持 `color`、`bold`、`size`（0.5–3 倍字号）、`align`（0 左、1 右、2 中）。插画保留自身配色，主要调整 `size`。指定 `due.color` 会覆盖按紧急程度着色的默认行为。

## 分发与恢复

单包最多 2 MiB，每台设备最多安装 16 个自定义包。包保存在应用数据目录的 `themes` 下，不随作业同步。仅使用声明式配置和内嵌图片，不加载脚本、远程资源或文件路径。未知字段、无效颜色和超范围数值会被拒绝。集控锁定主题时无法切换、安装或移除。启动时跳过损坏的包，当前包缺失时回退白板。
