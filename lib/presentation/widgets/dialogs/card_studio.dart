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
  late final ValueNotifier<CardStyle> _draftNotifier;
  CardStyle get draft => _draftNotifier.value;
  set draft(CardStyle value) => _draftNotifier.value = value;
  String? theme;
  CardPart? selected;
  bool sample = false;
  bool saving = false;
  String error = '';
  final caption = TextEditingController();

  @override
  void initState() {
    super.initState();
    _draftNotifier = ValueNotifier<CardStyle>(CardStyle.fromJson(null));
    load(widget.subject.id);
  }

  void load(String id) {
    final db = ref.read(homeworkControllerProvider).db;
    stickerIndex = null;
    stickerTab = false;
    selected = null;
    var loaded = db.styles[id] ?? CardStyle.fromJson(null);
    theme = db.cardBg[id]?.theme;
    loaded = loaded.editableTheme(theme);
    _draftNotifier.value = loaded;
    caption.text = loaded.caption;
  }

  @override
  void dispose() {
    _draftNotifier.dispose();
    caption.dispose();
    super.dispose();
  }

  void _updateDraftFast(CardStyle next) {
    _draftNotifier.value = next;
  }

  void change(String key, dynamic value) {
    final next = draft.change(key, value, part: selected);
    if (key == 'visible' || key == 'locked' || key == 'layer') {
      setState(() => _draftNotifier.value = next);
    } else {
      _updateDraftFast(next);
    }
  }

  int? stickerIndex;
  bool stickerTab = false;
  bool importing = false;
  bool? layersOpen;

  void selectPart(CardPart? value) {
    if (selected == value && stickerIndex == null && !stickerTab) return;
    setState(() {
      selected = value;
      stickerIndex = null;
      stickerTab = false;
    });
  }

  void selectSticker(int? index) {
    if (stickerTab && stickerIndex == index && selected == null) return;
    setState(() {
      stickerTab = true;
      stickerIndex = index;
      selected = null;
    });
  }

  void changeSticker(int i, CardSticker value, {bool structural = false}) {
    final next = draft.withStickers([...draft.stickers]..[i] = value);
    if (structural) {
      setState(() => _draftNotifier.value = next);
    } else {
      _updateDraftFast(next);
    }
  }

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
        y: draft.stickers.any((layer) => layer.themeArt)
            ? const [.06, .96, .50][count % 3]
            : const [.94, .06, .50][count % 3],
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

  Widget layerPanel(ZuoyetieTokens t) {
    final parts = CardPart.values.where((v) => v != CardPart.sticker).toList()
      ..sort((a, b) {
        final order = draft.elements[b]!.layer.compareTo(
          draft.elements[a]!.layer,
        );
        return order != 0 ? order : b.index.compareTo(a.index);
      });
    Widget row<T extends Object>(
      T id,
      String title,
      Widget preview,
      bool active,
      bool visible,
      bool locked,
      VoidCallback choose,
      VoidCallback visibility,
      VoidCallback lock,
      ValueChanged<T> drop,
    ) {
      return DragTarget<T>(
        onWillAcceptWithDetails: (event) => event.data != id,
        onAcceptWithDetails: (event) => drop(event.data),
        builder: (context, candidates, _) => Material(
          color: candidates.isNotEmpty
              ? t.primaryContainer
              : active
              ? t.primary.withValues(alpha: .13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: choose,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 40,
              child: Row(
                children: [
                  Draggable<T>(
                    data: id,
                    feedback: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(title),
                      ),
                    ),
                    child: const MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Icon(Icons.drag_indicator_rounded, size: 18),
                    ),
                  ),
                  SizedBox.square(dimension: 24, child: preview),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: visible ? t.onSurface : t.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: locked ? '解锁' : '锁定位置',
                      onPressed: lock,
                      icon: Icon(
                        locked
                            ? Icons.lock_outline_rounded
                            : Icons.lock_open_rounded,
                        size: 16,
                        color: locked ? t.primary : t.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: visible ? '隐藏' : '显示',
                      onPressed: visibility,
                      icon: Icon(
                        visible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget art(int index) {
      final v = draft.stickers[index];
      return row<int>(
        index,
        kBubbleThemeMap[v.asset]?.mascotName ?? '本地图片',
        StickerImage(v, cacheSize: 64),
        stickerTab && stickerIndex == index,
        v.visible,
        v.locked,
        () => selectSticker(index),
        () => changeSticker(index, v.move(visible: !v.visible), structural: true),
        () => changeSticker(index, v.move(locked: !v.locked), structural: true),
        (from) {
          final list = draft.stickers.toList();
          final moved = list.removeAt(from);
          list.insert(index, moved);
          setState(() {
            draft = draft.withStickers(list);
            stickerTab = true;
            stickerIndex = index;
            selected = null;
          });
        },
      );
    }

    Widget part(CardPart key) {
      final v = draft.elements[key]!;
      return row<CardPart>(
        key,
        key.label,
        Icon(
          key == CardPart.icon ? widget.subject.icon : Icons.title,
          size: 17,
        ),
        selected == key,
        v.visible,
        v.locked,
        () => selectPart(key),
        () => setState(
          () => draft = draft.change('visible', !v.visible, part: key),
        ),
        () => setState(
          () => draft = draft.change('locked', !v.locked, part: key),
        ),
        (from) {
          final index = parts.indexOf(key);
          parts.remove(from);
          parts.insert(index, from);
          setState(() {
            for (var i = 0; i < parts.length; i++) {
              draft = draft.change('layer', parts.length - i, part: parts[i]);
            }
            selected = from;
            stickerIndex = null;
            stickerTab = false;
          });
        },
      );
    }

    return RepaintBoundary(
      child: Container(
        width: 200,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 8),
                const Icon(Icons.layers_outlined, size: 18),
                const SizedBox(width: 6),
                const Text('图层', style: TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                IconButton(
                  tooltip: '添加贴纸',
                  onPressed: () => selectSticker(null),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (draft.stickers.isNotEmpty) ...[
                    for (var i = draft.stickers.length - 1; i >= 0; i--) art(i),
                    const Divider(),
                  ],
                  for (final key in parts) part(key),
                  const Divider(),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.wallpaper_rounded),
                      title: const Text('卡片背景'),
                      selected: selected == null && !stickerTab,
                      onTap: () => selectPart(null),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(6),
              child: Text('拖动左侧手柄调整组内顺序', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }

  Widget stickerTools(
    ZuoyetieTokens t,
    CardStyle currentDraft,
    Widget gallery,
  ) {
    final layers = currentDraft.stickers;
    final i = stickerIndex != null && stickerIndex! < layers.length
        ? stickerIndex
        : null;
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
      setState(() {
        draft = currentDraft.withStickers(copy);
        stickerTab = true;
        stickerIndex = to;
        selected = null;
      });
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
                onPressed: () =>
                    addSticker(layer.move(themeArt: false, locked: false)),
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: '移除贴纸',
                onPressed: () {
                  setState(() {
                    draft = currentDraft.withStickers(
                      layers.toList()..removeAt(i),
                    );
                    error = '';
                    stickerTab = true;
                    selected = null;
                    stickerIndex = layers.length == 1
                        ? null
                        : (i - 1).clamp(0, layers.length - 2);
                  });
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
                    child: StickerImage(layers[k], cacheSize: 64),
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
          toggle('为贴纸留出右侧空间', 'reserveSpace', currentDraft.reserveSpace),
        ],
        const SizedBox(height: 16),
        const Text('内置贴纸', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        gallery,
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
    final showLayers = layersOpen ?? MediaQuery.sizeOf(context).width >= 1050;
    final real = hw.db.itemsFor(hw.activeDate, subject.id);
    final examples = sample || real.isEmpty;
    final spec = kBubbleThemeMap[theme];
    final p = selected;
    final previewItems = examples
        ? [
            HomeworkItem(
              id: 'sample',
              book: hw.db.booksOf(subject.id).firstOrNull?.name ?? '练习册',
              detail: 'P42–44',
              due: '明早交',
              lessonTitle: '第三单元 · 综合练习',
              note: '第 5 题选做，订正请用红笔',
              source: 'ai-lab',
              ts: 1,
            ),
          ]
        : real;
    final others = hw.db.subjects.where(
      (e) =>
          e.id != subject.id &&
          (hw.db.styles.containsKey(e.id) || hw.db.cardBg.containsKey(e.id)),
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1340, maxHeight: 840),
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
                  IconButton(
                    tooltip: '图层面板',
                    isSelected: showLayers,
                    icon: const Icon(Icons.layers_outlined),
                    onPressed: () => setState(() => layersOpen = !showLayers),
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
                    if (showLayers) ...[
                      layerPanel(t),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      flex: showLayers ? 12 : 11,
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
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: ScrollConfiguration(
                                  behavior: ScrollConfiguration.of(context)
                                      .copyWith(dragDevices: const {}),
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 20,
                                    ),
                                    child: RepaintBoundary(
                                      child: ValueListenableBuilder<CardStyle>(
                                        valueListenable: _draftNotifier,
                                        builder: (context, currentDraft, _) =>
                                            DesignedCard(
                                              style: currentDraft,
                                              subject: subject,
                                              font: 17,
                                              theme: spec,
                                              selected: p,
                                              stickerIndex: stickerIndex,
                                              onStickerSelect: selectSticker,
                                              onStickerChange: changeSticker,
                                              onTransform:
                                                  (part, key, value) =>
                                                      _updateDraftFast(
                                                        draft.change(
                                                          key,
                                                          value,
                                                          part: part,
                                                        ),
                                                      ),
                                              items: previewItems,
                                              onSelect: selectPart,
                                              onPlace:
                                                  (part, x, y, width) =>
                                                      _updateDraftFast(
                                                        draft.placePart(
                                                          part,
                                                          x: x,
                                                          y: y,
                                                          width: width,
                                                        ),
                                                      ),
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              stickerTab
                                  ? '拖动贴纸移动，右上角旋转，右下角缩放。'
                                  : '点选内容后拖动，使用圆形手柄旋转、方形手柄缩放。',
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
                            child: ValueListenableBuilder<CardStyle>(
                              valueListenable: _draftNotifier,
                              child: _BuiltinStickerGallery(
                                themeId: t.themeId,
                                onAdd: (id) =>
                                    addSticker(CardSticker.builtin(id)),
                              ),
                              builder: (context, currentDraft, galleryChild) {
                                final s = currentDraft.elements[p];
                                return ListView(
                                  key: ValueKey(
                                    stickerTab
                                        ? 'stickers'
                                        : p?.name ?? 'surface',
                                  ),
                                  padding: const EdgeInsets.only(right: 12),
                                  children: [
                                    if (stickerTab)
                                      stickerTools(
                                        t,
                                        currentDraft,
                                        galleryChild!,
                                      )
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
                                                            setState(() {
                                                              theme = id;
                                                              draft = draft
                                                                  .editableTheme(
                                                                    id,
                                                                    replace:
                                                                        true,
                                                                  );
                                                              stickerIndex =
                                                                  null;
                                                            }),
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
                                          if (currentDraft.image != null)
                                            TextButton(
                                              onPressed: () => setState(
                                                () => draft =
                                                    draft.change('texture', .32)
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
                                      colors('底色', 'fill', currentDraft.fill),
                                      colors(
                                        '强调色',
                                        'accent',
                                        currentDraft.accent,
                                      ),
                                      slider(
                                        '背景浓度',
                                        'texture',
                                        currentDraft.texture,
                                        0,
                                        1,
                                      ),
                                      slider(
                                        '圆角',
                                        'radius',
                                        currentDraft.radius,
                                        0,
                                        48,
                                      ),
                                      slider(
                                        '描边',
                                        'border',
                                        currentDraft.border,
                                        0,
                                        6,
                                      ),
                                      slider(
                                        '投影',
                                        'shadow',
                                        currentDraft.shadow,
                                        0,
                                        30,
                                      ),
                                      slider(
                                        '内边距',
                                        'padding',
                                        currentDraft.padding,
                                        .2,
                                        2,
                                      ),
                                      slider(
                                        '标题区高度',
                                        'heading',
                                        currentDraft.heading,
                                        0,
                                        18,
                                      ),
                                      slider(
                                        '作业间距',
                                        'gap',
                                        currentDraft.gap,
                                        0,
                                        3,
                                      ),
                                      toggle(
                                        '顶端色条',
                                        'stripe',
                                        currentDraft.stripe,
                                      ),
                                      toggle(
                                        '作业分隔线',
                                        'divider',
                                        currentDraft.divider,
                                      ),
                                    ] else ...[
                                      DropdownButton<CardPart>(
                                        isExpanded: true,
                                        value: p,
                                        items: [
                                          for (final part in CardPart.values
                                              .where(
                                                (v) => v != CardPart.sticker,
                                              ))
                                            DropdownMenuItem(
                                              value: part,
                                              child: Text(part.label),
                                            ),
                                        ],
                                        onChanged: selectPart,
                                      ),
                                      toggle(
                                        '显示${p.label}',
                                        'visible',
                                        s.visible,
                                      ),
                                      if (p == CardPart.caption)
                                        TextField(
                                          controller: caption,
                                          maxLength: 40,
                                          onChanged: (v) => _updateDraftFast(
                                            draft.change('caption', v),
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: '自定文字',
                                          ),
                                        ),
                                      slider('水平位置', 'x', s.x, 0, 1),
                                      slider('垂直位置', 'y', s.y, 0, 16),
                                      slider('宽度', 'width', s.width, .05, 1),
                                      slider('大小', 'size', s.size, .5, 6),
                                      slider(
                                        '旋转',
                                        'rotation',
                                        s.rotation,
                                        -180,
                                        180,
                                      ),
                                      slider(
                                        '不透明度',
                                        'opacity',
                                        s.opacity,
                                        .1,
                                        1,
                                      ),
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
                                );
                              },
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

/// Static cached built-in sticker picker so dragging/sliding never repaints
/// all 20 sticker thumbnails.
class _BuiltinStickerGallery extends StatelessWidget {
  const _BuiltinStickerGallery({required this.themeId, required this.onAdd});

  final String themeId;
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final b in kBubbleThemes)
            Tooltip(
              message: '添加${b.mascotName}',
              child: InkWell(
                onTap: () => onAdd(b.id),
                child: Container(
                  width: 60,
                  height: 60,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: b.bgForTheme(themeId),
                  ),
                  child: Image.asset(
                    b.stickerAsset,
                    fit: BoxFit.contain,
                    cacheWidth: 96,
                    filterQuality: FilterQuality.low,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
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
