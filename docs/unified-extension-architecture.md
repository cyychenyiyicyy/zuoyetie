# 作业帖统一扩展设计与取舍

基线为客户端 25b45f8（2.0.11+31）和集控 1031df8。本文以代码路径和符号为定位依据，旧版行号均指基线。扩展 API 1 是分支实验，不改变产品版本。

## 选择与适用范围

合并作者的交付单位。一个标准 .ztp 中的 manifest.json 可以含 extension.api = 1，声明皮肤、布局、场景、设置、图片、向量、动作和私有状态。纯皮肤只写 theme 并申请 theme:write。原 .zytheme 独立导入、主题库和旧 v1–v3 .ztp 仍按原路径解析。新的扩展采用独立 ID，不能混入旧脚本或旧贡献。禁用时撤去临时主题，用户卡片设计和偏好不被覆盖。SDK 的 JS 在作者机器构建阶段运行，设备收到的是数据。

“99.9%”是创作目标，无法用两个样例证明统计覆盖率。验收基准是新创意是否能仅靠包改变几何布局、动画时间线、交互状态、画面素材和主题。宿主不识别翻页、轮播、年份或专注钟。

| 路径 | 在本项目上的代价 | 决定 |
| --- | --- | --- |
| HTML/CSS/JS Web Surface | pubspec.yaml、Windows/Linux generated_plugins 与 linux/CMakeLists.txt 没有通用浏览器嵌入层。Windows WebView2、Linux WebKitGTK 需另作发行依赖和输入、透明叠层、焦点、合成测试，浏览器 iframe 也不能直接排列 Flutter 原生卡片 | 本版不加载网页、插件脚本或远程页面 |
| 通用 Flutter 场景 | CustomPainter、原生卡片与有限表达式在同一棵树内。裁剪和变换可组合，少了 JS 包生态。部署不增加浏览器内核和原生 ABI | 采用，桌面、Flutter Web 和 Android 源码复用 |
| 原生底座加可选网页 | 需另设源隔离、消息协议、禁止导航、资源和 CSP 管理，还需要原生回退内容 | 先稳定原生契约，将来单独评审，没有隐藏开关 |

UOS 沿用桌面依赖和已有 Debian 10 / GLIBC 2.28 CI 门禁。当前仓库没有独立 Android runner，Android 宿主仍需实际集成测试。没有在 UOS 或 Windows 教室真机跑分。60 是可申请的刷新上限，不能据此承诺硬件帧率。低配建议用 fps 1 或 24，静态资源及 reduceMotion，优先限制高频画布范围。

## 本机 DeepSeek Harness 对照

只读选定插件的源码和包元数据。某些同名目录只有运行数据，不能视为实现证据。下表路径相对本机 .dsh，不复制用户数据或插件源码。

| 现场源码 | 实际观察 | 对设计的影响 |
| --- | --- | --- |
| dsh-theme-nahida 1.0.0，index.js:11、src/client/99-entry.js:1–16 | apply 经 webserver/index-inject 传配置，客户端安装样式，尝试 theme 服务，失败走 fallback，设置入口及装饰返回 disposer，ctx.effect 逆序清理 | 皮肤、装饰、设置在一个包中。按生命周期撤销贡献，不持久改写原主题 |
| nahida-widget 1.0.0，lib/client.js:124–145、374–379 | ctx.get('slots')、styles.insert、shell.overlay 的 inject/register，以及显式释放样式和槽位 | 借鉴按需挂载与撤销。Flutter 使用带身份的 Widget、dispose、局部 repaint |
| dsh-agent-mode 0.1.0，lib/client.js:35–38、288、430、989–1048、1118–1138 | React/宿主 store、remote.agentPresets、会话订阅和 conversation.hero.agentPreset。缺少稳定入口时还用 MutationObserver 和防反复扫描逻辑 | 对外提供命名位置、订阅快照和显式命令，让作者不必猜宿主树结构 |
| whale-nahida 0.2.10，lib/index.js:842–854、1270、1484–1489、1861 | 位置记忆、session/event 和 session/disposed 订阅以及 webServer.register 组合 | 允许包内持久状态和事件驱动。私有 KV 与宿主数据隔离 |
| dsh-home-polish 0.1.0，lib/index.js:66、lib/client.js:163、345–384，better-dsh-codex-effort-slider 1.3.10，lib/index.js:12–13、lib/client.picker.src.js:136 起 | 主机注册加客户端自行构造控件。后者特别记录缺失服务会停在 PENDING 及空候选的视口问题 | 依赖可用性和空状态必须独立降级 |

