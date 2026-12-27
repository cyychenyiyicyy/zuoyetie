import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/theme_canvas.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../domain/entities/card_style.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import 'theme_backdrop.dart';

/// Slot positions are author-defined. Live homework remains real, interactive
/// Flutter text: never draw an assignment into the decorative picture.
class CanvasBoard extends StatelessWidget {
  const CanvasBoard({
    super.key,
    required this.db,
    required this.date,
    required this.scale,
    required this.open,
    required this.hot,
    required this.empty,
    this.suggestion,
    this.extraCards = const <Widget>[],
  });
  final HomeworkDb db;
  final String date;
  final double scale;
  final ValueChanged<String> open;
  final String? hot;
  final Widget empty;
  final Widget? suggestion;
  final List<Widget> extraCards;

  @override
  Widget build(BuildContext context) {
    final scene = ZuoyetieTokens.of(context).pack.canvas!;
    final day = db.dayMap(date);
    final subjects = db.allSubjects
        .where((s) => day[s.id]?.isNotEmpty ?? false)
        .toList();
    return LayoutBuilder(
      builder: (context, box) {
        final font = (box.maxWidth / 77).clamp(17.0, 28.0) * scale;
        return Stack(
          key: const ValueKey('canvas-board'),
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                bottom: AppConstants.dockHeight + 26,
              ),
              child: SingleChildScrollView(
                key: ValueKey('canvas-$date'),
                child: subjects.isEmpty
                    ? Padding(
                        padding: EdgeInsets.only(top: box.maxHeight * .15),
                        child: Center(child: empty),
                      )
                    : _Slots(
                        key: const ValueKey('board-content-frame'),
                        scene: scene,
                        viewport: box.biggest,
                        font: font,
                        children: [
                          for (final (i, s) in subjects.indexed)
                            _BoundCard(
                              key: ValueKey(s.id),
                              subject: s,
                              items: day[s.id]!,
                              index: i,
                              font: font,
                              hot: hot == s.id,
                              highlightUrgentDue: db.prefs.highlightUrgentDue,
                              onTap: () => open(s.id),
                            ),
                          ...extraCards,
                        ],
                      ),
              ),
            ),
            if (suggestion != null && box.maxWidth >= 790)
              Positioned(
                right: 16,
                top: 12,
                child: ActionChip(
                  avatar: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('建议顺序'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(
                      child: SizedBox(
                        width: 380,
                        height: 350,
                        child: suggestion,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Slots extends MultiChildRenderObjectWidget {
  const _Slots({
    super.key,
    required this.scene,
    required this.viewport,
    required this.font,
    required super.children,
  });
  final ThemeCanvas scene;
  final Size viewport;
  final double font;
  @override
  _SlotLayout createRenderObject(BuildContext context) =>
      _SlotLayout(scene, viewport, font);
  @override
  void updateRenderObject(BuildContext context, _SlotLayout renderObject) {
    renderObject.update(scene, viewport, font);
  }
}

class _SlotData extends ContainerBoxParentData<RenderBox> {}

class _SlotLayout extends RenderBox
    with
        ContainerRenderObjectMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        >,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          ContainerBoxParentData<RenderBox>
        > {
  _SlotLayout(this.scene, this.viewport, this.font);
  ThemeCanvas scene;
  Size viewport;
  double font;
  void update(ThemeCanvas next, Size size, double nextFont) {
    if (scene == next && viewport == size && font == nextFont) return;
    scene = next;
    viewport = size;
    font = nextFont;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! ContainerBoxParentData<RenderBox>) {
      child.parentData = _SlotData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final sx = width / scene.size.width,
        sy = viewport.height / scene.size.height;
    final gap = scene.gap;
    final margin = math.min(12.0, width * .03);
    final maxWidth = width - 2 * margin;
    final placed = <Rect>[];
    var bottom = 0.0;
    var index = 0;
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as ContainerBoxParentData<RenderBox>;
      final anchor = scene.slots[index % scene.slots.length];
      final w = math.min(maxWidth, math.max(anchor.width * sx, font * 13));
      child.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
      final x = (anchor.center.dx * sx - w / 2)
          .clamp(margin, math.max(margin, width - margin - w))
          .toDouble();
      var y = anchor.top * sy;
      // Only push down horizontally overlapping cards. Extra subjects
      // reuse the anchors, so no assignment can disappear at capacity.
      for (final previous in placed) {
        if (x < previous.right + gap &&
            x + w + gap > previous.left &&
            y < previous.bottom + gap &&
            y + child.size.height + gap > previous.top) {
          y = previous.bottom + gap;
        }
      }
      final rect = Rect.fromLTWH(x, y, w, child.size.height);
      data.offset = rect.topLeft;
      placed.add(rect);
      placed.sort((a, b) => a.top.compareTo(b.top));
      bottom = math.max(bottom, rect.bottom);
      child = data.nextSibling;
      index++;
    }
    size = constraints.constrain(Size(width, bottom + 16));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _BoundCard extends StatelessWidget {
  const _BoundCard({
    super.key,
    required this.subject,
    required this.items,
    required this.index,
    required this.font,
    required this.hot,
    required this.onTap,
    this.highlightUrgentDue = true,
  });
  final SubjectConfig subject;
  final List<HomeworkItem> items;
  final int index;
  final double font;
  final bool hot;
  final VoidCallback onTap;
  final bool highlightUrgentDue;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final pack = t.pack, scene = pack.canvas!;
    final style = pack.styleFor(subject.id, CardStyle.defaultStyle);
    final accent = t.accent(subject);
    final fill = pack.subjectColor(subject.id, 'fill') ?? t.surfaceContainerLow;
    final ink = pack.subjectColor(subject.id, 'ink') ?? t.onSurface;
    final bindings = {
      'subject': subject.name,
      'count': '${items.length}',
      'index': '${index + 1}',
    };
    final radius = BorderRadius.circular(style.radius);
    TextStyle typography(CardPart part, Color color) {
      final spec = style.elements[part]!;
      return TextStyle(
        fontSize: font * spec.size,
        fontWeight: spec.bold ? FontWeight.w800 : FontWeight.w500,
        color: spec.color == null ? color : Color(spec.color!),
        height: 1.28,
      );
    }

    Widget art(List<ArtLayer> layers) => Positioned.fill(
      child: ArtSurface(
        layers: layers,
        view: ThemeCanvas.cardSize,
        bindings: bindings,
      ),
    );
    return RepaintBoundary(
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(top: scene.inset),
            child: Material(
              color: fill,
              clipBehavior: Clip.antiAlias,
              elevation: style.shadow * .4,
              shadowColor: Colors.black54,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: hot || style.border > 0
                    ? BorderSide(
                        color: hot ? t.primary : accent.withValues(alpha: .52),
                        width: hot ? 3 : style.border,
                      )
                    : BorderSide.none,
              ),
              child: InkWell(
                onTap: onTap,
                child: Stack(
                  children: [
                    if (scene.paper.isNotEmpty) art(scene.paper),
                    if (style.stripe)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 3,
                        child: ColoredBox(color: accent),
                      ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: font * style.padding,
                        vertical: font * style.padding * .7,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                subject.icon,
                                size: font * 1.25,
                                color: accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  subject.name,
                                  style: typography(CardPart.title, accent),
                                ),
                              ),
                            ],
                          ),
                          for (final (i, item) in items.indexed) ...[
                            if (i > 0 && style.divider)
                              Divider(
                                height: font * style.gap,
                                color: accent.withValues(alpha: .28),
                              )
                            else
                              SizedBox(
                                height: i == 0 ? font * .24 : font * style.gap,
                              ),
                            Text.rich(
                              TextSpan(
                                children: [
                                  if (item.isFromAiLab)
                                    TextSpan(
                                      text: 'AI  ',
                                      style: typography(
                                        CardPart.source,
                                        accent,
                                      ),
                                    ),
                                  TextSpan(
                                    text: item.book,
                                    style: typography(CardPart.book, ink),
                                  ),
                                  if (item.detail.isNotEmpty)
                                    TextSpan(
                                      text: '  ${item.detail}',
                                      style: typography(CardPart.detail, ink),
                                    ),
                                  if (item.lessonTitle.isNotEmpty)
                                    TextSpan(
                                      text: '  ${item.lessonTitle}',
                                      style: typography(CardPart.lesson, ink),
                                    ),
                                  if (item.due.isNotEmpty)
                                    TextSpan(
                                      text: '  ${item.due}',
                                      style: typography(
                                        CardPart.due,
                                        highlightUrgentDue
                                            ? t.dueColor(
                                                DetailParser.classifyDue(
                                                  item.due,
                                                ),
                                              )
                                            : ink.withValues(alpha: .74),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (item.note.isNotEmpty)
                              Text(
                                item.note,
                                style: typography(
                                  CardPart.note,
                                  ink.withValues(alpha: .8),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (scene.overlay.isNotEmpty) art(scene.overlay),
        ],
      ),
    );
  }
}
