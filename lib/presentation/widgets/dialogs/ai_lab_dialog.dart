import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/ai_lab_controller.dart';
import '../../../application/providers/desktop_shell_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/ai_lab_models.dart';

/// AI Lab 24/7 Classroom Listening dialog:
/// Hero orb + 12 phase labels + live RMS meter + live transcript & Flush Now +
/// autostart checkboxes + 36-batch history + model JSON + auto-add log + debug events.
class AiLabDialog extends ConsumerStatefulWidget {
  const AiLabDialog({super.key});

  @override
  ConsumerState<AiLabDialog> createState() => _AiLabDialogState();
}

class _AiLabDialogState extends ConsumerState<AiLabDialog> {
  int _selectedBatchIdx = 0;

  @override
  Widget build(BuildContext context) {
    // Watch everything except high-frequency RMS `level` so mic ticks only
    // repaint the isolated level bar below instead of rebuilding this dialog.
    ref.watch(
      aiLabControllerProvider.select(
        (s) => (
          s.phase,
          s.isRunning,
          s.transcribedCount,
          s.addedTotalCount,
          s.lastError,
          s.prefs,
          s.livePartCount,
          s.liveTranscript,
          s.nextFlushEtaSec,
          s.batches,
          s.history,
          s.events,
        ),
      ),
    );
    final lab = ref.read(aiLabControllerProvider);
    final labCtrl = ref.read(aiLabControllerProvider.notifier);
    final hwDb = ref.watch(homeworkControllerProvider.select((s) => s.db));
    final shell = ref.watch(desktopShellControllerProvider);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);

