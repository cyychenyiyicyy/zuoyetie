import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/card_readability.dart';
import '../../../domain/entities/card_style.dart';
import '../../../domain/entities/homework_item.dart';
import '../../common/modal_dialog_helper.dart';
import '../board/designed_card.dart';
import '../board/sticker_canvas.dart';
import '../plugins/plugin_extension_host.dart';
import 'background_market_dialog.dart';

enum _StudioRailTool { elements, stickers, background, layers }

class CardStudio extends ConsumerStatefulWidget {
  const CardStudio({
    super.key,
    required this.subject,
    this.targetSubjects,
    this.chooseStickers,
    this.chooseBackground,
    this.onDesignSaved,
  });

  final Future<List<XFile>> Function()? chooseStickers;
  final Future<XFile?> Function()? chooseBackground;
  final SubjectConfig subject;
  final void Function(CardStyle? style, String? theme)? onDesignSaved;

  /// When non-empty with >1 subject, saving applies this style uniformly to all targets.
  final List<SubjectConfig>? targetSubjects;

  @override
  ConsumerState<CardStudio> createState() => _StudioState();
}

class _StudioState extends ConsumerState<CardStudio> {
  late final ValueNotifier<CardStyle> _draftNotifier;
  CardStyle get draft => _draftNotifier.value;
  set draft(CardStyle value) => _draftNotifier.value = value;

  String? theme;
  CardPart? selected;
  final Set<CardPart> _selectedParts = <CardPart>{};
  bool _multiSelectMode = false;

  int? stickerIndex;
  bool stickerTab = false;
  bool importing = false;
  bool? drawerOpen;
  _StudioRailTool _railTool = _StudioRailTool.elements;

  bool sample = false;
  bool saving = false;
  bool _loadedFromDb = false;
  String error = '';
  final caption = TextEditingController();
  Uint8List? _sampledImageRef;
  ImageLuminanceStats? _imageStats;
  int _sampleSeq = 0;

  List<SubjectConfig> get _targets {
    final list = widget.targetSubjects;
    if (list != null && list.isNotEmpty) return list;
    return <SubjectConfig>[widget.subject];
  }

  bool get _isBatchSubjects => _targets.length > 1;
  bool get _isMultiParts => _selectedParts.length > 1;

  @override
  void initState() {
    super.initState();
    _draftNotifier = ValueNotifier<CardStyle>(CardStyle.fromJson(null));
    _loadedFromDb = ref.read(homeworkControllerProvider).loaded;
    load(widget.subject.id);
  }

  void load(String id) {
    final db = ref.read(homeworkControllerProvider).db;
    stickerIndex = null;
    stickerTab = false;
    selected = null;
    _selectedParts.clear();
    var loaded = db.displayStyle(id) ?? CardStyle.fromJson(null);
    theme = db.displayBackground(id)?.theme;
    loaded = loaded.editableTheme(theme);
    _draftNotifier.value = loaded;
    caption.text = loaded.caption;
    _refreshImageStats(loaded.image);
  }

  void _refreshImageStats(Uint8List? bytes) {
    if (identical(bytes, _sampledImageRef)) return;
    _sampledImageRef = bytes;
    if (bytes == null) {
      if (_imageStats != null && mounted) {
        setState(() => _imageStats = null);
      } else {
        _imageStats = null;
      }
      return;
    }
    final seq = ++_sampleSeq;
    unawaited(
      CardReadabilityAnalyzer.sampleImageStats(bytes).then((stats) {
        if (!mounted || seq != _sampleSeq) return;
        setState(() => _imageStats = stats);
      }),
    );
  }

