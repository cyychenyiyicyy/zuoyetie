import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';

/// Background Market dialog: left series rail + right gallery of 20 WebP bubble themes.
class BackgroundMarketDialog extends StatefulWidget {
  const BackgroundMarketDialog({
    super.key,
    required this.subject,
    required this.currentThemeId,
    required this.onSelectTheme,
  });

  final SubjectConfig subject;
  final String? currentThemeId;
  final ValueChanged<String?> onSelectTheme;

  @override
  State<BackgroundMarketDialog> createState() => _BackgroundMarketDialogState();
}

class _BackgroundMarketDialogState extends State<BackgroundMarketDialog> {
  BubbleSeries _series = BubbleSeries.all;
  String? _picked;

  @override
  void initState() {
    super.initState();
    _picked = widget.currentThemeId;
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final items = _series == BubbleSeries.all
        ? kBubbleThemes
        : kBubbleThemes.where((e) => e.series == _series).toList();

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(widget.subject.icon,
                      color: widget.subject.accentForTheme(t.themeId)),
                  const SizedBox(width: 8),
                  Text(
                    '${widget.subject.name} · 卡片气泡背景市场',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: t.onSurface,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: Row(
                  children: <Widget>[
                    // Left series rail
                    SizedBox(
                      width: 132,
                      child: ListView(
                        children: <Widget>[
                          for (final s in BubbleSeries.values)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: ListTile(
                                dense: true,
                                selected: _series == s,
                                selectedTileColor: t.primaryContainer,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                title: Text(
                                  '${s.label} (${s == BubbleSeries.all ? kBubbleThemes.length : kBubbleThemes.where((e) => e.series == s).length})',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onTap: () => setState(() => _series = s),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 24),
                    // Right gallery
                    Expanded(
                      child: GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.38,
                        ),
                        itemCount: items.length + 1,
                        itemBuilder: (context, idx) {
                          if (idx == 0) {
                            final selected = _picked == null;
                            return _buildPlainCard(t, selected);
                          }
                          final spec = items[idx - 1];
                          final selected = _picked == spec.id;
                          return _buildThemeCard(t, spec, selected);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  OutlinedButton(
                    onPressed: () {
                      setState(() => _picked = null);
                      widget.onSelectTheme(null);
                      Navigator.of(context).pop();
                    },
                    child: const Text('不用气泡'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      widget.onSelectTheme(_picked);
                      Navigator.of(context).pop();
                    },
                    child: const Text('完成'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlainCard(ZuoyetieTokens t, bool selected) {
    return InkWell(
      onTap: () => setState(() => _picked = null),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? t.primary : t.outlineVariant,
            width: selected ? 2.2 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.crop_square_rounded, color: t.onSurfaceVariant),
            const SizedBox(height: 6),
            Text(
              '素卡（默认）',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: t.onSurface,
              ),
            ),
            if (selected)
              Text(
                '使用中',
                style: TextStyle(fontSize: 11, color: t.primary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeCard(
    ZuoyetieTokens t,
    BubbleThemeSpec spec,
    bool selected,
  ) {
    return RepaintBoundary(
      child: InkWell(
        onTap: () => setState(() => _picked = spec.id),
        borderRadius: BorderRadius.circular(18),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            decoration: BoxDecoration(
              color: spec.bgForTheme(t.themeId),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? t.primary : t.outlineVariant,
                width: selected ? 2.4 : 1.0,
              ),
            ),
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: Image.asset(
                    spec.textureAsset,
                    fit: BoxFit.cover,
                    cacheWidth: 320,
                    filterQuality: FilterQuality.low,
                    opacity: AlwaysStoppedAnimation<double>(
                      t.isDark ? 0.20 : 0.36,
                    ),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
                Positioned(
                  right: 6,
                  bottom: 4,
                  child: Image.asset(
                    spec.stickerAsset,
                    width: 54,
                    height: 54,
                    cacheWidth: 128,
                    filterQuality: FilterQuality.low,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      spec.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                    Text(
                      spec.mascotName,
                      style: TextStyle(
                        fontSize: 12,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: t.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '使用中',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: t.onPrimary,
                          ),
                        ),
                      ),
                  ],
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
