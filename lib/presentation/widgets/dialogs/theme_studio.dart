import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;

import '../../../core/theme/theme_pack.dart';
import '../../common/zuoyetie_snackbar.dart';
import 'theme_preview.dart';

enum _Mode { draw, place, preview }

/// A visual edit is just a manifest edit. A draft must pass the exact same
/// validation as an imported package before it can become the next preview.
class ThemeStudio extends StatefulWidget {
  const ThemeStudio({super.key, required this.draft, this.onExport});
  final Future<void> Function(ThemePack)? onExport;
  final ThemePack draft;
  @override
  State<ThemeStudio> createState() => _ThemeStudioState();
}

class _ThemeStudioState extends State<ThemeStudio> {
  late ThemePack pack = widget.draft;
  final history = <ThemePack>[];
  _Mode mode = _Mode.draw;
  final points = <Offset>[];
  bool busy = false;
  bool front = false;
  double brush = 6;
  static const inks = [
    '#F64758',
    '#FFBC44',
    '#10B794',
    '#5591FB',
    '#9C6AFF',
    '#FFFFFF',
    '#142034',
  ];
  String ink = inks.first;
  List<Rect> get slots => pack.canvas?.slots ?? const [];
  Size get view => pack.canvas?.size ?? const Size(1600, 900);
  Offset? drag;
  int? moving;

  Map<String, dynamic> get manifest =>
      jsonDecode(utf8.decode(pack.encode())) as Map<String, dynamic>;

  void accept(ThemePack next) {
    setState(() {
      history.add(pack);
      if (history.length > 16) history.removeAt(0);
      pack = next;
    });
  }

