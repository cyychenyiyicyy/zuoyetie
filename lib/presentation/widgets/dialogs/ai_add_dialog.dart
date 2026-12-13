import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/ai_lab_models.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';

/// Review the transcript without recording or adding anything on open.
class AiAddDialog extends ConsumerStatefulWidget {
  const AiAddDialog({
    super.key,
    required this.transcript,
    required this.date,
    required this.initialItems,
  });
  final String transcript;
  final String date;
  final List<AiParsedItem> initialItems;
  @override
  ConsumerState<AiAddDialog> createState() => _AiAddDialogState();
}

class _AiAddDialogState extends ConsumerState<AiAddDialog> {
  late final TextEditingController _transcriptCtrl;
  bool _busy = false;
  late String _status;
  late List<AiParsedItem> _items;

  @override
  void initState() {
    super.initState();
    _transcriptCtrl = TextEditingController(text: widget.transcript);
    _review(widget.initialItems);
  }

  void _review(List<AiParsedItem> items) {
    final text = _transcriptCtrl.text.trim();
    _items = items.isNotEmpty
        ? List.of(items)
        : [
            if (text.isNotEmpty)
              AiParsedItem(subjectId: '', book: text, detail: ''),
          ];
    _status = items.isEmpty
        ? '请选择科目，可直接编辑作业内容。'
        : '请核对科目和内容，确认后添加到 ${widget.date}。';
  }

  @override
  void dispose() {
    _transcriptCtrl.dispose();
    super.dispose();
  }

  Future<void> _parseTranscript() async {
    final text = _transcriptCtrl.text.trim();
    if (text.isEmpty) return;
    final aiCfg = ref.read(homeworkControllerProvider).db.ai;
    setState(() {
      _busy = true;
      _status = '正在整理作业…';
    });
    try {
      final res = await ref
          .read(aiServiceRepositoryProvider)
          .parseManualHomework(aiCfg, text);
      if (mounted) setState(() => _review(res.items));
    } catch (_) {
      if (mounted) setState(() => _status = '整理失败，仍可手动选择科目并编辑。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAddAll() async {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    if (_busy) return;
    setState(() => _busy = true);
    for (final item in _items.toList()) {
      await ctrl.addHomework(
        dateKey: widget.date,
        subjectId: item.subjectId,
        book: item.book,
        detail: item.detail,
        due: item.due,
        note: item.note,
      );
    }
    if (mounted) {
      showZuoyetieSnackBar(
        context,
        '已添加 ${_items.length} 条 AI 识别作业',
        icon: Icons.check_circle_outline_rounded,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final db = ref.watch(homeworkControllerProvider).db;
    final subjects = db.subjects.where((s) => !db.archived.contains(s.id));
    final valid =
        _items.isNotEmpty &&
        _items.every(
          (i) =>
              i.book.trim().isNotEmpty &&
              subjects.any((s) => s.id == i.subjectId),
        );
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.auto_awesome_rounded, color: t.primary),
                  const SizedBox(width: 8),
                  const Text(
                    '核对识别结果',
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

              Text(
                _status,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.onSurfaceVariant),
              ),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 16),
              // Editable transcript
              TextField(
                controller: _transcriptCtrl,
                enabled: !_busy,
                onChanged: (_) {
                  setState(() => _review(const []));
                },
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '识别文本（可直接编辑或粘贴）',
                  hintText: '例如：数学练习册12到14页明天交，语文背诵登高全篇',
                ),
              ),
              const SizedBox(height: 12),

              // Parsed editable rows
              Flexible(
                child: _items.isEmpty
                    ? Center(
                        heightFactor: 3,
                        child: Text(
                          '暂无待确认条目',
                          style: TextStyle(color: t.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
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
                                  hint: const Text('选择科目'),
                                  value:
                                      subjects.any(
                                        (s) => s.id == item.subjectId,
                                      )
                                      ? item.subjectId
                                      : null,
                                  items: subjects
                                      .map(
                                        (s) => DropdownMenuItem<String>(
                                          value: s.id,
                                          child: Text(s.name),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setState(() {
                                      _items[idx] = item.copyWith(subjectId: v);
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
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: '核对作业',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                  ),
                                  onPressed: _busy
                                      ? null
                                      : () async {
                                          final updated =
                                              await showZuoyetieDialog<
                                                AiParsedItem
                                              >(
                                                context: context,
                                                builder: (_) =>
                                                    _CheckItem(item),
                                              );
                                          if (updated != null && mounted) {
                                            setState(
                                              () => _items[idx] = updated,
                                            );
                                          }
                                        },
                                ),
                                IconButton(
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _items.removeAt(idx),
                                        ),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: t.error,
                                    size: 20,
                                  ),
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
                  if (db.ai.isReady('llm'))
                    OutlinedButton(
                      onPressed: _busy || _transcriptCtrl.text.trim().isEmpty
                          ? null
                          : _parseTranscript,
                      child: Text(_items.isEmpty ? '整理作业' : '重新整理'),
                    ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: !valid || _busy ? null : _confirmAddAll,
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

class _CheckItem extends StatefulWidget {
  const _CheckItem(this.item);
  final AiParsedItem item;
  @override
  State<_CheckItem> createState() => _CheckItemState();
}

class _CheckItemState extends State<_CheckItem> {
  late AiParsedItem value = widget.item;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('核对作业'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            initialValue: value.book,
            decoration: const InputDecoration(labelText: '作业本或任务'),
            onChanged: (s) =>
                setState(() => value = value.copyWith(book: s.trim())),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: value.detail,
            decoration: const InputDecoration(labelText: '作业内容'),
            onChanged: (s) => value = value.copyWith(detail: s.trim()),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: value.due,
            decoration: const InputDecoration(labelText: '截止时间'),
            onChanged: (s) => value = value.copyWith(due: s.trim()),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: value.note,
            decoration: const InputDecoration(labelText: '备注要求'),
            onChanged: (s) => value = value.copyWith(note: s.trim()),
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
        onPressed: value.book.isEmpty
            ? null
            : () => Navigator.pop(context, value),
        child: const Text('应用'),
      ),
    ],
  );
}
