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
import 'background_market_dialog.dart';

class CardStudio extends ConsumerStatefulWidget {
  const CardStudio({super.key, required this.subject});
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
                                    onSelect: (v) =>
                                        setState(() => selected = v),
                                    onMove: (part, dx, dy) => setState(() {
                                      final old = draft.elements[part]!;
                                      draft = draft
                                          .change('x', old.x + dx, part: part)
                                          .change('y', old.y + dy, part: part);
                                    }),
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              '拖动预览中的元素调整位置。作业字段按每条作业重复排列。',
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
                      child: ListView(
                        padding: const EdgeInsets.only(right: 12),
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 5,
                            children: [
                              for (final part in [null, ...CardPart.values])
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: Text(part?.label ?? '整张卡片'),
                                  selected: part == p,
                                  onSelected: (_) =>
                                      setState(() => selected = part),
                                ),
                            ],
                          ),
                          const Divider(height: 28),
                          if (p == null || s == null) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: () => showZuoyetieDialog<void>(
                                    context: context,
                                    builder: (_) => BackgroundMarketDialog(
                                      subject: subject,
                                      currentThemeId: theme,
                                      onSelectTheme: (id) =>
                                          setState(() => theme = id),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 18,
                                  ),
                                  label: Text(spec?.name ?? '主题与贴纸'),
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
                                      () =>
                                          draft = draft.change('texture', .32)
                                            ..image = null,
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
                            slider('背景浓度', 'texture', draft.texture, 0, 1),
                            slider('圆角', 'radius', draft.radius, 0, 48),
                            slider('描边', 'border', draft.border, 0, 6),
                            slider('投影', 'shadow', draft.shadow, 0, 30),
                            slider('内边距', 'padding', draft.padding, .2, 2),
                            slider('标题区高度', 'heading', draft.heading, 0, 18),
                            slider('作业间距', 'gap', draft.gap, 0, 3),
                            toggle('顶端色条', 'stripe', draft.stripe),
                            toggle('作业分隔线', 'divider', draft.divider),
                          ] else ...[
                            toggle('显示${p.label}', 'visible', s.visible),
                            if (p == CardPart.sticker && spec == null)
                              const Text('在「整张卡片」中选择主题后显示贴纸。'),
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
                            slider('图层顺序', 'layer', s.layer.toDouble(), 0, 12),
                            if (p != CardPart.sticker)
                              colors('颜色', 'color', s.color),
                            if (p != CardPart.icon &&
                                p != CardPart.sticker) ...[
                              toggle('粗体', 'bold', s.bold),
                              SegmentedButton<int>(
                                segments: const [
                                  ButtonSegment(value: 0, label: Text('左对齐')),
                                  ButtonSegment(value: 2, label: Text('居中')),
                                  ButtonSegment(value: 1, label: Text('右对齐')),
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
                                  draft = draft.change(e.key, e.value, part: p);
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
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      if (await confirmAction(
                        context,
                        '恢复默认卡片？',
                        '将清除本科目的自定义布局与背景。',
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
                    onPressed: saving ? null : save,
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
