import 'dart:math' as math;

import '../../../domain/entities/card_style.dart';
import 'designed_card.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';

/// Isolated `RepaintBoundary` subject card aligned with original yitie `.card--bubble`:
/// - Unified speech-bubble silhouette (`24 / 24 / 24 / 8` bottom-left tail) for both
///   default water-bubble cards (with top-left radial gloss sheen) and 20 WebP bubble themes
/// - Dark mode uses crisp white subject icons; Light mode uses subject accent icons
/// - Due-urgency 3px left bar + wash gradient + pill tag
/// - AI-Lab preview badge & hot-flash highlight
class SubjectCard extends StatelessWidget {
  const SubjectCard({
    super.key,
    required this.subject,
    required this.items,
    required this.fontPx,
    required this.onTap,
    this.bgConfig,
    this.style,
    this.isHot = false,
  });

  final SubjectConfig subject;
  final List<HomeworkItem> items;
  final double fontPx;
  final VoidCallback onTap;
  final CardBgConfig? bgConfig;
  final CardStyle? style;
  final bool isHot;

  static const BorderRadius _bubbleRadius = BorderRadius.only(
    topLeft: Radius.circular(24),
    topRight: Radius.circular(24),
    bottomRight: Radius.circular(24),
    bottomLeft: Radius.circular(8),
  );

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final accent = subject.accentForTheme(t.themeId);
    final bubbleTheme = (bgConfig?.enabled ?? false)
        ? kBubbleThemeMap[bgConfig!.theme]
        : null;

    if (style != null) {
      return DesignedCard(
        style: style!,
        subject: subject,
        items: items,
        font: fontPx,
        theme: bubbleTheme,
        onTap: onTap,
        hot: isHot,
      );
    }
    final cardBg = bubbleTheme != null
        ? bubbleTheme.bgForTheme(t.themeId)
        : t.surfaceContainerLow;

