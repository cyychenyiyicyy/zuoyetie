import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/card_style.dart';
import '../../../domain/entities/homework_item.dart';
import '../../common/modal_dialog_helper.dart';
import '../board/designed_card.dart';
import '../board/sticker_canvas.dart';
import 'background_market_dialog.dart';

class CardStudio extends ConsumerStatefulWidget {
  const CardStudio({super.key, required this.subject, this.chooseStickers});
  final Future<List<XFile>> Function()? chooseStickers;
  final SubjectConfig subject;
  @override
  ConsumerState<CardStudio> createState() => _StudioState();
}

class _StudioState extends ConsumerState<CardStudio> {
  late CardStyle draft;
  String? theme;
  CardPart? selected;
  bool sample = false;
  bool saving = false;
  String error = '';
  final caption = TextEditingController();

  @override
  void initState() {
    super.initState();
    load(widget.subject.id);
  }

  void load(String id) {
    final db = ref.read(homeworkControllerProvider).db;
    stickerIndex = null;
    stickerTab = false;
    selected = null;
    draft = db.styles[id] ?? CardStyle.fromJson(null);
    theme = db.cardBg[id]?.theme;
    caption.text = draft.caption;
  }

  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  void change(String key, dynamic value) => setState(() {
    draft = draft.change(key, value, part: selected);
  });

  int? stickerIndex;
  bool stickerTab = false;
  bool importing = false;

  void selectPart(CardPart? value) => setState(() {
    selected = value;
    stickerIndex = null;
    stickerTab = false;
  });

  void selectSticker(int? index) => setState(() {
    stickerTab = true;
    stickerIndex = index;
    selected = null;
  });

  void changeSticker(int i, CardSticker value) => setState(() {
    draft = draft.withStickers([...draft.stickers]..[i] = value);
  });

  void addSticker(CardSticker value) {
    final count = draft.stickers.length;
    if (count >= CardSticker.maxCount) {
      setState(() => error = '一张卡最多可放 ${CardSticker.maxCount} 张贴纸');
      return;
    }
    draft = draft.withStickers([
      ...draft.stickers,
      value.move(
        x: .97 - (count ~/ 3) * .19,
        y: const [.92, .08, .5][count % 3],
      ),
    ]);
    error = '';
    selectSticker(count);
  }