    final selectedBatch = lab.batches.isEmpty
        ? null
        : lab.batches[_selectedBatchIdx.clamp(0, lab.batches.length - 1)];

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.graphic_eq_rounded, color: t.primary, size: 26),
                  const SizedBox(width: 8),
                  const Text(
                    'AI 识别 · 全天课堂自动识别',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Text(
                    lab.isRunning ? '正在监听 · 关闭弹窗后仍会继续运行' : '麦克风未开启',
                    style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Hero Status Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.surfaceContainer,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: lab.phase == AiLabPhase.error
                        ? t.error
                        : (lab.isRunning ? t.primary : t.outlineVariant),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                (lab.phase == AiLabPhase.error
                                        ? t.error
                                        : (lab.isRunning
                                              ? t.primary
                                              : t.outline))
                                    .withValues(alpha: 0.18),
                          ),
                          child: Icon(
                            lab.isRunning
                                ? Icons.mic_rounded
                                : Icons.mic_off_rounded,
                            color: lab.phase == AiLabPhase.error
                                ? t.error
                                : (lab.isRunning ? t.primary : t.outline),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                lab.phase.label,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: t.onSurface,
                                ),
                              ),
                              Text(
                                '16kHz VAD · 已转写 ${lab.transcribedCount} 段 · 自动入板 ${lab.addedTotalCount} 条',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.onSurfaceVariant,
                                ),
                              ),
                              if (lab.lastError.isNotEmpty)
                                Text(
                                  lab.lastError,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.error,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: lab.isRunning
                              ? labCtrl.stop
                              : labCtrl.start,
                          style: FilledButton.styleFrom(
                            backgroundColor: lab.isRunning
                                ? t.error
                                : t.primary,
                            foregroundColor: lab.isRunning
                                ? Colors.white
                                : t.onPrimary,
                          ),
                          icon: Icon(
                            lab.isRunning
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                          ),
                          label: Text(lab.isRunning ? '停止识别' : '开启识别'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    RepaintBoundary(
                      child: Consumer(
                        builder: (context, ref, _) {
                          final level = ref.watch(
                            aiLabControllerProvider.select((s) => s.level),
                          );
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: level.clamp(0.0, 1.0),
                              minHeight: 8,
                              backgroundColor: t.surfaceContainerHighest,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        if (!kIsWeb)
                          Checkbox(
                            value: lab.prefs.autoStart,
                            onChanged: (v) => labCtrl.setAutoStart(v ?? false),
                          ),
                        if (!kIsWeb) const Text('打开应用自动开启识别'),
                        const SizedBox(width: 24),
                        if (!kIsWeb)
                          Checkbox(
                            value: shell.autoStartEnabled,
                            onChanged: (v) =>
                                shellCtrl.setOsAutoStart(v ?? false),
                          ),
                        if (!kIsWeb) const Text('开机后台静默自启（--background）'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Scrollable live batch + history + debug
              Expanded(
                child: ListView(
                  children: <Widget>[
                    // Live accumulating batch
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: t.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                '实时累计批次（${lab.livePartCount} 段 · ${lab.liveTranscript.length} 字'
                                '${lab.nextFlushEtaSec != null ? ' · 预计 ${lab.nextFlushEtaSec}s 后识别' : ''}）',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: lab.liveTranscript.isEmpty
                                    ? null
                                    : () => Clipboard.setData(
                                        ClipboardData(text: lab.liveTranscript),
                                      ),
                                child: const Text('复制实时'),
                              ),
                              FilledButton.tonal(
                                onPressed: lab.liveTranscript.isEmpty
                                    ? null
                                    : labCtrl.flushNow,
                                child: const Text('立即识别'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(
                              minHeight: 60,
                              maxHeight: 130,
                            ),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: t.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                lab.liveTranscript.isEmpty
                                    ? '等待教室人声触发 16kHz VAD...'
                                    : lab.liveTranscript,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: lab.liveTranscript.isEmpty
                                      ? t.onSurfaceVariant
                                      : t.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // History batch inspector (up to 36 batches)
                    if (lab.batches.isNotEmpty) ...<Widget>[
                      Row(
                        children: <Widget>[
                          const Text(
                            '历史批次记录',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 12),
                          DropdownButton<int>(
                            value: _selectedBatchIdx.clamp(
                              0,
                              lab.batches.length - 1,
                            ),
                            items: <DropdownMenuItem<int>>[
                              for (var i = 0; i < lab.batches.length; i++)
                                DropdownMenuItem<int>(
                                  value: i,
                                  child: Text(
                                    '#${i + 1} · ${lab.batches[i].partCount} 段 · ${lab.batches[i].status} (+${lab.batches[i].addedCount})',
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _selectedBatchIdx = v);
                              }
                            },
                          ),
                          const Spacer(),
                          if (selectedBatch != null)
                            TextButton(
                              onPressed: () => Clipboard.setData(
                                ClipboardData(text: selectedBatch.transcript),
                              ),
                              child: const Text('复制转写'),
                            ),
                        ],
                      ),
                      if (selectedBatch != null) ...<Widget>[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: t.surfaceContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: SelectableText(
                            selectedBatch.transcript,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        if (selectedBatch.rawModelOutput.isNotEmpty)
                          ExpansionTile(
                            title: const Text(
                              '查看模型 JSON 输出',
                              style: TextStyle(fontSize: 13),
                            ),
                            children: <Widget>[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                color: t.surfaceContainer,
                                child: SelectableText(
                                  selectedBatch.rawModelOutput,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                      const SizedBox(height: 12),
                    ],

                    // Auto-added items history
                    if (lab.history.isNotEmpty) ...<Widget>[
                      const Text(
                        '自动添加记录',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      for (final row in lab.history.take(10))
                        ListTile(
                          dense: true,
                          leading: Icon(
                            hwDb.subject(row.subjectId)?.icon ??
                                Icons.check_circle_outline,
                            size: 18,
                            color: hwDb
                                .subject(row.subjectId)
                                ?.accentForTheme(t.themeId),
                          ),
                          title: Text('${row.book} ${row.detail} ${row.due}'),
                          subtitle: Text(
                            '原话依据：${row.evidence}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],

                    // Collapsible Debug Events
                    ExpansionTile(
                      title: Text(
                        '调试流水（${lab.events.length}）',
                        style: const TextStyle(fontSize: 13),
                      ),
                      children: <Widget>[
                        for (final ev in lab.events)
                          ListTile(
                            dense: true,
                            title: Text(
                              '[${ev.level}] ${ev.message}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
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
