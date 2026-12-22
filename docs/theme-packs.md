# 作业帖主题包设计指南

一份主题可以只改配色，也可以从空白画布开始画出整个看板。可以拆开这三份源文件学习。

| 示例 | 适合观察的部分 |
| --- | --- |
| [海玻璃](sea-glass.zytheme) | 自动分栏、科目底色、字体和间距 |
| [深空轨道](orbital.zytheme) | 椭圆、渐变、绕中心旋转、环绕行星的卡位 |
| [暖冬圣诞](../assets/themes/christmas.zytheme) | 由路径组合的树冠、发光灯串、前后景、飘雪、礼物与卡片星饰 |

## 在应用里画

1. Windows 或 Linux 桌面端打开 **设置 → 显示与外观**。想从头画就选「白板」或「黑板」，想改现有作品就先选中它。点 **设计主题**，内置主题自动生成一份可编辑副本。
2. **画笔** 可以选色、调粗细。拖动绘制的线条会存为 SVG 路径。默认画在卡片后面，选中 **画在卡片前** 可添加边饰。用 **撤销** 回退最近操作。
3. 在 **卡位** 下点 **添加卡位**，拖动蓝色标记布置每个科目的位置。卡位为空时看板自动分栏。**播放** 可检查动画。
4. **编辑源码** 可修改 `name`、`id`、卡片宽度和所有图层。点 **校验并预览** 后回到画布。顶部的 **导出草稿** 可以直接保存作品。**预览并应用** 会用示例作业再次确认。成功安装后选中主题，点 **导出当前主题** 分享。
5. 别人只需 **导入主题包** 并确认即可使用。同 ID 会提示替换，改 ID 可以并存。按 `D` 循环切换。

## 从一个小例子开始

把下方内容保存为 UTF-8 的 `kite.zytheme` 或 `kite.json`。它用一条曲线和一个会轻轻摆动的分组画出风筝，在两侧安排作业。

```json
{
  "schema": 1, "id": "kite", "name": "放风筝",
  "board": { "top": "#AECFF8", "bottom": "#F6FFF8" },
  "canvas": {
    "width": 1600, "height": 900,
    "back": [
      { "type": "text", "x": 60, "y": 50, "size": 32, "fill": "#193961", "text": "{date}   {total} 项作业" },
      { "type": "group", "x": 790, "y": 156, "rotate": -8, "turn": 16, "duration": 6, "alternate": true,
        "children": [
          { "type": "path", "d": "M0 190 C-120 280 125 350 -20 470", "stroke": "#6B7484", "strokeWidth": 4 },
          { "type": "path", "d": "M0 -100 L116 0 L0 190 L-116 0 Z", "fill": ["#FFDF68", "#FA5458"] },
          { "type": "path", "d": "M0 -100 V190 M-116 0 H116", "stroke": "#FFF9E3", "strokeWidth": 4 }
        ]
      }
    ],
    "slots": [
      { "x": 88, "y": 210, "width": 468 },
      { "x": 1030, "y": 270, "width": 470 },
      { "x": 550, "y": 570, "width": 500 }
    ]
  }
}
```

## 画布与实时数据

`canvas.width`、`height` 指定设计坐标系，默认 1600 × 900，取值 100–8192。左上角为原点，向右为正 x，向下为正 y。看板按窗口宽高分别缩放。画笔和卡位编辑器会把预览坐标换回设计坐标。

| 从后到前 | 用途 |
| --- | --- |
| `board.top`、`board.bottom`、`board.png` | 上下渐变和静态 PNG 底图 |
| `canvas.back` | 场景图层数组。可放路径、几何图形、分组、文字 |
| `canvas.slots` | 数据卡片的布局锚点。删除此数组可保留场景并恢复自动分栏 |
| `canvas.paper` | 每张卡的底纹，位于文字后面。采用 400 × 200 的独立坐标系 |
| `canvas.overlay` | 每张卡的前景，采用 400 × 200 坐标系。在自由布局中包含上方预留空间 |
| `canvas.front` | 整个看板前景。所有装饰图层都允许点击穿透，请避免遮挡正文 |

`slots` 中每项用 `x`、`y` 指定左上角，`width` 指定宽度，一共最多 64 项。按当前有作业的科目顺序填充，空科目不占卡位。内容高度由实际文本决定。卡片会保持最小可读宽度，发生碰撞时向下让位，超出卡位数后循环利用位置，超出屏幕时可滚动。底部工具栏占用空间，重要内容宜放在上方约 85% 的区域。

`canvas.gap` 调整卡片避让间距（0–80 逻辑像素），`canvas.inset` 为每张自由布局卡片顶部留出装饰空间（0–120 逻辑像素）。

### 图层

按数组顺序绘制，后一个覆盖前一个。使用 `type` 选择类型。

| 类型 | 参数 |
| --- | --- |
| `path` | `d` 接受 SVG 路径数据，支持直线、圆弧和贝塞尔曲线。可从矢量编辑器复制 `<path>` 的 `d` 属性。每条路径使用一个图层，保留原图的变换和填色时需在图层中单独指定 |
| `rect` | `width`、`height`、`radius`，默认 100 × 100，圆角为 0 |
| `ellipse` | `width`、`height` 定义外接矩形。画圆时两值相等，`x` 与 `y` 指向外接矩形左上角 |
| `text` | `text` 最多 256 字符，`size` 1–512，`weight` 100–900，`width` 限制单行宽度。用 `fill` 设置文字纯色 |
| `group` | `children` 放一组子图层，共享移动、旋转、缩放和动画。可设 `clip: true` 及 `width`、`height` 裁剪分组 |

