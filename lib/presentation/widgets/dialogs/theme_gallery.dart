import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/theme_pack.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import '../../common/zuoyetie_snackbar.dart';
import '../board/homework_board.dart';

class ThemeGallery extends ConsumerStatefulWidget {
  const ThemeGallery({super.key, required this.locked, required this.active});
  final bool locked;
  final String active;
  @override
  ConsumerState<ThemeGallery> createState() => _ThemeGalleryState();
}

class _ThemeGalleryState extends ConsumerState<ThemeGallery> {
  bool busy = false;
  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(
          context,
          e is FormatException ? e.message : '主题包操作失败，请检查文件及读写权限',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _import() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '作业帖主题包', extensions: ['zytheme', 'json']),
      ],
    );
    if (file == null || !mounted) return;
    if (await file.length() > ThemePack.maxBytes) {
      throw const FormatException('主题包不能超过 2 MiB');
    }
    final pack = await ThemePack.decode(await file.readAsBytes());
    if (!mounted) return;
    final existing = ref
        .read(themeLibraryProvider)
        .where((p) => p.id == pack.id)
        .firstOrNull;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? '预览主题包' : '更新已有主题包'),
        scrollable: true,
        content: SizedBox(
          width: 530,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(pack.name, style: Theme.of(context).textTheme.titleLarge),
              Text(
                [
                  pack.author,
                  pack.id,
                  'v${pack.version}',
                ].where((s) => s.isNotEmpty).join('  ·  '),
              ),
              if (pack.description.isNotEmpty) Text(pack.description),
              const SizedBox(height: 14),
              ThemeBoardPreview(pack: pack),
              if (existing != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    '将替换本机的「${existing.name}」v${existing.version}，原主题包会被覆盖。',
                  ),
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
            onPressed: () => Navigator.pop(context, true),
            child: Text(existing == null ? '安装并应用' : '替换并应用'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(homeworkControllerProvider.notifier).manageTheme(pack);
    }
  }

  Future<void> _export(ThemePack pack) async {
    final location = await getSaveLocation(
      suggestedName: '${pack.builtIn ? "my-" : ""}${pack.id}.zytheme',
      acceptedTypeGroups: const [
        XTypeGroup(label: '作业帖主题包', extensions: ['zytheme']),
      ],
    );
    if (location == null) return;
    await XFile.fromData(
      pack.encode(editableCopy: true),
      mimeType: 'application/json',
    ).saveTo(location.path);
    if (mounted) showZuoyetieSnackBar(context, '主题包已导出');
  }

  Future<void> _remove(ThemePack pack) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除主题包？'),
        content: Text('将从本机移除「${pack.name}」并切换至白板。导入时选择的原文件会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref
          .read(homeworkControllerProvider.notifier)
          .manageTheme(pack, remove: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final packs = ref.watch(themeLibraryProvider);
    final active = packs.firstWhere(
      (p) => p.id == widget.active,
      orElse: () => packs.first,
    );
    final disabled = busy || widget.locked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              widget.locked ? '界面主题（已由集控锁定）' : '界面主题',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (!kIsWeb)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!active.builtIn)
                    IconButton(
                      tooltip: '移除当前主题包',
                      onPressed: disabled
                          ? null
                          : () => _run(() => _remove(active)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  TextButton.icon(
                    onPressed: busy ? null : () => _run(() => _export(active)),
                    icon: const Icon(Icons.file_upload_outlined, size: 18),
                    label: Text(active.builtIn ? '导出模板' : '导出当前主题'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: disabled ? null : () => _run(_import),
                    icon: const Icon(Icons.file_download_outlined, size: 18),
                    label: const Text('导入主题包'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, bounds) {
            final columns = (bounds.maxWidth / 168).floor().clamp(1, 3);
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final pack in packs)
                  SizedBox(
                    width: (bounds.maxWidth - (columns - 1) * 10) / columns,
                    child: _Swatch(
                      pack: pack,
                      selected: active.id == pack.id,
                      onTap: disabled
                          ? null
                          : () => _run(
                              () => ref
                                  .read(homeworkControllerProvider.notifier)
                                  .setTheme(pack.id),
                            ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (!active.builtIn)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              [
                active.author,
                'v${active.version}',
                active.description,
              ].where((s) => s.isNotEmpty).join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.pack,
    required this.selected,
    required this.onTap,
  });
  final ThemePack pack;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final t = AppTheme.forPack(pack).extension<ZuoyetieTokens>()!;
    final app = ZuoyetieTokens.of(context);
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: selected ? app.primary : app.outlineVariant,
        width: selected ? 2 : 1,
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: t.surface,
        shape: border,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      pack.tree
                          ? Icons.park_rounded
                          : t.isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: t.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    for (final color in [
                      t.primary,
                      t.secondaryContainer,
                      t.tertiaryContainer,
                    ])
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(right: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                          border: Border.all(color: t.outlineVariant),
                        ),
                      ),
                    const Spacer(),
                    if (selected)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 19,
                        color: t.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  pack.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${pack.builtIn
                      ? "内置"
                      : pack.author.isEmpty
                      ? "本地"
                      : pack.author} · ${pack.tree ? "圣诞树" : "分栏看板"}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Render the actual board at classroom dimensions, with fictional work.
class ThemeBoardPreview extends StatelessWidget {
  const ThemeBoardPreview({super.key, required this.pack});
  final ThemePack pack;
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
              enabled: false,
              child: Theme(
                data: theme,
                child: Material(
                  color: theme.scaffoldBackgroundColor,
                  child: IgnorePointer(
                    child: HomeworkBoard(
                      db: db,
                      activeDate: date,
                      previewScale: 1.25,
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