  Widget _buildReadabilityBanner(
    ZuoyetieTokens t,
    CardStyle currentDraft,
    BubbleThemeSpec? spec,
  ) {
    if (!identical(currentDraft.image, _sampledImageRef)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshImageStats(currentDraft.image);
      });
    }
    final report = CardReadabilityAnalyzer.evaluate(
      style: currentDraft,
      subject: widget.subject,
      tokens: t,
      bubbleTheme: spec,
      imageStats: _imageStats,
    );
    final issue = report.issues.firstOrNull;
    final label = issue == null
        ? report.contrastSummary
        : '${issue.label}对比度 ${issue.contrastRatio.toStringAsFixed(1)}∶1，建议 ${issue.requiredRatio.toStringAsFixed(1)}∶1';
    return Container(
      key: const ValueKey('card-readability-banner'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: t.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.contrast_rounded,
            size: 16,
            color: report.passed ? t.onSurfaceVariant : t.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: t.onSurface),
            ),
          ),
          if (!report.passed) ...<Widget>[
            const SizedBox(width: 8),
            FilledButton.tonal(
              key: const ValueKey('card-readability-autofix-btn'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
              onPressed: () {
                final fixed = CardReadabilityAnalyzer.autoFix(
                  style: currentDraft,
                  subject: widget.subject,
                  tokens: t,
                  bubbleTheme: spec,
                  imageStats: _imageStats,
                );
                setState(() => draft = fixed);
              },
              child: const Text('调整配色', style: TextStyle(fontSize: 12)),
            ),
          ],
        ],
      ),
    );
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
    if (_isMultiParts) {
      changeMulti(key, value);
      return;
    }
    final next = draft.change(key, value, part: selected);
    if (key == 'visible' || key == 'locked' || key == 'layer') {
      setState(() => _draftNotifier.value = next);
    } else {
      _updateDraftFast(next);
    }
  }

  void changeMulti(String key, dynamic value) {
    var next = draft;
    for (final p in _selectedParts) {
      next = next.change(key, value, part: p);
    }
    if (key == 'visible' || key == 'locked' || key == 'layer') {
      setState(() => _draftNotifier.value = next);
    } else {
      _updateDraftFast(next);
    }
  }

  void _alignSelectedParts(double targetX, int targetAlign) {
    var next = draft;
    for (final p in _selectedParts) {
      next = next
          .change('x', targetX, part: p)
          .change('align', targetAlign, part: p);
    }
    _updateDraftFast(next);
  }

  bool _isMultiModifierHeld() {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight) ||
        keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight) ||
        keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
  }

  void selectPart(CardPart? value, {bool? forceToggle}) {
    if (value == null) {
      if (selected == null &&
          _selectedParts.isEmpty &&
          stickerIndex == null &&
          !stickerTab) {
        return;
      }
      setState(() {
        selected = null;
        _selectedParts.clear();
        stickerIndex = null;
        stickerTab = false;
      });
      return;
    }

    final shouldToggle =
        forceToggle ?? (_multiSelectMode || _isMultiModifierHeld());
    setState(() {
      stickerIndex = null;
      stickerTab = false;
      if (shouldToggle) {
        if (_selectedParts.contains(value)) {
          _selectedParts.remove(value);
          selected = _selectedParts.isEmpty ? null : _selectedParts.last;
        } else {
          if (selected != null && _selectedParts.isEmpty) {
            _selectedParts.add(selected!);
          }
          _selectedParts.add(value);
          selected = value;
        }
      } else {
        _selectedParts
          ..clear()
          ..add(value);
        selected = value;
      }
    });
  }

  void selectSticker(int? index) {
    setState(() {
      stickerTab = true;
      stickerIndex = index;
      selected = null;
      _selectedParts.clear();
      _railTool = _StudioRailTool.stickers;
    });
  }

  void _addOrActivateCaption() {
    var next = draft.change('visible', true, part: CardPart.caption);
    if (next.caption.trim().isEmpty) {
      const starter = '认真完成，按时上交';
      next = next.change('caption', starter);
      caption.text = starter;
    }
    setState(() {
      draft = next;
      selected = CardPart.caption;
      _selectedParts
        ..clear()
        ..add(CardPart.caption);
      stickerTab = false;
      stickerIndex = null;
    });
  }

  void _addOrSelectElement(CardPart part) {
    final current = draft.elements[part]!;
    if (!current.visible) {
      var next = draft.change('visible', true, part: part);
      if (part == CardPart.caption && next.caption.trim().isEmpty) {
        const starter = '认真完成，按时上交';
        next = next.change('caption', starter);
        caption.text = starter;
      }
      setState(() {
        draft = next;
        selected = part;
        _selectedParts
          ..clear()
          ..add(part);
        stickerTab = false;
        stickerIndex = null;
      });
    } else {
      selectPart(part);
    }
  }

  void _applyPreset(String presetId) {
    var next = draft.autoLayout();
    switch (presetId) {
      case 'classic':
        next = next
            .change('radius', 20.0)
            .change('stripe', false)
            .change('divider', true)
            .change('visible', true, part: CardPart.number)
            .change('visible', true, part: CardPart.lesson)
            .change('visible', true, part: CardPart.due)
            .change('visible', true, part: CardPart.note)
            .change('size', CardPart.title.size, part: CardPart.title)
            .change('size', CardPart.book.size, part: CardPart.book)
            .change('size', CardPart.detail.size, part: CardPart.detail);
      case 'large':
        next = next
            .change('radius', 22.0)
            .change('stripe', true)
            .change('size', 1.45, part: CardPart.title)
            .change('size', 1.18, part: CardPart.book)
            .change('size', 1.22, part: CardPart.detail)
            .change('bold', true, part: CardPart.detail);
      case 'minimal':
        next = next
            .change('radius', 18.0)
            .change('divider', false)
            .change('stripe', false)
            .change('visible', false, part: CardPart.source)
            .change('visible', false, part: CardPart.lesson)
            .change('visible', true, part: CardPart.book)
            .change('visible', true, part: CardPart.detail)
            .change('visible', true, part: CardPart.due);
    }
    setState(() {
      draft = next;
      selected = null;
      _selectedParts.clear();
      stickerTab = false;
      stickerIndex = null;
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
          final hwState = ref.read(homeworkControllerProvider);
          final sBytes = sticker.bytes;
          final decision = await ref
              .read(pluginControllerProvider.notifier)
              .runBeforeHook(
                event: 'cardStyle.beforeAddSticker',
                payload: <String, dynamic>{
                  'subjectIds': _targets.map((s) => s.id).toList(),
                  'fileName': file.name,
                  if (sBytes != null) 'sizeBytes': sBytes.length,
                  if (sBytes != null) 'base64Preview': base64Encode(sBytes),
                },
                db: hwState.db,
                activeDate: hwState.activeDate,
              );
          if (!mounted) return;
          if (!decision.allow) {
            await showPluginHookRejectionDialog(context, decision);
            continue;
          }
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

  Future<void> pickImage() async {
    const formats = XTypeGroup(
      label: '图片',
      extensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    final file =
        await (widget.chooseBackground?.call() ??
            openFile(acceptedTypeGroups: const [formats]));
    if (file == null) return;
    try {
      if (await file.length() > 15 * 1024 * 1024) throw const FormatException();
      final bytes = await file.readAsBytes();
      // L8: Verify PNG/JPEG/WebP magic bytes before invoking native image decoder.
      if (!CardStyle.isValidImageBytes(bytes)) throw const FormatException();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 800,
        allowUpscaling: false,
      );
      Uint8List? pngBytes;
      var imgW = 0;
      var imgH = 0;
      try {
        final frame = await codec.getNextFrame();
        try {
          // L8: Guard decoded pixel dimensions against decompression bombs.
          if (frame.image.width <= 0 ||
              frame.image.height <= 0 ||
              frame.image.width > 4096 ||
              frame.image.height > 4096 ||
              frame.image.width * frame.image.height > 16000000) {
            throw const FormatException();
          }
          imgW = frame.image.width;
          imgH = frame.image.height;
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data == null || data.lengthInBytes > 1800000) {
            throw const FormatException();
          }
          pngBytes = data.buffer.asUint8List();
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
      if (!mounted) return;
      final hwState = ref.read(homeworkControllerProvider);
      final decision = await ref
          .read(pluginControllerProvider.notifier)
          .runBeforeHook(
            event: 'cardStyle.beforeSetBackground',
            payload: <String, dynamic>{
              'subjectIds': _targets.map((s) => s.id).toList(),
              'fileName': file.name,
              'sizeBytes': pngBytes.length,
              'width': imgW,
              'height': imgH,
              'mimeType': 'image/png',
              'base64Preview': base64Encode(pngBytes),
            },
            db: hwState.db,
            activeDate: hwState.activeDate,
          );
      if (!mounted) return;
      if (!decision.allow) {
        setState(() => error = decision.rejectMessage ?? '图片未通过插件审查');
        await showPluginHookRejectionDialog(context, decision);
        return;
      }
      setState(() {
        draft = draft.change('texture', .5)
          ..image = pngBytes
          ..imageFile = null;
        error = '';
      });
      _refreshImageStats(pngBytes);
    } catch (_) {
      if (mounted) {
        setState(() => error = '无法载入，请选用 15 MB 以内的有效 PNG/JPG/WebP 图片。');
      }
    }
  }

  Future<void> save({bool reset = false}) async {
    if (saving) return;
    setState(() {
      saving = true;
      error = '';
    });
    try {
      if (widget.onDesignSaved != null) {
        widget.onDesignSaved!(reset ? null : draft, reset ? null : theme);
        if (mounted) Navigator.pop(context);
        return;
      }
      final hwState = ref.read(homeworkControllerProvider);
      final decision = await ref
          .read(pluginControllerProvider.notifier)
          .runBeforeHook(
            event: 'cardStyle.beforeSave',
            payload: <String, dynamic>{
              'subjectIds': _targets.map((s) => s.id).toList(),
              'reset': reset,
              'theme': theme,
              'hasCustomImage': draft.image != null,
              'stickerCount': draft.stickers.length,
            },
            db: hwState.db,
            activeDate: hwState.activeDate,
          );
      if (!mounted) return;
      if (!decision.allow) {
        setState(() {
          saving = false;
          error = decision.rejectMessage ?? '卡片样式未通过插件校验';
        });
        await showPluginHookRejectionDialog(context, decision);
        return;
      }
      await ref
          .read(homeworkControllerProvider.notifier)
          .saveStylesBatch(
            _targets.map((s) => s.id).toList(),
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

  // ---------------- Canva-style Left Rail & Tool Drawers ----------------

  Widget _buildLeftRail(ZuoyetieTokens t) {
    final items = <(_StudioRailTool, IconData, String)>[
      (_StudioRailTool.elements, Icons.add_box_outlined, '添加'),
      (_StudioRailTool.stickers, Icons.layers_outlined, '素材'),
      (_StudioRailTool.background, Icons.wallpaper_outlined, '背景'),
      (_StudioRailTool.layers, Icons.layers_outlined, '图层'),
    ];
    return Container(
      width: 68,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: <Widget>[
          for (final entry in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: _railTool == entry.$1
                    ? t.primary.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  key: ValueKey('studio-rail-${entry.$1.name}'),
                  onTap: () => setState(() {
                    _railTool = entry.$1;
                    drawerOpen = true;
                  }),
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    width: 56,
                    height: 54,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          entry.$2,
                          size: 21,
                          color: _railTool == entry.$1
                              ? t.onPrimaryContainer
                              : t.onSurfaceVariant,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          entry.$3,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: _railTool == entry.$1
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: _railTool == entry.$1
                                ? t.onPrimaryContainer
                                : t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLeftDrawer(ZuoyetieTokens t, Widget galleryChild) {
    return RepaintBoundary(
      child: Container(
        width: 236,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: ValueListenableBuilder<CardStyle>(
          valueListenable: _draftNotifier,
          child: galleryChild,
          builder: (context, currentDraft, gallery) {
            return switch (_railTool) {
              _StudioRailTool.elements => _buildElementsDrawer(t, currentDraft),
              _StudioRailTool.stickers => _buildQuickStickersDrawer(
                t,
                currentDraft,
                gallery!,
              ),
              _StudioRailTool.background => _buildQuickBackgroundDrawer(
                t,
                currentDraft,
              ),
              _StudioRailTool.layers => _buildLayersDrawer(t, currentDraft),
            };
          },
        ),
      ),
    );
  }

  /// Canva-style beginner-friendly Add Elements drawer.
  Widget _buildElementsDrawer(ZuoyetieTokens t, CardStyle currentDraft) {
    final parts = CardPart.values.where((v) => v != CardPart.sticker).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 2, 4, 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.add_box_outlined, size: 18),
              SizedBox(width: 6),
              Text(
                '新增与开关元素',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: <Widget>[
              // Quick 1-click Canva Action Cards
              _StudioActionCard(
                key: const ValueKey('add-caption-btn'),
                icon: Icons.text_fields_rounded,
                title: '添加标语 / 提示文字',
                subtitle: '在卡片上加一句提醒或口号',
                accent: t.primary,
                onTap: _addOrActivateCaption,
              ),
              const SizedBox(height: 6),
              _StudioActionCard(
                icon: Icons.add_photo_alternate_outlined,
                title: '上传图片 / 贴纸',
                subtitle: '支持透明 PNG，自由拖放缩放',
                accent: const Color(0xFF285EAD),
                onTap: importing ? null : importStickers,
              ),
              const SizedBox(height: 6),
              _StudioActionCard(
                icon: Icons.layers_outlined,
                title: '套用插画主题',
                subtitle: '选择背景与贴纸',
                accent: const Color(0xFFB45A27),
                onTap: () => _openThemeMarket(),
              ),
              const SizedBox(height: 12),

              // 1-Click Beginner Templates
              Text(
                '排版',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: t.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ActionChip(
                    avatar: const Icon(Icons.view_agenda_outlined, size: 15),
                    label: const Text('标准清爽'),
                    onPressed: () => _applyPreset('classic'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.format_size_rounded, size: 15),
                    label: const Text('大字醒目'),
                    onPressed: () => _applyPreset('large'),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.filter_none_rounded, size: 15),
                    label: const Text('极简聚焦'),
                    onPressed: () => _applyPreset('minimal'),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // All Card Elements with visual Add / Shown status
              Text(
                '卡片内置元素（点一下选中/显示）',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: t.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              for (final part in parts)
                _ElementToggleCard(
                  part: part,
                  subjectIcon: widget.subject.icon,
                  visible: currentDraft.elements[part]!.visible,
                  selected: _selectedParts.contains(part) || selected == part,
                  onTap: () => _addOrSelectElement(part),
                  onToggleVisible: () => setState(() {
                    draft = draft.change(
                      'visible',
                      !currentDraft.elements[part]!.visible,
                      part: part,
                    );
                  }),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickStickersDrawer(
    ZuoyetieTokens t,
    CardStyle currentDraft,
    Widget gallery,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 2, 4, 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.layers_outlined, size: 18),
              SizedBox(width: 6),
              Text(
                '贴纸',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
        ),
        FilledButton.tonalIcon(
          onPressed:
              importing || currentDraft.stickers.length >= CardSticker.maxCount
              ? null
              : importStickers,
          icon: const Icon(Icons.upload_file_rounded, size: 18),
          label: Text(importing ? '正在导入…' : '上传本地贴纸'),
        ),
        const SizedBox(height: 8),
        Expanded(child: SingleChildScrollView(child: gallery)),
      ],
    );
  }

  Widget _buildQuickBackgroundDrawer(ZuoyetieTokens t, CardStyle currentDraft) {
    final spec = kBubbleThemeMap[theme];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 2, 4, 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.wallpaper_outlined, size: 18),
              SizedBox(width: 6),
              Text(
                '背景与配色',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: <Widget>[
              _StudioActionCard(
                icon: Icons.layers_outlined,
                title: spec == null ? '选择插画主题' : '当前主题：${spec.name}',
                subtitle: '选择插画',
                accent: t.primary,
                onTap: _openThemeMarket,
              ),
              const SizedBox(height: 8),
              _StudioActionCard(
                icon: Icons.image_outlined,
                title: '上传本地背景图',
                subtitle: '仅存本地备份，不占用云同步空间',
                accent: const Color(0xFF285EAD),
                onTap: pickImage,
              ),
              const SizedBox(height: 12),
              Text(
                '快捷底色',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: t.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              colors('底色', 'fill', currentDraft.fill, forceSurface: true),
              colors('强调色', 'accent', currentDraft.accent, forceSurface: true),
            ],
          ),
        ),
      ],
    );
  }

  /// Photoshop-style Layer Stack with Multi-Select checkboxes.
  Widget _buildLayersDrawer(ZuoyetieTokens t, CardStyle currentDraft) {
    final parts = CardPart.values.where((v) => v != CardPart.sticker).toList()
      ..sort((a, b) {
        final order = currentDraft.elements[b]!.layer.compareTo(
          currentDraft.elements[a]!.layer,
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
      ValueChanged<T> drop, {
      bool showCheckbox = false,
      bool checked = false,
    }) {
      return DragTarget<T>(
        onWillAcceptWithDetails: (event) => event.data != id,
        onAcceptWithDetails: (event) => drop(event.data),
        builder: (context, candidates, _) => Material(
          color: candidates.isNotEmpty
              ? t.primaryContainer
              : active
              ? t.primary.withValues(alpha: .15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: choose,
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 40,
              child: Row(
                children: [
                  if (showCheckbox)
                    SizedBox(
                      width: 28,
                      child: Checkbox(
                        visualDensity: VisualDensity.compact,
                        value: checked,
                        onChanged: (_) => choose(),
                      ),
                    )
                  else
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
                  SizedBox.square(dimension: 22, child: preview),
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
                    width: 30,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: locked ? '解锁' : '锁定位置',
                      onPressed: lock,
                      icon: Icon(
                        locked
                            ? Icons.lock_outline_rounded
                            : Icons.lock_open_rounded,
                        size: 15,
                        color: locked ? t.primary : t.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: visible ? '隐藏' : '显示',
                      onPressed: visibility,
                      icon: Icon(
                        visible
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 16,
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
      final v = currentDraft.stickers[index];
      return row<int>(
        index,
        kBubbleThemeMap[v.asset]?.mascotName ?? '本地图片',
        StickerImage(v, cacheSize: 64),
        stickerTab && stickerIndex == index,
        v.visible,
        v.locked,
        () => selectSticker(index),
        () =>
            changeSticker(index, v.move(visible: !v.visible), structural: true),
        () => changeSticker(index, v.move(locked: !v.locked), structural: true),
        (from) {
          final list = currentDraft.stickers.toList();
          final moved = list.removeAt(from);
          list.insert(index, moved);
          setState(() {
            draft = currentDraft.withStickers(list);
            stickerTab = true;
            stickerIndex = index;
            selected = null;
            _selectedParts.clear();
          });
        },
      );
    }

    Widget partRow(CardPart key) {
      final v = currentDraft.elements[key]!;
      final isSelected = _selectedParts.contains(key) || selected == key;
      return row<CardPart>(
        key,
        key.label,
        Icon(
          key == CardPart.icon ? widget.subject.icon : Icons.title,
          size: 16,
        ),
        isSelected,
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
            _selectedParts
              ..clear()
              ..add(from);
            stickerIndex = null;
            stickerTab = false;
          });
        },
        showCheckbox: _multiSelectMode,
        checked: _selectedParts.contains(key),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.layers_outlined, size: 18),
            const SizedBox(width: 6),
            const Text('图层', style: TextStyle(fontWeight: FontWeight.w800)),
            const Spacer(),
            FilterChip(
              key: const ValueKey('layers-multi-toggle'),
              visualDensity: VisualDensity.compact,
              label: const Text('多选', style: TextStyle(fontSize: 12)),
              selected: _multiSelectMode,
              onSelected: (v) => setState(() {
                _multiSelectMode = v;
                if (!v && _selectedParts.length > 1) {
                  final keep = selected ?? _selectedParts.last;
                  _selectedParts
                    ..clear()
                    ..add(keep);
                  selected = keep;
                }
              }),
            ),
          ],
        ),
        if (_multiSelectMode)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Row(
              children: <Widget>[
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () => setState(() {
                    _selectedParts
                      ..clear()
                      ..addAll(parts);
                    selected = parts.first;
                    stickerTab = false;
                    stickerIndex = null;
                  }),
                  child: const Text('全选元素'),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () => selectPart(null),
                  child: const Text('清空'),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              if (currentDraft.stickers.isNotEmpty) ...[
                for (var i = currentDraft.stickers.length - 1; i >= 0; i--)
                  art(i),
                const Divider(),
              ],
              for (final key in parts) partRow(key),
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
        Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            _multiSelectMode
                ? '勾选多个元素后，在右侧统一调整颜色/大小/对齐'
                : '拖动左侧手柄调图层顺序，按住 Shift 点选可多选',
            style: TextStyle(fontSize: 11.5, color: t.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  void _openThemeMarket() {
    showZuoyetieDialog<void>(
      context: context,
      builder: (_) => BackgroundMarketDialog(
        subject: widget.subject,
        currentThemeId: theme,
        onSelectTheme: (id) => setState(() {
          theme = id;
          draft = draft.editableTheme(id, replace: true);
          stickerIndex = null;
        }),
      ),
    );
  }

  // ---------------- Right Contextual Inspector ----------------

  Widget _buildMultiPartInspector(ZuoyetieTokens t, CardStyle currentDraft) {
    final partsList = _selectedParts.toList();
    final firstStyle = currentDraft.elements[partsList.first]!;
    final allVisible = partsList.every(
      (p) => currentDraft.elements[p]!.visible,
    );
    final allBold = partsList.every((p) => currentDraft.elements[p]!.bold);
    final allLocked = partsList.every((p) => currentDraft.elements[p]!.locked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: t.primaryContainer.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.select_all_rounded, size: 18, color: t.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '多选统一设置（已选 ${partsList.length} 个元素）',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: t.onSurface,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => selectPart(null),
                    child: const Text('退出'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: <Widget>[
                  for (final p in partsList)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        p.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onDeleted: () => selectPart(p, forceToggle: true),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Quick horizontal alignment bar (Canva / PS style)
        Text(
          '对齐画布',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: t.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _alignSelectedParts(0.0, 0),
                icon: const Icon(Icons.align_horizontal_left_rounded, size: 16),
                label: const Text('靠左'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _alignSelectedParts(0.5, 2),
                icon: const Icon(
                  Icons.align_horizontal_center_rounded,
                  size: 16,
                ),
                label: const Text('居中'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _alignSelectedParts(1.0, 1),
                icon: const Icon(
                  Icons.align_horizontal_right_rounded,
                  size: 16,
                ),
                label: const Text('靠右'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        toggle('统一显示', 'visible', allVisible),
        toggle('统一锁定位置', 'locked', allLocked),
        toggle('统一粗体', 'bold', allBold),
        slider('大小', 'size', firstStyle.size, .5, 6),
        slider('宽度', 'width', firstStyle.width, .05, 1),
        slider('不透明度', 'opacity', firstStyle.opacity, .1, 1),
        slider('旋转', 'rotation', firstStyle.rotation, -180, 180),
        colors('统一颜色', 'color', firstStyle.color),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('左对齐')),
            ButtonSegment(value: 2, label: Text('居中')),
            ButtonSegment(value: 1, label: Text('右对齐')),
          ],
          selected: {firstStyle.align},
          onSelectionChanged: (v) => changeMulti('align', v.first),
        ),
      ],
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
        _selectedParts.clear();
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
                    _selectedParts.clear();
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
          toggle('文字自动避让贴纸', 'reserveSpace', currentDraft.reserveSpace),
        ],
        const SizedBox(height: 16),
        const Text('内置贴纸', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        gallery,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    ref.listen<HomeworkState>(homeworkControllerProvider, (prev, next) {
      if (!_loadedFromDb && next.loaded) {
        _loadedFromDb = true;
        setState(() => load(widget.subject.id));
      }
    });
    final hw = ref.watch(homeworkControllerProvider);
    if (!_loadedFromDb && hw.loaded) {
      _loadedFromDb = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => load(widget.subject.id));
      });
    }
    final subject = widget.subject;
    final screenW = MediaQuery.sizeOf(context).width;
    final isCompactStudio = screenW < 820;
    final showDrawer = !isCompactStudio && (drawerOpen ?? screenW >= 1060);
    final readabilityEnabled = hw.db.prefs.cardReadabilityCheck;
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

    final sharedGallery = _BuiltinStickerGallery(
      themeId: t.pack.base,
      onAdd: (id) => addSticker(CardSticker.builtin(id)),
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1380, maxHeight: 860),
        child: Padding(
          padding: EdgeInsets.all(isCompactStudio ? 10 : 20),
          child: Column(
            children: [
              // Top Studio Header
              Row(
                children: [
                  if (!isCompactStudio)
                    Icon(subject.icon, color: t.accent(subject)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _isBatchSubjects
                              ? '统一设计 ${_targets.length} 个科目 · 卡片样式'
                              : '${subject.name} · 卡片样式',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: isCompactStudio ? 16 : 20,
                          ),
                        ),
                        if (_isBatchSubjects)
                          Text(
                            '保存后将同步应用到：${_targets.map((s) => s.name).join('、')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: t.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!isCompactStudio)
                    FilterChip(
                      key: const ValueKey('studio-multi-part-toggle'),
                      avatar: const Icon(Icons.checklist_rounded, size: 16),
                      label: Text(
                        _isMultiParts
                            ? '多选元素 (${_selectedParts.length})'
                            : '多选元素',
                      ),
                      selected: _multiSelectMode || _isMultiParts,
                      onSelected: (v) => setState(() {
                        _multiSelectMode = v;
                        if (!v && _selectedParts.length > 1) {
                          final keep = selected ?? _selectedParts.last;
                          _selectedParts
                            ..clear()
                            ..add(keep);
                          selected = keep;
                        }
                      }),
                    ),
                  const SizedBox(width: 8),
                  if (!isCompactStudio)
                    IconButton(
                      tooltip: showDrawer ? '收起左侧工具面板' : '展开左侧工具面板',
                      isSelected: showDrawer,
                      icon: const Icon(Icons.view_sidebar_outlined),
                      onPressed: () => setState(() => drawerOpen = !showDrawer),
                    ),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      draft = draft.autoLayout();
                      selected = null;
                      _selectedParts.clear();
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
              const SizedBox(height: 12),

              // 4-Zone Canva x Photoshop Workspace (collapses cleanly on narrow viewports)
              Expanded(
                child: isCompactStudio
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(
                            flex: 5,
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: t.surfaceContainer,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: t.outlineVariant.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Expanded(
                                    child: SingleChildScrollView(
                                      child: ValueListenableBuilder<CardStyle>(
                                        valueListenable: _draftNotifier,
                                        builder: (context, currentDraft, _) =>
                                            DesignedCard(
                                              style: currentDraft,
                                              subject: subject,
                                              font: 15,
                                              theme: spec,
                                              selected: p,
                                              selectedParts: _selectedParts,
                                              stickerIndex: stickerIndex,
                                              onStickerSelect: selectSticker,
                                              onStickerChange: changeSticker,
                                              items: previewItems,
                                              onSelect: selectPart,
                                            ),
                                      ),
                                    ),
                                  ),
                                  if (readabilityEnabled)
                                    ValueListenableBuilder<CardStyle>(
                                      valueListenable: _draftNotifier,
                                      builder: (context, currentDraft, _) =>
                                          _buildReadabilityBanner(
                                            t,
                                            currentDraft,
                                            spec,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            flex: 6,
                            child: ValueListenableBuilder<CardStyle>(
                              valueListenable: _draftNotifier,
                              child: sharedGallery,
                              builder: (context, currentDraft, galleryChild) =>
                                  ListView(
                                    padding: EdgeInsets.zero,
                                    children: <Widget>[
                                      colors(
                                        '底色',
                                        'fill',
                                        currentDraft.fill,
                                        forceSurface: true,
                                      ),
                                      colors(
                                        '强调色',
                                        'accent',
                                        currentDraft.accent,
                                        forceSurface: true,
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
                                      toggle(
                                        '文字自动避让贴纸',
                                        'reserveSpace',
                                        currentDraft.reserveSpace,
                                      ),
                                      const SizedBox(height: 8),
                                      galleryChild!,
                                    ],
                                  ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Zone 1: Far-left Canva Tool Rail
                          _buildLeftRail(t),
                          const SizedBox(width: 10),

                          // Zone 2: Collapsible Tool Drawer (Add Elements / Stickers / Background / Layers)
                          if (showDrawer) ...[
                            _buildLeftDrawer(t, sharedGallery),
                            const SizedBox(width: 12),
                          ],

                          // Zone 3: Interactive Artboard Canvas Stage
                          Expanded(
                            flex: showDrawer ? 12 : 13,
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: t.surfaceContainer,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: t.outlineVariant.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        examples ? '示例' : '当前作业',
                                        style: TextStyle(
                                          color: t.onSurfaceVariant,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (real.isNotEmpty)
                                        TextButton(
                                          onPressed: () =>
                                              setState(() => sample = !sample),
                                          child: Text(
                                            sample ? '使用当前作业' : '查看示例',
                                          ),
                                        ),
                                    ],
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onTap: () => selectPart(null),
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: ScrollConfiguration(
                                          behavior: ScrollConfiguration.of(
                                            context,
                                          ).copyWith(dragDevices: const {}),
                                          child: SingleChildScrollView(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 18,
                                            ),
                                            child: RepaintBoundary(
                                              child: ValueListenableBuilder<CardStyle>(
                                                valueListenable: _draftNotifier,
                                                builder:
                                                    (
                                                      context,
                                                      currentDraft,
                                                      _,
                                                    ) => DesignedCard(
                                                      style: currentDraft,
                                                      subject: subject,
                                                      font: 17,
                                                      theme: spec,
                                                      selected: p,
                                                      selectedParts:
                                                          _selectedParts,
                                                      stickerIndex:
                                                          stickerIndex,
                                                      onStickerSelect:
                                                          selectSticker,
                                                      onStickerChange:
                                                          changeSticker,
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
                                                      onPlace: (part, x, y, width) {
                                                        if (_isMultiParts &&
                                                            _selectedParts
                                                                .contains(
                                                                  part,
                                                                )) {
                                                          final orig = draft
                                                              .elements[part]!;
                                                          final dx = x - orig.x;
                                                          final dy = y - orig.y;
                                                          var next = draft;
                                                          for (final member
                                                              in _selectedParts) {
                                                            final cur = next
                                                                .elements[member]!;
                                                            next = next.placePart(
                                                              member,
                                                              x: cur.x + dx,
                                                              y: cur.y + dy,
                                                              width:
                                                                  member == part
                                                                  ? width
                                                                  : cur.width,
                                                            );
                                                          }
                                                          _updateDraftFast(
                                                            next,
                                                          );
                                                        } else {
                                                          _updateDraftFast(
                                                            draft.placePart(
                                                              part,
                                                              x: x,
                                                              y: y,
                                                              width: width,
                                                            ),
                                                          );
                                                        }
                                                      },
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (readabilityEnabled)
                                    ValueListenableBuilder<CardStyle>(
                                      valueListenable: _draftNotifier,
                                      builder: (context, currentDraft, _) =>
                                          _buildReadabilityBanner(
                                            t,
                                            currentDraft,
                                            spec,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),

                          // Zone 4: Right Contextual Properties Inspector
                          Expanded(
                            flex: 8,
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
                                        : (p == null && !_isMultiParts)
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
                                        forceToggle: false,
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: ValueListenableBuilder<CardStyle>(
                                    valueListenable: _draftNotifier,
                                    child: sharedGallery,
                                    builder:
                                        (context, currentDraft, galleryChild) {
                                          final s = currentDraft.elements[p];
                                          return ListView(
                                            key: ValueKey(
                                              stickerTab
                                                  ? 'stickers'
                                                  : _isMultiParts
                                                  ? 'multi-parts'
                                                  : p?.name ?? 'surface',
                                            ),
                                            padding: const EdgeInsets.only(
                                              right: 8,
                                            ),
                                            children: [
                                              if (stickerTab)
                                                stickerTools(
                                                  t,
                                                  currentDraft,
                                                  galleryChild!,
                                                )
                                              else if (_isMultiParts)
                                                _buildMultiPartInspector(
                                                  t,
                                                  currentDraft,
                                                )
                                              else if (p == null ||
                                                  s == null) ...[
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: [
                                                    FilledButton.tonalIcon(
                                                      onPressed:
                                                          _openThemeMarket,
                                                      icon: const Icon(
                                                        Icons.layers_outlined,
                                                        size: 18,
                                                      ),
                                                      label: Text(
                                                        spec?.name ?? '主题插画',
                                                      ),
                                                    ),
                                                    OutlinedButton.icon(
                                                      onPressed: pickImage,
                                                      icon: const Icon(
                                                        Icons.image_outlined,
                                                        size: 18,
                                                      ),
                                                      label: const Text('本地图片'),
                                                    ),
                                                    if (currentDraft.image !=
                                                        null)
                                                      TextButton(
                                                        onPressed: () =>
                                                            setState(
                                                              () => draft =
                                                                  draft.change(
                                                                      'texture',
                                                                      .32,
                                                                    )
                                                                    ..image =
                                                                        null
                                                                    ..imageFile =
                                                                        null,
                                                            ),
                                                        child: const Text(
                                                          '移除图片',
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 8),
                                                Text(
                                                  widget.onDesignSaved != null
                                                      ? '保存后随科目样式下发'
                                                      : hw.db.control.isManagedDevice
                                                      ? '背景图片会同步到集控管理预览'
                                                      : '图片仅保存在本机',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: t.onSurfaceVariant,
                                                  ),
                                                ),
                                                colors(
                                                  '底色',
                                                  'fill',
                                                  currentDraft.fill,
                                                ),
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
                                                ExpansionTile(
                                                  tilePadding: EdgeInsets.zero,
                                                  title: const Text(
                                                    '边框与排版',
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                  children: [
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
                                                  ],
                                                ),
                                              ] else ...[
                                                DropdownButton<CardPart>(
                                                  isExpanded: true,
                                                  value: p,
                                                  items: [
                                                    for (final part
                                                        in CardPart.values
                                                            .where(
                                                              (v) =>
                                                                  v !=
                                                                  CardPart
                                                                      .sticker,
                                                            ))
                                                      DropdownMenuItem(
                                                        value: part,
                                                        child: Text(part.label),
                                                      ),
                                                  ],
                                                  onChanged: (v) => selectPart(
                                                    v,
                                                    forceToggle: false,
                                                  ),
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
                                                    onChanged: (v) =>
                                                        _updateDraftFast(
                                                          draft.change(
                                                            'caption',
                                                            v,
                                                          ),
                                                        ),
                                                    decoration:
                                                        const InputDecoration(
                                                          labelText: '自定文字',
                                                        ),
                                                  ),
                                                slider('水平位置', 'x', s.x, 0, 1),
                                                slider('垂直位置', 'y', s.y, 0, 16),
                                                slider(
                                                  '宽度',
                                                  'width',
                                                  s.width,
                                                  .05,
                                                  1,
                                                ),
                                                slider(
                                                  '大小',
                                                  'size',
                                                  s.size,
                                                  .5,
                                                  6,
                                                ),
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
                                                  colors(
                                                    '颜色',
                                                    'color',
                                                    s.color,
                                                  ),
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
                                                        change(
                                                          'align',
                                                          v.first,
                                                        ),
                                                  ),
                                                ],
                                                TextButton(
                                                  onPressed: () => setState(() {
                                                    for (final e
                                                        in PartStyle.read(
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
              const SizedBox(height: 12),

              // Bottom Footer Actions
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      if (await confirmAction(
                        context,
                        _isBatchSubjects
                            ? '恢复已选 ${_targets.length} 科默认卡片？'
                            : '恢复默认卡片？',
                        '将清除自定义布局、背景和所有贴纸。',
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
                    label: Text(
                      _isBatchSubjects ? '保存并应用到 ${_targets.length} 科' : '保存样式',
                    ),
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

  String _formatSliderValue(String key, double value) {
    return switch (key) {
      'texture' || 'opacity' || 'x' || 'width' => '${(value * 100).round()}%',
      'rotation' => '${value.round()}°',
      'radius' || 'shadow' => '${value.round()}px',
      'layer' => 'L${value.round()}',
      'size' => '${(value * 100).round()}%',
      _ => value.toStringAsFixed(1),
    };
  }

  Widget slider(
    String label,
    String key,
    double value,
    double min,
    double max,
  ) => Row(
    children: [
      SizedBox(
        width: 74,
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
      Expanded(
        child: Slider(
          min: min,
          max: max,
          value: value.clamp(min, max),
          divisions: key == 'layer' ? 12 : 200,
          onChanged: (v) => change(key, v),
        ),
      ),
      SizedBox(
        width: 48,
        child: Text(
          _formatSliderValue(key, value),
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 12),
        ),
      ),
    ],
  );

  Widget colors(
    String label,
    String key,
    int? current, {
    bool forceSurface = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Wrap(
      spacing: 5,
      runSpacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 48,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        for (final color in <int?>[
          null,
          0xffffffff,
          0xff192926,
          0xff006d40,
          0xff285ead,
          0xffb45a27,
          0xffe8f3ff,
          0xfffff3ce,
          0xffeae5ff,
        ])
          InkWell(
            onTap: () => forceSurface
                ? _updateDraftFast(draft.change(key, color))
                : change(key, color),
            borderRadius: BorderRadius.circular(15),
            child: Container(
              width: 23,
              height: 23,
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
              final nextColor = int.parse(v, radix: 16) | 0xff000000;
              if (forceSurface) {
                _updateDraftFast(draft.change(key, nextColor));
              } else {
                change(key, nextColor);
              }
            }
          },
        ),
      ],
    ),
  );
}

class _StudioActionCard extends StatelessWidget {
  const _StudioActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: t.surfaceContainerLow,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: accent.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: t.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ElementToggleCard extends StatelessWidget {
  const _ElementToggleCard({
    required this.part,
    required this.subjectIcon,
    required this.visible,
    required this.selected,
    required this.onTap,
    required this.onToggleVisible,
  });

  final CardPart part;
  final IconData subjectIcon;
  final bool visible;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggleVisible;

  IconData _iconForPart() => switch (part) {
    CardPart.icon => subjectIcon,
    CardPart.title => Icons.title_rounded,
    CardPart.count => Icons.tag_rounded,
    CardPart.caption => Icons.short_text_rounded,
    CardPart.number => Icons.format_list_numbered_rounded,
    CardPart.book => Icons.menu_book_rounded,
    CardPart.detail => Icons.notes_rounded,
    CardPart.lesson => Icons.school_outlined,
    CardPart.due => Icons.schedule_rounded,
    CardPart.source => Icons.layers_outlined,
    CardPart.note => Icons.sticky_note_2_outlined,
    CardPart.sticker => Icons.image_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: selected
            ? t.primary.withValues(alpha: 0.14)
            : t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Row(
              children: <Widget>[
                Icon(
                  _iconForPart(),
                  size: 16,
                  color: visible ? t.primary : t.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    part.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: visible ? t.onSurface : t.onSurfaceVariant,
                    ),
                  ),
                ),
                InkWell(
                  onTap: onToggleVisible,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: visible
                          ? t.primary.withValues(alpha: 0.13)
                          : t.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      visible ? '已显示' : '+ 添加',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: visible ? t.primary : t.onSurfaceVariant,
                      ),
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
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    color: ZuoyetieTokens.of(context).surfaceContainerLow,
                  ),
                  child: b.sticker(),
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
