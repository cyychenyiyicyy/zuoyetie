import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/checkin_models.dart';
import '../../common/zuoyetie_snackbar.dart';

/// Settings tab for configuring total class seat numbers and excluded seats.
class CheckinSettingsSection extends ConsumerStatefulWidget {
  const CheckinSettingsSection({super.key});

  @override
  ConsumerState<CheckinSettingsSection> createState() =>
      _CheckinSettingsSectionState();
}

class _CheckinSettingsSectionState
    extends ConsumerState<CheckinSettingsSection> {
  final TextEditingController _countCtrl = TextEditingController();
  final TextEditingController _batchCtrl = TextEditingController();

  @override
  void dispose() {
    _countCtrl.dispose();
    _batchCtrl.dispose();
    super.dispose();
  }

  void _syncCountText(int seatCount) {
    final desired = seatCount.toString();
    if (_countCtrl.text != desired) {
      _countCtrl.value = TextEditingValue(
        text: desired,
        selection: TextSelection.collapsed(offset: desired.length),
      );
    }
  }

  Future<void> _setSeatCount(ClassSeatConfig current, int nextCount) async {
    final clamped = nextCount.clamp(
      ClassSeatConfig.minSeatCount,
      ClassSeatConfig.maxSeatCount,
    );
    if (clamped == current.seatCount) return;
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateSeatConfig(current.copyWith(seatCount: clamped));
  }

  Future<void> _toggleExcluded(ClassSeatConfig current, int seat) async {
    final next = current.excludedSeats.toSet();
    if (!next.remove(seat)) {
      next.add(seat);
    }
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateSeatConfig(current.copyWith(excludedSeats: next));
  }

  Future<void> _applyBatchExclude(ClassSeatConfig current) async {
    final raw = _batchCtrl.text.trim();
    if (raw.isEmpty) return;
    final matches = RegExp(r'\d+').allMatches(raw);
    final parsed = <int>{...current.excludedSeats};
    var added = 0;
    for (final m in matches) {
      final n = int.tryParse(m.group(0) ?? '');
      if (n != null && n >= 1 && n <= current.seatCount) {
        if (parsed.add(n)) added++;
      }
    }
    _batchCtrl.clear();
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateSeatConfig(current.copyWith(excludedSeats: parsed));
    if (mounted) {
      showZuoyetieSnackBar(
        context,
        added > 0 ? '已新增排除 $added 个座位号' : '输入范围内的座位号均已在排除列表中',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(homeworkControllerProvider).db;
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final cfg = db.checkin.seatConfig;
    final excludedSet = cfg.excludedSet;
    final activeCount = cfg.seatCount - excludedSet.length;
    final t = ZuoyetieTokens.of(context);
    _syncCountText(cfg.seatCount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Overview Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: t.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: t.outlineVariant.withValues(alpha: 0.65)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.groups_rounded, color: t.primary, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '全班座位总数',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  // Stepper
                  IconButton.filledTonal(
                    tooltip: '减少 1 个座位',
                    onPressed: cfg.seatCount <= ClassSeatConfig.minSeatCount
                        ? null
                        : () => _setSeatCount(cfg, cfg.seatCount - 1),
                    icon: const Icon(Icons.remove_rounded, size: 18),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 76,
                    child: TextField(
                      key: const ValueKey('seat-count-input'),
                      controller: _countCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (v) {
                        final parsed = int.tryParse(v.trim());
                        if (parsed != null) {
                          _setSeatCount(cfg, parsed);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: '增加 1 个座位',
                    onPressed: cfg.seatCount >= ClassSeatConfig.maxSeatCount
                        ? null
                        : () => _setSeatCount(cfg, cfg.seatCount + 1),
                    icon: const Icon(Icons.add_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    '常用人数：',
                    style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                  ),
                  for (final preset in const <int>[35, 40, 45, 50, 55, 60])
                    ChoiceChip(
                      label: Text('$preset 人'),
                      selected: cfg.seatCount == preset,
                      onSelected: (_) => _setSeatCount(cfg, preset),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '当前共 ${cfg.seatCount} 个座位，已排除 ${excludedSet.length} 个，实际参与缺交登记 $activeCount 人。设置会自动随云同步保存。',
                style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // Excluded Seats Section
        Row(
          children: <Widget>[
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '无需登记的座位号（空座 / 长期不来）',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 2),
                  Text(
                    '直接点击下方座位号即可跳过；登记模式下会自动隐藏这些座位',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (cfg.excludedSeats.isNotEmpty)
              TextButton(
                onPressed: () => ctrl.updateSeatConfig(
                  cfg.copyWith(excludedSeats: const <int>[]),
                ),
                child: const Text('清空排除'),
              ),
          ],
        ),
        const SizedBox(height: 10),

        // Quick batch input row
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _batchCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: '快捷输入要排除的座位号，如：12, 25, 38',
                  prefixIcon: Icon(Icons.person_off_outlined, size: 18),
                ),
                onSubmitted: (_) => _applyBatchExclude(cfg),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: () => _applyBatchExclude(cfg),
              child: const Text('添加排除'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Visual Seat Grid
        RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: t.outlineVariant.withValues(alpha: 0.65),
              ),
            ),
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
              children: <Widget>[
                for (var seat = 1; seat <= cfg.seatCount; seat++)
                  _ExcludeSeatTile(
                    key: ValueKey('cfg-seat-$seat'),
                    seat: seat,
                    excluded: excludedSet.contains(seat),
                    onTap: () => _toggleExcluded(cfg, seat),
                  ),
              ],
            ),
          ),
        ),
        if (cfg.excludedSeats.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '已排除：${cfg.excludedSeats.map((s) => '$s号').join('、')}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: t.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _ExcludeSeatTile extends StatelessWidget {
  const _ExcludeSeatTile({
    super.key,
    required this.seat,
    required this.excluded,
    required this.onTap,
  });

  final int seat;
  final bool excluded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: excluded
          ? t.errorContainer.withValues(alpha: 0.65)
          : t.surfaceContainer,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 48,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: excluded
                  ? t.error.withValues(alpha: 0.65)
                  : t.outlineVariant.withValues(alpha: 0.7),
              width: excluded ? 1.5 : 1,
            ),
          ),
          child: Text(
            '$seat',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              decoration: excluded ? TextDecoration.lineThrough : null,
              color: excluded ? t.error : t.onSurface,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
