import 'package:material_ui/material_ui.dart';
// ignore: deprecated_member_use
import 'package:window_manager/legacy.dart' show DragToResizeArea;

import '../../core/constants/app_constants.dart';
import '../../core/constants/subjects.dart';
import '../../core/theme/zuoyetie_tokens.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/detail_parser.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
import '../widgets/plugins/plugin_extension_host.dart';

class _FlatMiniRow {
  const _FlatMiniRow({required this.subject, required this.item});

  final SubjectConfig subject;
  final HomeworkItem item;
}

/// Compact always-on-top Mini Window mode (single-window seamless morph).
///
/// Faithfully preserves yitie's `mini.html`/`mini.js`:
/// - Dark high-contrast classroom overlay (`#0F1210`)
/// - Frameless drag header with Date, Count, Pin toggle, Restore Full Board, Minimize
/// - Binary-searches font size in `[9px, 18px]` to fit all items with zero scrollbar,
///   applying a bottom fade mask if still overflowing at `9px`.
class MiniWindowView extends StatelessWidget {
  const MiniWindowView({
    super.key,
    required this.db,
    required this.activeDate,
    required this.isPinned,
    required this.onTogglePin,
    required this.onRestoreFull,
    required this.onMinimize,
    required this.onStartDrag,
  });

  final HomeworkDb db;
  final String activeDate;
  final bool isPinned;
  final VoidCallback onTogglePin;
  final VoidCallback onRestoreFull;
  final VoidCallback onMinimize;
  final VoidCallback onStartDrag;

  @override
  Widget build(BuildContext context) {
    final rows = <_FlatMiniRow>[];
    final dayMap = db.dayMap(activeDate);
    for (final s in db.allSubjects) {
      final list = dayMap[s.id];
      if (list == null) continue;
      for (final item in list) {
        rows.add(_FlatMiniRow(subject: s, item: item));
      }
    }

    return DragToResizeArea(
      resizeEdgeSize: 9,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F1210),
        body: SafeArea(
          child: PluginOverrideHost(
            target: 'miniWindow',
            fallback: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const PluginSlotHost(
                  slot: 'miniWindow.top',
                  padding: EdgeInsets.fromLTRB(8, 4, 8, 0),
                ),
              // Frameless drag title bar
              GestureDetector(
                onPanStart: (_) => onStartDrag(),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: const BoxDecoration(
                    color: Color(0xFF171D19),
                    border: Border(
                      bottom: BorderSide(color: Color(0xFF28312B)),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Image.asset(
                        'assets/icons/icon64.png',
                        width: 21,
                        height: 21,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            ZuoyetieDateUtils.formatDisplay(activeDate),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFE0E4DE),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00522E),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${rows.length} 项',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF9CF8C8),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isPinned ? '取消置顶' : '置顶窗口',
                        visualDensity: VisualDensity.compact,
                        onPressed: onTogglePin,
                        icon: Icon(
                          isPinned
                              ? Icons.push_pin_rounded
                              : Icons.push_pin_outlined,
                          size: 18,
                          color: isPinned
                              ? const Color(0xFF7EDBAE)
                              : const Color(0xFF89938A),
                        ),
                      ),
                      IconButton(
                        tooltip: '最小化',
                        visualDensity: VisualDensity.compact,
                        onPressed: onMinimize,
                        icon: const Icon(
                          Icons.remove_rounded,
                          size: 18,
                          color: Color(0xFFBFC9BF),
                        ),
                      ),
                      IconButton(
                        tooltip: '还原大屏看板',
                        visualDensity: VisualDensity.compact,
                        onPressed: onRestoreFull,
                        icon: const Icon(
                          Icons.open_in_full_rounded,
                          size: 18,
                          color: Color(0xFF7EDBAE),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Auto-fit binary-search body (9px..18px, zero scrollbar)
              Expanded(
                child: rows.isEmpty
                    ? const Center(
                        child: Text(
                          '今日暂无作业',
                          style: TextStyle(
                            color: Color(0xFF89938A),
                            fontSize: 14,
                          ),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final fitted = _solveMiniFontSize(
                            rows: rows,
                            maxWidth: constraints.maxWidth - 20,
                            maxHeight: constraints.maxHeight - 16,
                          );
                          final content = Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                for (final r in rows)
                                  _buildMiniRow(r, fitted.fontSize),
                              ],
                            ),
                          );

                          if (!fitted.overflows) {
                            return ClipRect(child: content);
                          }
                          // Bottom fade mask if still overflowing at 9px
                          return ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Colors.white,
                                Colors.white,
                                Colors.transparent,
                              ],
                              stops: <double>[0.0, 0.88, 1.0],
                            ).createShader(bounds),
                            blendMode: BlendMode.dstIn,
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              child: content,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildMiniRow(_FlatMiniRow row, double fontSize) {
    final accent = row.subject.darkAccent;
    final urgency = DetailParser.classifyDue(row.item.due);
    final dueColor = ZuoyetieTokens.dark.dueColor(urgency);

    return Padding(
      padding: EdgeInsets.only(bottom: fontSize * 0.42),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: fontSize * 1.55,
            height: fontSize * 1.55,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: accent.withValues(alpha: 0.5)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                row.subject.shortName,
                style: TextStyle(
                  fontSize: fontSize * 0.84,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.35,
                  color: const Color(0xFFE0E4DE),
                ),
                children: <InlineSpan>[
                  TextSpan(
                    text: row.item.book,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (row.item.detail.isNotEmpty)
                    TextSpan(text: ' ${row.item.detail}'),
                  if (row.item.lessonTitle.isNotEmpty &&
                      !row.item.detail.contains(row.item.lessonTitle))
                    TextSpan(text: ' ${row.item.lessonTitle}'),
                  if (row.item.due.isNotEmpty)
                    TextSpan(
                      text: ' [${row.item.due}]',
                      style: TextStyle(
                        color: dueColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (row.item.note.isNotEmpty)
                    TextSpan(
                      text: ' (${row.item.note})',
                      style: const TextStyle(color: Color(0xFFA7B3A8)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Binary search in `[9.0, 18.0]` (matching yitie `mini.js` auto-fit logic).
  static ({double fontSize, bool overflows}) _solveMiniFontSize({
    required List<_FlatMiniRow> rows,
    required double maxWidth,
    required double maxHeight,
  }) {
    if (maxHeight <= 40 || maxWidth <= 80) {
      return (fontSize: AppConstants.miniFontMin, overflows: true);
    }

    double estimateTotalHeight(double fs) {
      final charsPerLine = ((maxWidth - fs * 2.2) / (fs * 0.92)).clamp(
        8.0,
        80.0,
      );
      var h = 0.0;
      for (final r in rows) {
        final len =
            r.item.book.length +
            r.item.detail.length +
            r.item.due.length +
            r.item.note.length +
            3;
        final lines = (len / charsPerLine).ceil().clamp(1, 5);
        h += lines * fs * 1.42 + fs * 0.45;
      }
      return h;
    }

    var lo = AppConstants.miniFontMin;
    var hi = AppConstants.miniFontMax;
    for (var iter = 0; iter < 8; iter++) {
      final mid = (lo + hi) / 2.0;
      if (estimateTotalHeight(mid) <= maxHeight) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final overflows = estimateTotalHeight(lo) > maxHeight;
    return (fontSize: lo, overflows: overflows);
  }
}