画面文字可引用 `{date}`、`{subjects}`、`{total}`，分别显示看板日期、科目数和作业数。卡片图层可用 `{subject}`、`{count}`，自由布局还可用 `{index}` 显示从 1 开始的序号。

- **位置与变换**　`x`、`y` 平移局部原点，`rotate` 围绕局部原点顺时针旋转，单位为度。`scaleX`、`scaleY` 默认 1，负值可镜像。要绕中心旋转，先把分组原点放到中心，再给子图层设置偏移。
- **填充与线条**　`fill` 可用单色或 2–12 色数组。线性渐变的 `angle` 默认 90°，0° 向右。设 `radial: true` 可做发光效果。`stroke`、`strokeWidth` 设描边。只写描边便不填充。`opacity` 取 0–1。
- **重复**　`repeat` 取 1–256。第 i 份副本从 0 开始，位置和角度分别增加 i 倍的 `stepX`、`stepY`、`stepRotate`。用重复分组可以画网格或花瓣。
- **动画**　`duration` 为循环秒数，0 表示静止，启用时取 0.25–600。`moveX`、`moveY`、`turn` 为一个周期的位移和旋转增量，`fade` 为目标不透明度。`alternate: true` 表示在一个周期内往返。`delay` 按秒偏移起点，`phase` 给连续副本增加周期偏移。系统开启减少动态效果后暂停。
- **复杂度**　最多嵌套 8 层分组。展开上限为 4096 个绘制单元，文字按 8 个计算，卡片图层预留 16 份。每条路径最多 10000 段，展开后最多 60000 段。大面积静态细节可烘焙成 PNG 底图。

## 清单字段

只需提供 `schema`（数字 1）、`id` 和 `name`。ID 以小写英文字母开头，允许小写字母、数字、下划线和连字符，共 1–48 个字符。`light`、`dark`、`christmas`、`winter` 为保留值。内置主题导出后自动加 `my-` 前缀。

| 字段 | 类型与用途 |
| --- | --- |
| `name`、`author`、`version`、`description` | 单行文本，分别最多 40、50、24、160 个字符。版本用字符串，如 `"1.2"` |
| `base` | `light`（默认）或 `dark`，提供未指定的配色与明暗模式 |
| `colors` | 全局颜色。用 `#RRGGBB` 或 `#AARRGGBB`，透明度在最前。建议正文、卡片和按钮用实色 |
| `chrome` | 字体、工具栏和控件外观 |
| `board`、`canvas` | 看板底图、绘图和布局 |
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

- `chrome.font` 为本机已有字体的名称，最长 64 个字符。`dock` 设置底栏底色。
- `chrome` 中的圆角以逻辑像素计。可设 `dockRadius`（0–100）、`dialogRadius`（0–48）、`buttonRadius`、`inputRadius`、`chipRadius`（均为 0–40）。
- `board.gutter` 控制自动分栏间距，范围 4–32。
- `board.png` 填静态 PNG 文件的 Base64 文本，省略 data URI 前缀。单边最多 4096 像素，总计最多 8388608 像素。`opacity` 调整图像不透明度（0–1）。

### 卡片与科目

`card` 的每个字段都可省略。分栏先使用卡片工坊的样式，再依次套用 `card`、`subjects.<科目ID>` 和 `parts` 对应字段。切换主题后工坊原始数据保持不变。

| 字段 | 可用值 |
| --- | --- |
| `fill`、`accent`、`ink` | 底色、科目强调色、正文色 |
| `radius`、`border`、`shadow` | 圆角 0–48、边框 0–6、阴影模糊半径 0–30 |
| `padding`、`gap`、`heading` | 按正文字号倍数计算的内边距 0.2–2、行间距 0–3、标题区高度 0–18 |
| `texture`、`stripe`、`divider` | 纹理不透明度 0–1，顶部色条与分隔线用布尔值 |

自由布局根据实际内容自动排版，使用主题卡片的底色、文字色、强调色、内边距、圆角、边框、阴影、间距、条纹与分隔线，标题、作业本、内容、课时、期限、来源和备注可分别设字号、颜色和粗体。自动分栏另外支持卡片工坊布局、纹理和贴纸。

`subjects` 最多 64 项，使用科目 ID，支持 `chinese`、`math`、`english`、`physics`、`chemistry`、`biology`、`politics`、`history`、`geography`、`other` 或自建科目 ID。

分栏的 `parts` 可选 `sticker`、`icon`、`title`、`count`、`caption`、`number`、`book`、`detail`、`lesson`、`due`、`source`、`note`。文本元素支持 `color`、`bold`、`size`（0.5–3 倍字号）、`align`（0 左、1 右、2 中）。插画保留自身配色，主要调整 `size`。指定 `due.color` 会覆盖按紧急程度着色的默认行为。

## 分发与恢复

单包最多 2 MiB，每台设备最多安装 16 个自定义包。包保存在应用数据目录的 `themes` 下，不随作业同步。仅使用声明式配置和内嵌图片，不加载脚本、远程资源或文件路径。未知字段、无效颜色和超范围数值会被拒绝。集控锁定主题时无法切换、安装或移除。启动时跳过损坏的包，当前包缺失时回退白板。