  Future<void> importStickers() async {
    if (importing) return;
    setState(() {
      importing = true;
      error = '';
    });
    try {
      const formats = XTypeGroup(
        label: '贴纸图片',
        extensions: ['png', 'webp', 'jpg', 'jpeg'],
      );
      final files =
          await (widget.chooseStickers?.call() ??
              openFiles(acceptedTypeGroups: const [formats]));
      var failed = 0;
      for (final file in files) {
        if (!mounted) return;
        if (draft.stickers.length >= CardSticker.maxCount) {
          setState(() => error = '已达到 ${CardSticker.maxCount} 张贴纸上限，其余图片未添加');
          break;
        }
        try {
          final sticker = await decodeSticker(file);
          if (!mounted) return;
          addSticker(sticker);
        } catch (_) {
          failed++;
        }
      }
      if (mounted && failed > 0) {
        setState(() => error = '有 $failed 张图片无法载入，请检查格式和大小');
      }
    } catch (_) {
      if (mounted) setState(() => error = '无法打开图片，请重新选择。');
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Widget stickerTools(ZuoyetieTokens t) {
    final layers = draft.stickers;
    final i = stickerIndex;
    final layer = i == null ? null : layers[i];
    Widget adjust(
      String label,
      double value,
      double min,
      double max,
      ValueChanged<double> update, {
      bool angle = false,
    }) => Row(
      children: [
        SizedBox(width: 65, child: Text(label)),
        Expanded(
          child: Slider(value: value, min: min, max: max, onChanged: update),
        ),
        SizedBox(
          width: 54,
          child: Text(
            angle ? '${value.round()}°' : '${(value * 100).round()}%',
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
    void reorder(int from, int to) {
      final copy = layers.toList();
      final moved = copy.removeAt(from);
      copy.insert(to, moved);
      draft = draft.withStickers(copy);
      selectSticker(to);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          onPressed: importing || layers.length >= CardSticker.maxCount
              ? null
              : importStickers,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(importing ? '正在导入…' : '添加本地贴纸'),
        ),
        const SizedBox(height: 8),
        Text(
          '可多选 PNG、WebP 或 JPG，每张最多 15 MB。透明图片会保留透明背景。',
          style: TextStyle(color: t.onSurfaceVariant, fontSize: 12),
        ),
        if (i != null && layer != null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                '已贴 ${layers.length} 张',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              IconButton(
                tooltip: '下移一层',
                onPressed: i == 0 ? null : () => reorder(i, i - 1),
                icon: const Icon(Icons.flip_to_back_rounded),
              ),
              IconButton(
                tooltip: '上移一层',
                onPressed: i == layers.length - 1
                    ? null
                    : () => reorder(i, i + 1),
                icon: const Icon(Icons.flip_to_front_rounded),
              ),
              IconButton(
                tooltip: '复制贴纸',
                onPressed: () => addSticker(layer),
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: '移除贴纸',
                onPressed: () {
                  draft = draft.withStickers(layers.toList()..removeAt(i));
                  error = '';
                  selectSticker(
                    layers.length == 1
                        ? null
                        : (i - 1).clamp(0, layers.length - 2),
                  );
                },
                icon: Icon(Icons.delete_outline_rounded, color: t.error),
              ),
            ],
          ),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (var k = 0; k < layers.length; k++)
                InkWell(
                  onTap: () => selectSticker(k),
                  child: Container(
                    key: ValueKey('layer-$k'),
                    width: 50,
                    height: 50,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: t.surfaceContainer,
                      border: k == i
                          ? Border.all(color: t.primary, width: 2)
                          : null,
                    ),
                    child: StickerImage(layers[k]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          adjust(
            '大小',
            layer.scale,
            .06,
            .8,
            (v) => changeSticker(i, layer.move(scale: v)),
          ),
          adjust(
            '旋转',
            layer.rotation,
            -180,
            180,
            (v) => changeSticker(i, layer.move(rotation: v)),
            angle: true,
          ),
          adjust(
            '不透明度',
            layer.opacity,
            .05,
            1,
            (v) => changeSticker(i, layer.move(opacity: v)),
          ),
          toggle('为贴纸留出右侧空间', 'reserveSpace', draft.reserveSpace),
        ],
        const SizedBox(height: 16),
        const Text('内置贴纸', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final b in kBubbleThemes)
              Tooltip(
                message: '添加${b.mascotName}',
                child: InkWell(
                  onTap: () => addSticker(CardSticker.builtin(b.id)),
                  child: Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: b.bgForTheme(t.themeId),
                    ),
                    child: Image.asset(b.stickerAsset, fit: BoxFit.contain),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> pickImage() async {
    const formats = XTypeGroup(
      label: '图片',
      extensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    final file = await openFile(acceptedTypeGroups: const [formats]);
    if (file == null) return;
    try {
      if (await file.length() > 15 * 1024 * 1024) throw const FormatException();
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 800,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data == null || data.lengthInBytes > 1800000) {
            throw const FormatException();
          }
          if (mounted) {
            setState(() {
              draft = draft.change('texture', .5)
                ..image = data.buffer.asUint8List();
              error = '';
            });
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      if (mounted) setState(() => error = '无法载入，请选用 15 MB 以内的横向图片。');
    }
  }

  Future<void> save({bool reset = false}) async {
    if (saving) return;
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await ref
          .read(homeworkControllerProvider.notifier)
          .saveStyle(
            widget.subject.id,
            reset ? null : draft,
            reset ? null : theme,
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = '保存失败，请检查数据目录后重试。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final hw = ref.watch(homeworkControllerProvider);
    final subject = widget.subject;
    final real = hw.db.itemsFor(hw.activeDate, subject.id);
    final examples = sample || real.isEmpty;
    final spec = kBubbleThemeMap[theme];
    final p = selected;
    final s = draft.elements[p];
    final others = hw.db.subjects.where(
      (e) =>
          e.id != subject.id &&
          (hw.db.styles.containsKey(e.id) || hw.db.cardBg.containsKey(e.id)),
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080, maxHeight: 780),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(subject.icon, color: subject.accentForTheme(t.themeId)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${subject.name} · 卡片样式',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 21,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      draft = draft.autoLayout();
                      selected = null;
                      stickerTab = false;
                      stickerIndex = null;
                    }),
                    icon: const Icon(
                      Icons.align_horizontal_left_rounded,
                      size: 18,
                    ),
                    label: const Text('自动排版'),
                  ),
                  if (others.isNotEmpty)
                    PopupMenuButton<String>(
                      tooltip: '从其他科目复制',
                      onSelected: (id) => setState(() => load(id)),
                      itemBuilder: (_) => [
                        for (final e in others)
                          PopupMenuItem(
                            value: e.id,
                            child: Text('复制${e.name}样式'),
                          ),
                      ],
                      icon: const Icon(Icons.copy_all_rounded),
                    ),
                  IconButton(
                    tooltip: '取消',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 11,
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: t.surfaceContainer,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Text(
                                  examples ? '示例作业' : '当前作业',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                if (real.isNotEmpty)
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => sample = !sample),
                                    child: Text(sample ? '使用当前作业' : '查看示例'),
                                  ),
                              ],
                            ),
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  child: DesignedCard(
                                    style: draft,
                                    subject: subject,
                                    font: 17,
                                    theme: spec,
                                    selected: p,
                                    stickerIndex: stickerIndex,
                                    onStickerSelect: selectSticker,
                                    onStickerChange: changeSticker,
                                    items: examples
                                        ? [
                                            HomeworkItem(
                                              id: 'sample',
                                              book:
                                                  hw.db
                                                      .booksOf(subject.id)
                                                      .firstOrNull
                                                      ?.name ??
                                                  '练习册',
                                              detail: 'P42–44',
                                              due: '明早交',
                                              lessonTitle: '第三单元 · 综合练习',
                                              note: '第 5 题选做，订正请用红笔',
                                              source: 'ai-lab',
                                              ts: 1,
                                            ),
                                          ]
                                        : real,
                                    onSelect: selectPart,
                                    onPlace: (part, x, y, width) => setState(
                                      () {
                                        draft = draft
                                            .change('width', width, part: part)
                                            .change('x', x, part: part)
                                            .change('y', y, part: part);
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              stickerTab
                                  ? '拖动贴纸移位，拖动右下角缩放。自选图片只保存在本地和备份中。'
                                  : '点选文字可调整样式，直接拖动可改变位置。',
                              style: TextStyle(
                                color: t.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<int>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(value: 0, label: Text('外观')),
                              ButtonSegment(value: 1, label: Text('内容')),
                              ButtonSegment(value: 2, label: Text('贴纸')),
                            ],
                            selected: {
                              stickerTab
                                  ? 2
                                  : p == null
                                  ? 0
                                  : 1,
                            },
                            onSelectionChanged: (v) {
                              if (v.first == 2) {
                                selectSticker(
                                  draft.stickers.isEmpty
                                      ? null
                                      : draft.stickers.length - 1,
                                );
                              } else {
                                selectPart(
                                  v.first == 0 ? null : CardPart.title,
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: ListView(
                              key: ValueKey(
                                stickerTab ? 'stickers' : p?.name ?? 'surface',
                              ),
                              padding: const EdgeInsets.only(right: 12),
                              children: [
                                if (stickerTab)
                                  stickerTools(t)
                                else if (p == null || s == null) ...[
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      FilledButton.tonalIcon(
                                        onPressed: () =>
                                            showZuoyetieDialog<void>(
                                              context: context,
                                              builder: (_) =>
                                                  BackgroundMarketDialog(
                                                    subject: subject,
                                                    currentThemeId: theme,
                                                    onSelectTheme: (id) =>
                                                        setState(
                                                          () => theme = id,
                                                        ),
                                                  ),
                                            ),
                                        icon: const Icon(
                                          Icons.auto_awesome_rounded,
                                          size: 18,
                                        ),
                                        label: Text(spec?.name ?? '主题插画'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: pickImage,
                                        icon: const Icon(
                                          Icons.image_outlined,
                                          size: 18,
                                        ),
                                        label: const Text('本地图片'),
                                      ),
                                      if (draft.image != null)
                                        TextButton(
                                          onPressed: () => setState(
                                            () => draft = draft.change(
                                              'texture',
                                              .32,
                                            )..image = null,
                                          ),
                                          child: const Text('移除图片'),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '图片随本地备份保存，不上传到云同步。',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: t.onSurfaceVariant,
                                    ),
                                  ),
                                  colors('底色', 'fill', draft.fill),
                                  colors('强调色', 'accent', draft.accent),
                                  slider(
                                    '背景浓度',
                                    'texture',
                                    draft.texture,
                                    0,
                                    1,
                                  ),
                                  slider('圆角', 'radius', draft.radius, 0, 48),
                                  slider('描边', 'border', draft.border, 0, 6),
                                  slider('投影', 'shadow', draft.shadow, 0, 30),
                                  slider(
                                    '内边距',
                                    'padding',
                                    draft.padding,
                                    .2,
                                    2,
                                  ),
                                  slider(
                                    '标题区高度',
                                    'heading',
                                    draft.heading,
                                    0,
                                    18,
                                  ),
                                  slider('作业间距', 'gap', draft.gap, 0, 3),
                                  toggle('顶端色条', 'stripe', draft.stripe),
                                  toggle('作业分隔线', 'divider', draft.divider),
                                ] else ...[
                                  DropdownButton<CardPart>(
                                    isExpanded: true,
                                    value: p,
                                    items: [
                                      for (final part in CardPart.values)
                                        DropdownMenuItem(
                                          value: part,
                                          child: Text(part.label),
                                        ),
                                    ],
                                    onChanged: selectPart,
                                  ),
                                  toggle('显示${p.label}', 'visible', s.visible),
                                  if (p == CardPart.sticker && spec == null)
                                    const Text('在「外观」中选择主题后显示插画。'),
                                  if (p == CardPart.caption)
                                    TextField(
                                      controller: caption,
                                      maxLength: 40,
                                      onChanged: (v) => setState(() {
                                        draft = draft.change('caption', v);
                                      }),
                                      decoration: const InputDecoration(
                                        labelText: '自定文字',
                                      ),
                                    ),
                                  slider('水平位置', 'x', s.x, 0, 1),
                                  slider('垂直位置', 'y', s.y, 0, 16),
                                  slider('宽度', 'width', s.width, .05, 1),
                                  slider('大小', 'size', s.size, .5, 6),
                                  slider('不透明度', 'opacity', s.opacity, .1, 1),
                                  slider(
                                    '图层顺序',
                                    'layer',
                                    s.layer.toDouble(),
                                    0,
                                    12,
                                  ),
                                  if (p != CardPart.sticker)
                                    colors('颜色', 'color', s.color),
                                  if (p != CardPart.icon &&
                                      p != CardPart.sticker) ...[
                                    toggle('粗体', 'bold', s.bold),
                                    SegmentedButton<int>(
                                      segments: const [
                                        ButtonSegment(
                                          value: 0,
                                          label: Text('左对齐'),
                                        ),
                                        ButtonSegment(
                                          value: 2,
                                          label: Text('居中'),
                                        ),
                                        ButtonSegment(
                                          value: 1,
                                          label: Text('右对齐'),
                                        ),
                                      ],
                                      selected: {s.align},
                                      onSelectionChanged: (v) =>
                                          change('align', v.first),
                                    ),
                                  ],
                                  TextButton(
                                    onPressed: () => setState(() {
                                      for (final e in PartStyle.read(
                                        p,
                                        null,
                                      ).toJson().entries) {
                                        draft = draft.change(
                                          e.key,
                                          e.value,
                                          part: p,
                                        );
                                      }
                                    }),
                                    child: const Text('重置此元素'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      if (await confirmAction(
                        context,
                        '恢复默认卡片？',
                        '将清除本科目的自定义布局、背景和所有贴纸。',
                        '恢复默认',
                      )) {
                        if (mounted) await save(reset: true);
                      }
                    },
                    child: const Text('恢复默认'),
                  ),
                  Expanded(
                    child: Text(error, style: TextStyle(color: t.error)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: saving || importing ? null : save,
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('保存样式'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget toggle(String label, String key, bool v) => SwitchListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: v,
    onChanged: (value) => change(key, value),
  );
  Widget slider(
    String label,
    String key,
    double value,
    double min,
    double max,
  ) => Row(
    children: [
      SizedBox(
        width: 78,
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
      Expanded(
        child: Slider(
          min: min,
          max: max,
          value: value,
          divisions: key == 'layer' ? 12 : 200,
          onChanged: (v) => change(key, v),
        ),
      ),
      SizedBox(
        width: 45,
        child: Text(
          value.toStringAsFixed(2),
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    ],
  );
  Widget colors(String label, String key, int? current) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label),
        for (final color in <int?>[
          null,
          0xffffffff,
          0xff192926,
          0xff006d40,
          0xff285ead,

          0xffb45a27,
          0xffeff9ee,
          0xffe8f3ff,

          0xfffff3ce,
          0xffeae5ff,
        ])
          InkWell(
            onTap: () => change(key, color),
            borderRadius: BorderRadius.circular(15),
            child: Container(
              width: 25,
              height: 25,
              decoration: BoxDecoration(
                color: color == null ? null : Color(color),
                shape: BoxShape.circle,
                border: Border.all(
                  color: current == color
                      ? Theme.of(context).colorScheme.primary
                      : Colors.grey,
                  width: current == color ? 3 : .5,
                ),
              ),
              child: color == null
                  ? const Icon(Icons.block_rounded, size: 15)
                  : null,
            ),
          ),
        IconButton(
          tooltip: '自定义色值',
          icon: const Icon(Icons.colorize_rounded, size: 18),
          onPressed: () async {
            final v = await showZuoyetieDialog<String>(
              context: context,
              builder: (ctx) {
                var hex = (current ?? 0xff006d40)
                    .toRadixString(16)
                    .substring(2);
                return AlertDialog(
                  title: Text('$label · HEX'),
                  content: TextFormField(
                    initialValue: hex,
                    maxLength: 6,
                    onChanged: (v) => hex = v,
                    decoration: const InputDecoration(prefixText: '#'),
                    autovalidateMode: AutovalidateMode.always,
                    validator: (v) =>
                        RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(v ?? '')
                        ? null
                        : '请输入六位十六进制颜色',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () {
                        if (RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(hex)) {
                          Navigator.pop(ctx, hex);
                        }
                      },
                      child: const Text('应用'),
                    ),
                  ],
                );
              },
            );
            if (v != null && mounted) {
              change(key, int.parse(v, radix: 16) | 0xff000000);
            }
          },
        ),
      ],
    ),
  );
}

/// Strip metadata and bound decoded dimensions before embedding an image in the database.
Future<CardSticker> decodeSticker(XFile file) async {
  if (await file.length() > 15 * 1024 * 1024) throw const FormatException();
  final buffer = await ui.ImmutableBuffer.fromUint8List(
    await file.readAsBytes(),
  );
  try {
    final image = await ui.ImageDescriptor.encoded(buffer);
    try {
      if (image.width * image.height > 40000000) throw const FormatException();
      final wide = image.width >= image.height;
      final codec = await image.instantiateCodec(
        targetWidth: wide ? image.width.clamp(1, 400) : null,
        targetHeight: wide ? null : image.height.clamp(1, 400),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data == null || data.lengthInBytes > 750000) {
            throw const FormatException();
          }
          return CardSticker.photo(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } finally {
      image.dispose();
    }
  } finally {
    buffer.dispose();
  }
}