DSH 的自由来自同包客户端程序、服务、样式和资产，以及能与宿主共享状态的插件上下文。部分实例还直接操作 DOM、注册服务、使用浏览器存储。这说明插件可获得很强的宿主能力，不能由此推断任意第三方代码已隔离。作业帖把渲染、动作、存储能力分别授予，避免把同进程任意代码执行带到学校设备。重扫或重新导入触发换包，支持重新挂载；没有文件监视器。

## 为什么上一次做一个节日要改两次宿主

12 月 16 日的调研先把主题和脚本分阶段，圣诞树工程建立声明式页面、底栏和可选 Node。12 月 22 日的主题库与通用画布去掉节日分支，提供可导入的背景和卡位。12 月 30 日的元旦交付仍分成晨光/夜色两份 .zytheme 与一份微件 .ztp。以下是从旧实现和五份本机任务档案交叉核对的结果。

* lib/domain/entities/plugin_models.dart:9–100 的权限、事件、11 个槽位和 10 个覆盖目标是固定集合。槽位是 titleBar.trailing、board.top/center/bottom、subjectCard.header/footer、dock.leading/trailing、editor.top/footer、miniWindow.top。覆盖目标是 titleBar、boardEmpty、boardView、subjectCard、aiOrderCard、bottomDock、checkinBoard、miniWindow、syncPanel、homeworkEditorExtra。注册 body 并不能取得卡片列表的逐项几何控制权。
* plugins-sdk/sdk/index.mjs:118 与 plugin_ui_renderer.dart 的 switch 共同限定 column/row/wrap/grid/stack、统计表、列表、表单、图文、art/canvas、倒计时等节点。Node 返回的描述同样受此词表约束，课堂设备还需单独放行 Node。旧主题图元只有 group、path、ellipse、rect、text 等，经 theme_canvas.dart 的固定编译器解释。
* 2.0.10 增加 splitFlap 和 carousel。plugin_ui_renderer.dart:2394、2520、2869、3194 的计时器、铰链切片、前缀和切图都是 Flutter 控件代码。包只能调参数。2.0.11 的 reachedTitle、零点冻结三组 00 与旧包到期行为分流仍由宿主实现。
* main_board_screen.dart:832 传 board.center，homework_board.dart:82、291、1035 只拿第一个槽，宽度 920 起走 BoardLptBalancer.balanceAroundCenter，横带高度、紧凑阈值、展示框和顶光都写在 Flutter。卡片样式受 card_style.dart 的 CardPart、PartStyle、CardSticker、radius/border/shadow/padding/gap/texture/heading、divider/stripe/reserveSpace、fill/accent/caption 限制。designed_card.dart:593–628 固定渐变和 outlineVariant 边框，新的局部顶光位置无从表达。
* .zytheme 经 ThemePack.decode、ThemePackStore、themeLibraryProvider、AppTheme.forPack 和 ZuoyetieTokens 进入 ThemeBackdrop、SubjectCard。schema 1 只接受 base/colors/chrome/board/card/parts/subjects/canvas 等规则。颜色角色、字体名、圆角、布局、背景、间距都是校验表中的字段。旧服务端 src/plugins.mjs 把附件作为 UTF-8 文本重打包和签名，独立二进制图片不能直接无损通过这条链。此前浏览器 plugin_storage_web.dart 的导入和存储还是空实现。

## 运行路径和边界

