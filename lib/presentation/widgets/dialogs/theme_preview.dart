import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_pack.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import '../board/homework_board.dart';

/// Render the actual board at classroom dimensions, with fictional work.
class ThemeBoardPreview extends StatelessWidget {
  const ThemeBoardPreview({
    super.key,
    required this.pack,
    this.animate = false,
  });
  final ThemePack pack;
  final bool animate;
  static const date = '2026-12-25';
  static const db = HomeworkDb(
    days: {
      date: {
        'chinese': [
          HomeworkItem(
            id: '1',
            book: '语文书',
            detail: '背诵古诗两首',
            due: '明天',
            ts: 1,
          ),
        ],
        'math': [
          HomeworkItem(id: '2', book: '练习册', detail: '第 42 页 1–5 题', ts: 2),
        ],
        'english': [
          HomeworkItem(
            id: '3',
            book: '课本',
            detail: '朗读 Unit 4',
            note: '注意重音',
            ts: 3,
          ),
        ],
      },
    },
  );
  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.forPack(pack);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: FittedBox(
          child: SizedBox(
            width: 1280,
            height: 720,
            child: TickerMode(
              enabled: animate,
              child: Theme(
                data: theme,
                child: Material(
                  color: theme.scaffoldBackgroundColor,
                  child: IgnorePointer(
                    child: HomeworkBoard(
                      db: db,
                      activeDate: date,
                      previewScale: 1.0,
                      onOpenSubject: (_) {},
                      onOpenRingPicker: () {},
                      onCopyYesterday: () {},
                      onOpenOverview: () {},
                      onHideAiOrder: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