    return RepaintBoundary(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: ZuoyetieTokens.emphasizedCurve,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: _bubbleRadius,
          gradient: bubbleTheme == null
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color.alphaBlend(
                      accent.withValues(alpha: t.isDark ? 0.11 : 0.065),
                      cardBg,
                    ),
                    Color.alphaBlend(
                      accent.withValues(alpha: t.isDark ? 0.045 : 0.025),
                      cardBg,
                    ),
                    Color.alphaBlend(
                      accent.withValues(alpha: t.isDark ? 0.13 : 0.095),
                      cardBg,
                    ),
                  ],
                  stops: const <double>[0.0, 0.52, 1.0],
                )
              : null,
          border: Border.all(
            color: isHot
                ? accent
                : accent.withValues(alpha: t.isDark ? 0.36 : 0.26),
            width: isHot ? 2.4 : 1.5,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: (isHot ? accent : Colors.black).withValues(
                alpha: isHot ? 0.24 : (t.isDark ? 0.34 : 0.07),
              ),
              blurRadius: isHot ? 18 : 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: _bubbleRadius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              splashColor: accent.withValues(alpha: 0.12),
              highlightColor: accent.withValues(alpha: 0.06),
              child: Stack(
                children: <Widget>[
                  // Default water-bubble top-left soft gloss sheen (original .card--bubble)
                  if (bubbleTheme == null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(-0.68, -1.12),
                              radius: 1.25,
                              colors: <Color>[
                                Colors.white.withValues(
                                  alpha: t.isDark ? 0.12 : 0.82,
                                ),
                                Colors.white.withValues(
                                  alpha: t.isDark ? 0.03 : 0.18,
                                ),
                                Colors.transparent,
                              ],
                              stops: const <double>[0.0, 0.38, 0.65],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Accent top edge highlight bar (original .card--bubble border-top)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: t.isDark ? 0.72 : 0.56),
                      ),
                    ),
                  ),

                  // Optional external WebP bubble texture (loaded on demand)
                  if (bubbleTheme != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: t.isDark ? 0.16 : 0.34,
                          child: Image.asset(
                            bubbleTheme.textureAsset,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.low,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),

                  // Optional bottom-right tilted mascot sticker
                  if (bubbleTheme != null)
                    Positioned(
                      right: 10,
                      bottom: 6,
                      child: IgnorePointer(
                        child: Transform.rotate(
                          angle: -5 * math.pi / 180,
                          child: Opacity(
                            opacity: t.isDark ? 0.74 : 0.90,
                            child: Image.asset(
                              bubbleTheme.stickerAsset,
                              width: fontPx * 4.4,
                              height: fontPx * 4.4,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ),

                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      fontPx * 0.95,
                      fontPx * 0.82,
                      fontPx * 0.9,
                      fontPx * 0.78,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _buildHeader(t, accent),
                        SizedBox(height: fontPx * 0.48),
                        for (var i = 0; i < items.length; i++) ...<Widget>[
                          _HomeworkItemRow(
                            item: items[i],
                            index: i + 1,
                            fontPx: fontPx,
                            accent: accent,
                          ),
                          if (i < items.length - 1)
                            Divider(
                              height: fontPx * 0.56,
                              thickness: 0.8,
                              color: t.outlineVariant.withValues(alpha: 0.42),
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
      ),
    );
  }

  Widget _buildHeader(ZuoyetieTokens t, Color accent) {
    return Row(
      children: <Widget>[
        Container(
          width: fontPx * 1.95,
          height: fontPx * 1.95,
          decoration: BoxDecoration(
            color: t.subjectIconBackground(accent),
            borderRadius: BorderRadius.circular(fontPx * 0.55),
          ),
          child: Icon(
            subject.icon,
            color: t.subjectIconForeground(accent),
            size: fontPx * 1.2,
          ),
        ),
        SizedBox(width: fontPx * 0.55),
        Expanded(
          child: Text(
            subject.name,
            strutStyle: ZuoyetieTokens.cjkStrut,
            style: TextStyle(
              fontSize: fontPx * 1.24,
              fontWeight: FontWeight.w700,
              color: accent,
              letterSpacing: 0.4,
            ),
          ),
        ),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: fontPx * 0.52,
            vertical: fontPx * 0.16,
          ),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: t.isDark ? 0.18 : 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '${items.length} 项',
            style: TextStyle(
              fontSize: fontPx * 0.76,
              fontWeight: FontWeight.w600,
              color: accent,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeworkItemRow extends StatelessWidget {
  const _HomeworkItemRow({
    required this.item,
    required this.index,
    required this.fontPx,
    required this.accent,
  });

  final HomeworkItem item;
  final int index;
  final double fontPx;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final urgency = DetailParser.classifyDue(item.due);
    final dueColor = t.dueColor(urgency);
    final hasUrgency = urgency != DueUrgency.none;

    final detailCombined = <String>[
      if (item.detail.isNotEmpty) item.detail,
      if (item.lessonTitle.isNotEmpty &&
          !item.detail.contains(item.lessonTitle))
        item.lessonTitle,
    ].join(' ');

    return Container(
      decoration: hasUrgency
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border(left: BorderSide(color: dueColor, width: 3.2)),
              gradient: LinearGradient(
                colors: <Color>[
                  dueColor.withValues(alpha: t.isDark ? 0.14 : 0.10),
                  dueColor.withValues(alpha: t.isDark ? 0.06 : 0.04),
                  Colors.transparent,
                ],
                stops: const <double>[0.0, 0.55, 1.0],
              ),
            )
          : null,
      padding: EdgeInsets.symmetric(
        horizontal: hasUrgency ? fontPx * 0.45 : fontPx * 0.12,
        vertical: fontPx * 0.24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Text(
                '$index.',
                style: TextStyle(
                  fontSize: fontPx * 0.88,
                  fontWeight: FontWeight.w600,
                  color: accent.withValues(alpha: 0.78),
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              SizedBox(width: fontPx * 0.32),
              Expanded(
                child: Wrap(
                  spacing: fontPx * 0.42,
                  runSpacing: fontPx * 0.2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      item.book,
                      strutStyle: ZuoyetieTokens.cjkStrut,
                      style: TextStyle(
                        fontSize: fontPx * 1.06,
                        fontWeight: FontWeight.w600,
                        color: t.onSurface,
                      ),
                    ),
                    if (detailCombined.isNotEmpty)
                      Text(
                        detailCombined,
                        strutStyle: ZuoyetieTokens.cjkStrut,
                        style: TextStyle(
                          fontSize: fontPx * 1.0,
                          fontWeight: FontWeight.w500,
                          color: t.onSurface.withValues(alpha: 0.92),
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    if (item.due.isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: fontPx * 0.42,
                          vertical: fontPx * 0.08,
                        ),
                        decoration: BoxDecoration(
                          color: dueColor.withValues(
                            alpha: t.isDark ? 0.22 : 0.14,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: dueColor.withValues(alpha: 0.42),
                          ),
                        ),
                        child: Text(
                          item.due,
                          style: TextStyle(
                            fontSize: fontPx * 0.76,
                            fontWeight: FontWeight.w600,
                            color: dueColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (item.note.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(left: fontPx * 1.12, top: fontPx * 0.18),
              child: Text(
                item.note,
                strutStyle: ZuoyetieTokens.cjkStrut,
                style: TextStyle(
                  fontSize: fontPx * 0.86,
                  color: t.onSurfaceVariant,
                ),
              ),
            ),
          if (item.isFromAiLab)
            Padding(
              padding: EdgeInsets.only(left: fontPx * 1.12, top: fontPx * 0.2),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: fontPx * 0.42,
                  vertical: fontPx * 0.08,
                ),
                decoration: BoxDecoration(
                  color: t.tertiaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '来自 AI 自动识别早期预览版',
                  style: TextStyle(
                    fontSize: fontPx * 0.68,
                    fontWeight: FontWeight.w500,
                    color: t.onTertiaryContainer,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