1. SDK 与服务端 src/extension.mjs 做结构、权限、资源和预算检查。客户端 ExtensionScene.parse 独立再校验，主题交给 ThemePack 检查完整字段，非法清单拒绝安装。Web 读取 SDK 的 STORE ZIP 或原始清单，检查 CRC、元数据摘要并仅保存统一场景。本机仍支持旧 Deflate ZIP。浏览器本地存储不可用时仅留本页内存。
2. 本地包首次未授权时不挂载。设置页展示申请的所有权限，同版本重装清掉旧批准，记录绑定清单 SHA-256。普通 Web/Android 查看会话遵循 allowLocalPlugins；受管理设备要求策略版本、权限、已安装 SHA 与重新核验磁盘的摘要一致。未知包不得借用旧脚本、服务或拦截器。原有 v3 可选 Node 路径仍是另一套信任模型。
3. PluginRegistryState.activeExtensions 按 priority 降序及 ID 升序选最多四包。首个有效皮肤和布局优先，stage 取首个，其余图层可组合。AppTheme 为临时覆盖。ExtensionBoard 在设备可用矩形中检查所有卡片与舞台，越界、重叠、宽不足 840、高不足 400 或无规则则恢复标准布局。窄屏把舞台移到标准列表上方。标题栏、浮动工具栏、权限确认与关闭按钮由宿主保留。
4. sceneInputs 按权限投影当前日期、科目和有限作业文本、班级名、天气胶囊设置、颜色、配置与私有 KV。Riverpod 更新时重建快照，重绘只读快照。没有原始数据库、连接配置、密钥、任意 HTTP、文件系统、动态脚本或 OS 接口。天气是已配置文本。只有用户点击能触发命令。打开编辑器和切登记视图尊重只读状态。筛选、高亮不改数据库。
5. 包上限 2 MiB，JSON 深度 32、值 12000、图元 220、嵌套 10、表达式燃料 6000，单个装饰最多 12 层且静态。最多 16 个位图，单图不超过 512 KiB、边长 2048、合计 400 万像素，拒绝动画图。字体、音视频、完整 SVG 可封装为惰性附件，不自动加载或播放。画面支持现有字体名、静态 PNG/WebP 与 SVG path。缺少授权域、媒体解码及字体卸载策略前不开放远程请求、动态字体注册或媒体播放。
6. ExtensionSurface 使用 TickerMode、路由和应用生命周期暂停，减少动态时按秒采样。连续三次记录绘制超过 16 ms 上限降至 12 fps，八次移除故障场景。在每组 20 个 Ticker 回调间隔中，若至少 12 个达到 85 ms，则本次挂载自动进入每秒一次的减少动态模式，表达式收到 @reduce = 1。主题装饰层按同一规则独立停在当前帧，避免舞台已降级但背景仍持续重绘。这是包含合成压力的间接信号，可能受整机繁忙影响。绘制状态用 save/restoreToCount 隔离。错误发生时保留主看板、跳过问题包的场景并可重载。皮肤与场景独立，场景失败时有效皮肤仍在，禁用包可一起撤回。限制约束解释器及绘制提交，不能代替 GPU 计时和系统级隔离。资源解码、原生驱动和主题合成仍须真机压测。

## 集控和回退

沿用 POST /api/v1/admin/plugins/upload-ztp、assign-targets、设备 state 与 bundle 接口。SDK 写入 package-meta.json 的清单 SHA-256，服务端验证后把规范化清单与文件构成的信封做 SHA-256，签名绑定 ID、版本、摘要，另签 plugin:v2 指令。Flutter 沿用已固定公钥的指令验签与信封重算。新包禁止 Node、跨格式覆盖、同版本改内容与降版。发布同 ID 的新内容须提高三段版本号，回滚可将原内容用更高版本重发。没有新建版本历史数据库。

设备 > 班级 > 全局，支持 required/optional/blocked 与设置合并。X-Zyt-Scene: 1 是能力协商标记，授权仍取决于设备身份和签名。旧设备不接收场景指令，旧 .zytheme、传统 .ztp 策略不变。取消指派或设 blocked 恢复原看板。部署前需先升级管理端，再给测试设备单独指派。本分支未部署。

## 后续验收

见 [作者指南](../plugins-sdk/SCENES.md)。合入前需对 UOS 老显卡长时间运行、暂停恢复、Windows 缩放、Android 文件选择器和真实 Web 管理权限做设备矩阵。重点关注极端内容密度、多包争用、超时降级及缓存回收。保留旧包兼容入口。新原语或权限走 API 版本评审，不为节日增加组件。
