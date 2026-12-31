# 从一个创意写到一个 .ztp

在仓库根目录用 Node 24。参考 [架构取舍与权限模型](../docs/unified-extension-architecture.md)。开发流程不需要修改 Flutter 或服务端。先看 [专注钟](examples/focus/manifest.json)，再看 [元旦生成器](examples/newyear-2027-unified/build.mjs)。两者都只向设备交付 manifest.json 和 package-meta.json。

```sh
node plugins-sdk/examples/newyear-2027-unified/build.mjs
node plugins-sdk/scripts/validate-plugin.mjs plugins-sdk/examples/newyear-2027-unified plugins-sdk/examples/focus
node plugins-sdk/scripts/pack-plugin.mjs plugins-sdk/examples/newyear-2027-unified --out build/packages
node plugins-sdk/scripts/pack-plugin.mjs plugins-sdk/examples/focus --out build/packages
node --test plugins-sdk/scripts/archive.test.mjs plugins-sdk/scripts/extension.test.mjs
```

导入 .ztp 后在「插件扩展」展开条目，阅读权限并确认授权。开发中可重新导入或重新扫描。重装、内容变更时须重新批准。未批准时看板保持原样。集控用原有上传和设备指派，只对声明支持的新版客户端下发。不要给包加 runtimeScript、Node、网络权限或旧版 UI 贡献。

## 最小例子

```json
{
  "schemaVersion": 3,
  "id": "school.reading",
  "name": "今天读什么",
  "author": "语文组",
  "version": "1.0.0",
  "permissions": ["ui:slots", "storage:kv"],
  "extension": {
    "api": 1,
    "commands": {"next": {"action":"set","key":"n","value":["+", "@kv.n", 1]}},
    "data": {"lines": ["读一页散文", "背一首诗"]},
    "views": [{
      "slot":"before", "size":[360,68],
      "draw":[
        {"kind":"rect","w":360,"h":68,"radius":20,"fill":"#183E48"},
        {"kind":"text","w":360,"h":68,"font":26,"text":["at","lines","@kv.n"]}
      ],
      "taps":[{"box":[0,0,360,68],"command":"next"}]
    }]
  }
}
```

## 场景契约

