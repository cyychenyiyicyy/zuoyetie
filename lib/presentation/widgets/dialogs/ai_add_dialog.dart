import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../data/audio/audio_capture_service.dart';
import '../../../domain/entities/ai_lab_models.dart';

/// AI Add dialog: press-to-record -> ASR -> LLM parse -> editable rows -> batch add.
class AiAddDialog extends ConsumerStatefulWidget {
  const AiAddDialog({super.key});

  @override
  ConsumerState<AiAddDialog> createState() => _AiAddDialogState();
}

class _AiAddDialogState extends ConsumerState<AiAddDialog> {
  final AudioCaptureService _capture = AudioCaptureService();
  final TextEditingController _transcriptCtrl = TextEditingController();
  bool _recording = false;
  bool _busy = false;
  String _status = '点击下方麦克风口述作业，或直接输入文本由 AI 拆解';
  List<AiParsedItem> _items = <AiParsedItem>[];

  @override
  void dispose() {
    unawaited(_capture.dispose());
    _transcriptCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleRecord() async {
    final aiCfg = ref.read(homeworkControllerProvider).db.ai;
    if (!aiCfg.isReady('asr')) {
      setState(() => _status = '请先在「设置 → 云同步与 AI」激活贴云或填写语音 API Key');
      return;
    }

    if (!_recording) {
      final ok = await _capture.startSingleShot();
      if (!ok) {
        setState(() => _status = '无法打开麦克风，请检查系统录音权限');
        return;
      }
      setState(() {
        _recording = true;
        _status = '正在录音，说完后再次点击停止...';
      });
      return;
    }

    setState(() {
      _recording = false;
      _busy = true;
      _status = '正在语音转写...';
    });
    try {
      final wav = await _capture.stopSingleShotWav();
      if (wav == null || wav.length <= 44) {
        setState(() {
          _busy = false;
          _status = '未采集到有效音频';
        });
        return;
      }
      final text = await ref
          .read(aiServiceRepositoryProvider)
          .transcribeWav(aiCfg, wav);
      _transcriptCtrl.text = text;
      await _parseTranscript();
    } catch (e) {
      setState(() {
        _busy = false;
        _status = '语音转写失败：$e';
      });
    }
  }

  Future<void> _parseTranscript() async {
    final text = _transcriptCtrl.text.trim();
    if (text.isEmpty) {
      setState(() {
        _busy = false;
        _status = '请先录音或输入口述文本';
      });
      return;
    }
    final aiCfg = ref.read(homeworkControllerProvider).db.ai;
    if (!aiCfg.isReady('llm')) {
      setState(() {
        _busy = false;
        _status = '请先在「设置 → 云同步与 AI」激活贴云或填写大语言模型 Key';
      });
      return;
    }

    setState(() {
      _busy = true;
      _status = 'AI 正在智能拆解各科作业...';
    });
    try {
      final res = await ref
          .read(aiServiceRepositoryProvider)
          .parseManualHomework(aiCfg, text);
      setState(() {
        _busy = false;
        _items = res.items;
        _status = res.items.isEmpty
            ? '未识别到明确作业条目，可修改文本后重新整理'
            : '已拆解出 ${res.items.length} 条作业，核对后点击确认添加';
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _status = 'AI 整理失败：$e';
      });
    }
  }

  Future<void> _confirmAddAll() async {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    for (final item in _items) {
      await ctrl.addHomework(
        subjectId: item.subjectId,
        book: item.book,
        detail: item.detail,
        due: item.due,
        note: item.note,
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已添加 ${_items.length} 条 AI 识别作业')),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.auto_awesome_rounded, color: t.primary),
                  const SizedBox(width: 8),
                  const Text(
                    'AI 口述添加作业',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Mic bar + status
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: t.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: <Widget>[
                    FilledButton.icon(
                      onPressed: _busy ? null : _toggleRecord,
                      style: FilledButton.styleFrom(
                        backgroundColor: _recording ? t.error : t.primary,
                        foregroundColor:
                            _recording ? Colors.white : t.onPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                      ),
                      icon: Icon(_recording
                          ? Icons.stop_rounded
                          : Icons.mic_rounded),
                      label: Text(_recording ? '停止录音' : '按住 / 点击口述'),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        _status,
                        style: TextStyle(color: t.onSurfaceVariant),
                      ),
                    ),
                    if (_busy)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Editable transcript
              TextField(
                controller: _transcriptCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '识别文本（可直接编辑或粘贴）',
                  hintText: '例如：数学练习册12到14页明天交，语文背诵登高全篇',
                ),
              ),
              const SizedBox(height: 12),

              // Parsed editable rows
              Expanded(
                child: _items.isEmpty
                    ? Center(
                        child: Text(
                          '暂无待确认条目',
                          style: TextStyle(color: t.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final item = _items[idx];
                          return Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: t.surfaceContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: <Widget>[
                                DropdownButton<String>(
                                  value: item.subjectId,
                                  items: kSubjects
                                      .map((s) => DropdownMenuItem<String>(
                                            value: s.id,
                                            child: Text(s.name),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setState(() {
                                      _items[idx] =
                                          item.copyWith(subjectId: v);
                                    });
                                  },
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${item.book}'
                                    '${item.detail.isNotEmpty ? ' · ${item.detail}' : ''}'
                                    '${item.due.isNotEmpty ? ' [${item.due}]' : ''}'
                                    '${item.note.isNotEmpty ? '（${item.note}）' : ''}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      setState(() => _items.removeAt(idx)),
                                  icon: Icon(Icons.delete_outline_rounded,
                                      color: t.error, size: 20),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  OutlinedButton(
                    onPressed: _busy ? null : _parseTranscript,
                    child: const Text('重新整理'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed:
                        _items.isEmpty || _busy ? null : _confirmAddAll,
                    icon: const Icon(Icons.check_rounded),
                    label: Text('确认添加 (${_items.length})'),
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