  Future<void> edit(void Function(Map<String, dynamic>) mutate) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final data = manifest;
      final canvas =
          (data['canvas'] ??= <String, dynamic>{}) as Map<String, dynamic>;
      mutate(canvas);
      final next = await ThemePack.decode(utf8.encode(jsonEncode(data)));
      if (mounted) accept(next);
    } on FormatException catch (e) {
      if (mounted) showZuoyetieSnackBar(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void finishStroke(Size size) {
    if (points.length < 2) {
      setState(points.clear);
      return;
    }
    final d = StringBuffer();
    for (final point in points) {
      d.write(d.isEmpty ? 'M' : 'L');
      d.write(
        '${(point.dx * view.width / size.width).round()} ${(point.dy * view.height / size.height).round()}',
      );
    }
    points.clear();
    edit((canvas) {
      final layers = (canvas[front ? 'front' : 'back'] ??= <dynamic>[]) as List;
      layers.add({
        'type': 'path',
        'd': d.toString(),
        'stroke': ink,
        'strokeWidth': brush,
      });
    });
  }

  void saveSlots(List<Rect> next) {
    edit((canvas) {
      canvas['slots'] = [
        for (final s in next) {'x': s.left, 'y': s.top, 'width': s.width},
      ];
    });
  }

  Future<void> exportDraft() async {
    setState(() => busy = true);
    try {
      await widget.onExport!(pack);
    } catch (_) {
      if (mounted) {
        showZuoyetieSnackBar(context, '导出失败，请检查文件及读写权限', isError: true);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> source() async {
    final next = await showDialog<ThemePack>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SourceEditor(initial: manifest),
    );
    if (mounted && next != null) accept(next);
  }

  Widget surface(Size size) {
    final sx = size.width / view.width, sy = size.height / view.height;
    return Stack(
      fit: StackFit.expand,
      children: [
        ThemeBoardPreview(pack: pack, animate: mode == _Mode.preview),
        if (mode == _Mode.draw)
          GestureDetector(
            key: const ValueKey('theme-brush'),
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: busy
                ? null
                : (e) => setState(
                    () => points
                      ..clear()
                      ..add(e.localPosition),
                  ),
            onPanUpdate: busy
                ? null
                : (e) {
                    if (points.length < 3000 &&
                        (points.isEmpty ||
                            (points.last - e.localPosition).distance > 1.3)) {
                      setState(() => points.add(e.localPosition));
                    }
                  },
            onPanCancel: () => setState(points.clear),
            onPanEnd: busy ? null : (_) => finishStroke(size),
            child: CustomPaint(
              painter: _Stroke(
                List.of(points),
                Color(int.parse(ink.substring(1), radix: 16) | 0xff000000),
                brush * sx,
              ),
            ),
          ),
        if (mode == _Mode.place)
          for (final (i, r) in slots.indexed)
            Positioned(
              left: (i == moving ? drag!.dx : r.left) * sx,
              top: (i == moving ? drag!.dy : r.top) * sy,
              width: math.max(28, r.width * sx),
              height: 32,
              child: GestureDetector(
                key: ValueKey('slot-$i'),
                behavior: HitTestBehavior.opaque,
                onPanStart: busy
                    ? null
                    : (_) => setState(() {
                        moving = i;
                        drag = r.topLeft;
                      }),
                onPanUpdate: busy
                    ? null
                    : (e) {
                        if (drag == null) return;
                        setState(
                          () => drag = Offset(
                            (drag!.dx + e.delta.dx / sx)
                                .clamp(0, math.max(0, view.width - r.width))
                                .toDouble(),
                            (drag!.dy + e.delta.dy / sy)
                                .clamp(0, view.height * .92)
                                .toDouble(),
                          ),
                        );
                      },
                onPanEnd: busy
                    ? null
                    : (_) {
                        if (drag == null) return;
                        final updated = List<Rect>.of(slots);
                        updated[i] = drag! & r.size;
                        moving = null;
                        drag = null;
                        saveSlots(updated);
                      },
                onPanCancel: () => setState(() {
                  moving = null;
                  drag = null;
                }),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xDA145CCA),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.drag_indicator,
                            size: 16,
                            color: Colors.white,
                          ),
                          Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1150, maxHeight: 830),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '主题设计器 · ${pack.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '撤销',
                    onPressed: history.isEmpty || busy
                        ? null
                        : () => setState(() => pack = history.removeLast()),
                    icon: const Icon(Icons.undo),
                  ),
                  if (widget.onExport != null)
                    IconButton(
                      tooltip: '导出草稿',
                      onPressed: busy ? null : exportDraft,
                      icon: const Icon(Icons.file_upload_outlined),
                    ),
                  TextButton.icon(
                    onPressed: busy ? null : source,
                    icon: const Icon(Icons.code),
                    label: const Text('编辑源码'),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<_Mode>(
                    segments: const [
                      ButtonSegment(value: _Mode.draw, label: Text('画笔')),
                      ButtonSegment(value: _Mode.place, label: Text('卡位')),
                      ButtonSegment(value: _Mode.preview, label: Text('播放')),
                    ],
                    selected: {mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => setState(() => mode = v.first),
                  ),
                  if (mode == _Mode.draw) ...[
                    Wrap(
                      spacing: 3,
                      children: [
                        for (final hex in inks)
                          Tooltip(
                            message: hex,
                            child: InkWell(
                              onTap: () => setState(() => ink = hex),
                              child: Container(
                                width: 27,
                                height: 27,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(
                                    int.parse(hex.substring(1), radix: 16) |
                                        0xff000000,
                                  ),
                                  border: Border.all(
                                    color: hex == ink
                                        ? theme.colorScheme.onSurface
                                        : theme.colorScheme.outlineVariant,
                                    width: hex == ink ? 3 : 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(
                      width: 116,
                      child: Slider(
                        value: brush,
                        min: 1,
                        max: 32,
                        label: brush.round().toString(),
                        divisions: 31,
                        onChanged: (v) => setState(() => brush = v),
                      ),
                    ),
                    FilterChip(
                      label: const Text('画在卡片前'),
                      selected: front,
                      onSelected: (v) => setState(() => front = v),
                    ),
                  ],
                  if (mode == _Mode.place) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('添加卡位'),
                      onPressed: busy || slots.length >= 64
                          ? null
                          : () => saveSlots([
                              ...slots,
                              Rect.fromLTWH(
                                view.width * (.035 + .325 * (slots.length % 3)),
                                view.height *
                                    (.12 + .22 * ((slots.length ~/ 3) % 4)),
                                view.width * .28,
                                0,
                              ),
                            ]),
                    ),
                    TextButton(
                      onPressed: busy || slots.isEmpty
                          ? null
                          : () => saveSlots(slots.sublist(0, slots.length - 1)),
                      child: const Text('移除末位'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: LayoutBuilder(
                        builder: (_, box) => surface(box.biggest),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(switch (mode) {
                      _Mode.draw => '拖动画线。用「编辑源码」修改名称、ID、路径和动画。',
                      _Mode.place => '拖动蓝色标记调整卡位。无卡位时使用自动分栏。',
                      _Mode.preview => '使用示例作业预览，确认应用后可导出主题包。',
                    }, style: theme.textTheme.bodySmall),
                  ),
                  FilledButton(
                    onPressed: busy ? null : () => Navigator.pop(context, pack),
                    child: const Text('预览并应用'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stroke extends CustomPainter {
  _Stroke(this.points, this.ink, this.width);
  final List<Offset> points;
  final Color ink;
  final double width;
  @override
  void paint(Canvas c, Size size) {
    if (points.length < 2) return;
    c.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = ink,
    );
  }

  @override
  bool shouldRepaint(_Stroke old) => true;
}

class _SourceEditor extends StatefulWidget {
  const _SourceEditor({required this.initial});
  final Map<String, dynamic> initial;
  @override
  State<_SourceEditor> createState() => _SourceEditorState();
}

class _SourceEditorState extends State<_SourceEditor> {
  late final editor = TextEditingController(
    text: const JsonEncoder.withIndent('  ').convert(widget.initial),
  );
  String? error;
  bool validating = false;
  @override
  void dispose() {
    editor.dispose();
    super.dispose();
  }

  Future<void> validate() async {
    setState(() => validating = true);
    try {
      final next = await ThemePack.decode(utf8.encode(editor.text));
      if (mounted) Navigator.pop(context, next);
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          error = e.message;
          validating = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('编辑主题源码'),
    content: SizedBox(
      width: 780,
      height: 520,
      child: Column(
        children: [
          Expanded(
            child: TextField(
              controller: editor,
              expands: true,
              minLines: null,
              maxLines: null,
              autocorrect: false,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
              textAlignVertical: TextAlignVertical.top,
            ),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: validating ? null : validate,
        child: const Text('校验并预览'),
      ),
    ],
  );
}