* extension.theme 是完整的 schema 1 主题对象，需 theme:write。colors、chrome、board、card、subjects 和 parts 沿用旧主题校验。卡片级覆盖顺序为原设计、全局卡片、科目、部位。受管理卡片保留已锁定样式。优先级范围 −100 到 100，最大者先选皮肤、布局或舞台，同分用 ID 排序。最多四个活动场景包。
* views 需要 ui:slots。before / after 分别在看板上下新增一行，可当作页眉和页脚。background、overlay、foreground 按绘制顺序包围真卡片，box 用相对宽高的 [x,y,w,h]，背景和前景不响应点击。card 为静态卡片装饰，stage 进入布局预留区，窄屏自动移至顶部。modal / page 是带宿主关闭按钮的看板内面板，需 ui:modal / dock:page，按 id 打开。旧插件仍可用原生覆盖点。新包不替换登录、授权、窗口和更新 UI。
* layout 需要 ui:override。由多条 {min,max,card,stage?} 规则组成，按科目数选择首个适配范围。card 用四个表达式返回归一化矩形，对每门课执行一次。@i 是按作业数降序分配的零起点序号，@count 为科目总数，@width 和 @height 为可用逻辑像素。stage 也使用归一化矩形。卡片保留原生点击和排版，屏幕不足、重叠或越界则使用标准布局。选择新的几何函数即可做环形、分组或多列布局，无需宿主增加布局枚举。
* size 是设计尺寸 [宽,高]，默认等比适应，fit 为 stretch 时拉伸。draw 从后向前依次画 group、rect、ellipse、text、image、path。位置 x/y 是局部原点，宽高 w/h，alpha 为 0–1，fill 为 #RRGGBB 或 #AARRGGBB，stroke 是描线宽，radius 是圆角。group.children 嵌套，clip 为局部矩形，angle 与 rx 是弧度制平面旋转和 X 轴透视旋转，scale 为倍率，when 为零时跳过。text 由 font、weight、align（0–1）控制，单行自动缩小。path.d 是 SVG path 字符串。image.asset 索引 assets 内的静态 WebP / PNG 纯 base64，图片只在非 card 视图解码。resources 可随包携带命名的 ttf、otf、mp3、ogg、mp4、webm、svg，按惰性 base64 附件保存，运行时没有动态加载或播放接口。不要打包未授权素材。
* 每个 fps 取 0–60，默认 0 仅随状态变化重绘。animate 是可选表达式，为 0 时跳过秒间的空闲绘制。reduceMotion 或持续掉帧自动降级后最多每秒更新一次，作者应根据 @reduce 直接显示终态。@now 为毫秒时间戳，@hour、@minute、@weekday 是本地时间，@date 是看板日期。
* vars 按声明顺序计算，使用 @名 取值，缺省为 0。data 是常量数组字典。前缀表达式支持二元 + - * / % min max lt eq，单参 floor ceil abs sin cos ease iso，三参 if 仅计算命中分支。ease 实现平滑步进。format 接数值和补零宽度，at 接表名和循环索引。没有动态代码、循环、递归引用和外部对象寻址。
* 快照随原生看板变化刷新。homework:read 开放 @total、@count.科目ID、@tasks.科目ID。subjects:read 开放 @subject.科目ID 和装饰中的 @subject。theme:read 提供 @class 与 @theme.primary、onPrimary、surface、onSurface、outline、error 角色。settings:read 开放 @weather、@temperature、@skin。settings:register 注册原生 settings 表单，@settings.字段 只暴露自己声明的值。storage:kv 使用 @kv.字段，最多 32 项，单值最多 256 字符或有限数。
* taps 的 box 用设计坐标。执行内联 action 或引用 commands 中的名字。set 需 storage:kv 并声明 key。open、highlight 需 subjects:read，filter 和 view 需 ui:override。前三个科目操作用科目 ID，重复选中会清除筛选或高亮，view 仅支持 checkin。modal 和 page 用面板 id。所有动作都由手势启动。敏感写入、跨站请求与脚本不在白名单。

## 两个例子怎么做

元旦使用之前任务交付的 dawn 主题与九幅 WebP，保存在 dawn.json 和 wishes.json。build.mjs 生成切开的上下两半、固定铰链、逐位数字判断和透视旋转。时间目标含 +08:00，归零后只显示祝福和 00。相同 4200 ms 节拍选择文字与插画，560 ms 平滑过渡。前缀独立，后缀在裁剪窗口里以 50 单位步距移动，两行各高 46。布局给最短两科留上下横带，余下左右分列。专注钟只含一个 before 画布，点击写入结束时间，再点清零。秒数用墙钟相减，刷新或页面后台后不累计误差。

## 复现和验证

```sh
flutter pub get
node tool/verify_project.cjs
flutter analyze --no-pub
flutter test --no-pub
flutter build web --no-pub --no-web-resources-cdn --no-wasm-dry-run --target=tool/extension_preview.dart
```

原有集控回归依赖 companions/server，检出时带对应子模块。将生成的一个 .ztp 复制为 build/web/example.ztp，将使用当天日期的测试作业数据放在 build/web/fixture.json（结构同 HomeworkDb.days），在 build/web 下仅绑定 127.0.0.1 启动静态服务。预览入口只允许本地访问，使用独立测试数据并自动批准本地样例。请在隔离浏览器上下文打开，勿发布此入口或构建目录。正常发版仍走 lib/web_main.dart。可选环境变量 ZYT_SCENE_FIXTURES 指向含 studio.dawn-2027.bundle.json 与 studio.focus.bundle.json 的服务端测试信封目录，运行 test/extension_scene_test.dart 可额外验证真实签名包落盘及摘要复查。另可设置 ZYT_LEGACY_FIXTURES 指向原版 newyear-2027-dawn.zytheme、newyear-2027-midnight.zytheme、newyear-2027-board-widget.ztp 所在目录，运行 test/extension_legacy_import_test.dart 回放 2.0.11 的旧包。
