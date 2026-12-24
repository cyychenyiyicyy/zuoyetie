import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/device_usage.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/card_style.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import '../../common/modal_dialog_helper.dart';
import '../board/designed_card.dart';
import 'subject_settings.dart';

Future<void> openSetup(BuildContext context, {bool first = false}) =>
    showZuoyetieDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SetupWizard(first: first),
    );

class SetupWizard extends ConsumerStatefulWidget {
  const SetupWizard({super.key, required this.first});
  final bool first;
  @override
  ConsumerState<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends ConsumerState<SetupWizard> {
  late HomeworkDb draft;
  late bool enabled;
  int step = 0;
  String? activeId;
  bool saving = false;
  bool intro = true;
  String error = '';
  static const labels = ['欢迎', '常用科目', '作业本与常用词', '显示与隐私'];
  static const titles = ['欢迎使用作业帖', '平时要布置哪些科目？', '准备好常用的作业', '调整显示与隐私'];
  static const hints = [
    '从选科目到布置作业，点几下就能完成。',
    '选中的科目会出现在添加轮盘里。以后可以在设置中调整。',
    '选择科目，点按已有名称修改。排在前面的选项会优先显示。',
    '选一个适合教室屏幕的主题和字号。',
  ];

  @override
  void initState() {
    super.initState();
    draft = ref.read(homeworkControllerProvider).db;
    enabled = ref.read(deviceUsageProvider).enabled;
  }

  Future<void> finish({bool skip = false}) async {
    if (saving) return;
    if (!widget.first && skip) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = true;
      error = '';
    });
    try {
      final usage = ref.read(deviceUsageProvider);
      if (!skip) {
        await ref.read(homeworkControllerProvider.notifier).applySetup(draft);
      }
      await usage.configure(enabled: !skip && enabled, finish: true);
      if (!mounted) return;
      if (usage.writeError) throw StateError('local preferences');
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          error = '保存失败，请检查数据目录后重试。';
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final last = step == 3;
    return PopScope(
      canPop: !widget.first && !saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 910, maxHeight: 592),
          child: intro && !MediaQuery.disableAnimationsOf(context)
              ? SizedBox.expand(
                  child: _BrandIntro(
                    finish: () {
                      if (mounted && intro) setState(() => intro = false);
                    },
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 221,
                      padding: const EdgeInsets.fromLTRB(23, 32, 19, 24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: t.isDark
                              ? const [Color(0xff16332a), Color(0xff202e29)]
                              : const [Color(0xffd9f2e4), Color(0xffedf6ef)],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/icons/icon128.png',
                                width: 46,
                              ),
                              const SizedBox(width: 12),
                              const Text(
                                '作业帖',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 40),
                          for (var i = 0; i < labels.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: i <= step
                                        ? t.primary
                                        : t.surface,
                                    foregroundColor: i <= step
                                        ? t.onPrimary
                                        : t.onSurfaceVariant,
                                    child: i < step
                                        ? const Icon(
                                            Icons.check_rounded,
                                            size: 18,
                                          )
                                        : Text(
                                            '${i + 1}',
                                            style: const TextStyle(
                                              fontSize: 15,
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    labels[i],
                                    style: TextStyle(
                                      color: step == i
                                          ? t.primary
                                          : t.onSurfaceVariant,
                                      fontSize: 16,
                                      fontWeight: step == i
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const Spacer(),
                          Text(
                            '第 ${step + 1} 步  /  共 4 步',
                            style: TextStyle(
                              color: t.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TweenAnimationBuilder<double>(
                            tween: Tween(end: (step + 1) / 4),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 5,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 30, 32, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              titles[step],
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hints[step],
                              style: TextStyle(
                                color: t.onSurfaceVariant,
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 20),
                            Expanded(
                              child: _StepTransition(
                                step: step,
                                child: SingleChildScrollView(
                                  key: ValueKey(step),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: switch (step) {
                                    0 => welcome(t),
                                    1 => subjects(t),
                                    2 => materials(t),
                                    _ => preferences(t),
                                  },
                                ),
                              ),
                            ),
                            if (error.isNotEmpty)
                              Text(error, style: TextStyle(color: t.error)),
                            const Divider(height: 26),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: saving
                                      ? null
                                      : () => finish(skip: true),
                                  child: Text(widget.first ? '跳过设置' : '取消'),
                                ),
                                const Spacer(),
                                if (step > 0)
                                  TextButton(
                                    onPressed: saving
                                        ? null
                                        : () => setState(() {
                                            step--;
                                            error = '';
                                          }),
                                    child: const Text('上一步'),
                                  ),
                                const SizedBox(width: 12),
                                FilledButton(
                                  onPressed: saving
                                      ? null
                                      : () => last
                                            ? finish()
                                            : setState(() => step++),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(130, 48),
                                  ),
                                  child: Text(
                                    last
                                        ? (widget.first ? '进入作业帖' : '保存设置')
                                        : step == 0
                                        ? '开始设置'
                                        : '下一步',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget welcome(ZuoyetieTokens t) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 10, 6, 22),
        child: IgnorePointer(
          child: DesignedCard(
            style: CardStyle.fromJson(null)
                .withStickers([CardSticker.builtin('lemon')]),
            subject: kSubjectMap['math']!,
            font: 17,
            items: const [
              HomeworkItem(
                id: 'sample1',
                ts: 1,
                book: '校本作业',
                detail: 'P18–19',
                due: '明天交',
                note: '第 5 题选做',
              ),
              HomeworkItem(
                id: 'sample2',
                ts: 2,
                book: '导学案',
                detail: '5.4.1',
                lessonTitle: '正弦函数、余弦函数的图象',
              ),
            ],
          ),
        ),
      ),
      for (final row in const [
        (Icons.touch_app_outlined, '选科目和作业本，直接点页码或课时，也能自己填写。'),
        (Icons.auto_awesome_mosaic_outlined, '每个科目都能换背景、贴图片，作业按内容自动排版。'),
        (Icons.lock_outline_rounded, '无需登录就能使用。设置随时可改，使用日志默认关闭。'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 13),
          child: Row(
            children: [
              Icon(row.$1, size: 20, color: t.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  row.$2,
                  style: const TextStyle(height: 1.5, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  Widget subjects(ZuoyetieTokens t) {
    final all = draft.allSubjects;
    final active = draft.subjects;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (_, b) => Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final s in all)
                SizedBox(
                  width: (b.maxWidth - 20) / 3,
                  child: Builder(
                    builder: (_) {
                      final selected = !draft.archived.contains(s.id);
                      final color = t.accent(s);
                      return Semantics(
                        selected: selected,
                        button: true,
                        child: Material(
                          color: selected
                              ? color.withValues(alpha: .09)
                              : t.surfaceContainer,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            key: ValueKey('subject-${s.id}'),
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              if (selected && active.length == 1) {
                                setState(() => error = '至少保留一个科目');
                                return;
                              }
                              final hidden = {...draft.archived};
                              if (selected) {
                                hidden.add(s.id);
                              } else {
                                hidden.remove(s.id);
                              }
                              setState(() {
                                draft = draft.copyWith(archived: hidden);
                                error = '';
                              });
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 17,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    s.icon,
                                    size: 21,
                                    color: selected ? color : t.outline,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      s.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    selected
                                        ? Icons.check_circle_rounded
                                        : Icons.circle_outlined,
                                    color: selected ? color : t.outline,
                                    size: 19,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              SizedBox(
                width: (b.maxWidth - 20) / 3,
                height: 55,
                child: TextButton.icon(
                  onPressed: () => showZuoyetieDialog<void>(
                    context: context,
                    builder: (_) => SubjectForm(
                      subjects: all,
                      onCreate: (profile) => setState(() {
                        draft = draft.copyWith(
                          profiles: {...draft.profiles, profile.id: profile},
                        );
                        error = '';
                      }),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('新增科目'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '已选 ${active.length} 科。取消勾选只会隐藏快捷入口，历史作业仍会保留。',
          style: TextStyle(color: t.onSurfaceVariant, fontSize: 13),
        ),
      ],
    );
  }

  Widget materials(ZuoyetieTokens t) {
    final options = draft.subjects;
    final selected =
        options.where((s) => s.id == activeId).firstOrNull ?? options.first;
    final id = selected.id;
    final books = draft.booksOf(id).toList();
    final words = draft.wordsOf(id).toList();
    void update(bool book) {
      setState(() {
        draft = book
            ? draft.copyWith(books: {...draft.books, id: books})
            : draft.copyWith(words: {...draft.words, id: words});
      });
    }

    Future<void> edit(bool book, [int? index]) async {
      final result = await showZuoyetieDialog<BookEntry>(
        context: context,
        builder: (_) => MaterialForm(
          book: book,
          names: [...books.map((b) => b.name), ...words],
          old: index == null
              ? null
              : book
              ? books[index]
              : BookEntry(name: words[index], kind: BookKind.page),
        ),
      );
      if (result == null || !mounted) return;
      if (book) {
        if (index == null) {
          books.add(result);
        } else {
          books[index] = result;
        }
      } else {
        if (index == null) {
          words.add(result.name);
        } else {
          words[index] = result.name;
        }
      }
      update(book);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '当前科目'),
          items: [
            for (final s in options)
              DropdownMenuItem(
                value: s.id,
                child: Row(
                  children: [
                    Icon(s.icon, color: t.accent(s)),
                    const SizedBox(width: 12),
                    Text(s.name),
                  ],
                ),
              ),
          ],
          onChanged: (v) => setState(() => activeId = v),
        ),
        for (final isBook in [true, false]) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                isBook ? '常用作业本' : '常用词',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => edit(isBook),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(isBook ? '新增作业本' : '新增常用词'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            children: [
              for (var i = 0; i < (isBook ? books.length : words.length); i++)
                InputChip(
                  visualDensity: VisualDensity.compact,
                  avatar: isBook
                      ? Icon(switch (books[i].kind) {
                          BookKind.lesson => Icons.menu_book_rounded,
                          BookKind.page => Icons.dialpad_rounded,
                          BookKind.manual => Icons.edit_note_rounded,
                        }, size: 17)
                      : null,
                  label: Text(isBook ? books[i].name : words[i]),
                  onPressed: () => edit(isBook, i),
                  onDeleted: () {
                    if (isBook) {
                      books.removeAt(i);
                    } else {
                      words.removeAt(i);
                    }
                    update(isBook);
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Text(
          '稍后可在「设置 → 班级与科目」中调整顺序。',
          style: TextStyle(color: t.onSurfaceVariant, fontSize: 13),
        ),
      ],
    );
  }

  Widget preferences(ZuoyetieTokens t) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '看板主题',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(
            value: 'light',
            icon: Icon(Icons.light_mode_outlined),
            label: Text('浅色白板'),
          ),
          ButtonSegment(
            value: 'dark',
            icon: Icon(Icons.dark_mode_outlined),
            label: Text('深色黑板'),
          ),
        ],
        selected: {draft.prefs.theme},
        onSelectionChanged: (s) => setState(
          () => draft = draft.copyWith(
            prefs: draft.prefs.copyWith(theme: s.first),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        '看板字号  ${(draft.prefs.scale * 100).round()}%',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
      Slider(
        min: .8,
        max: 1.8,
        divisions: 20,
        value: draft.prefs.scale,
        onChanged: (v) => setState(
          () => draft = draft.copyWith(prefs: draft.prefs.copyWith(scale: v)),
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: draft.prefs.theme == 'dark'
              ? const Color(0xff1d2927)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          '校本作业   P18–19',
          style: TextStyle(
            fontSize: 17 * draft.prefs.scale,
            color: draft.prefs.theme == 'dark'
                ? Colors.white
                : const Color(0xff1d2927),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      const SizedBox(height: 14),
      UsageChoice(
        value: enabled,
        onChanged: (v) => setState(() => enabled = v),
      ),
    ],
  );
}

class UsageChoice extends StatelessWidget {
  const UsageChoice({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile(
    key: const ValueKey('usage-opt-in'),
    contentPadding: EdgeInsets.zero,
    value: value,
    onChanged: onChanged,
    title: const Text(
      '允许记录本机使用日志',
      style: TextStyle(fontWeight: FontWeight.bold),
    ),
    subtitle: const Text(
      '记录操作时间、功能、版本和读写异常类型，最多保留 500 条。不记作业内容、账号或设备标识。仅存本机，关闭即清空。',
      style: TextStyle(height: 1.55),
    ),
  );
}

class UsageSettings extends ConsumerWidget {
  const UsageSettings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ZuoyetieTokens.of(context);
    final device = ref.watch(deviceUsageProvider);
    return ListenableBuilder(
      listenable: device,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '初次使用引导',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: t.onSurfaceVariant,
              ),
            ),
          ),
          Material(
            color: t.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.55)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: Image.asset('assets/icons/icon64.png', width: 38),
              title: const Text(
                '重新打开使用引导',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('调整常用科目、作业本、常用词和显示设置'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openSetup(context),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '本机隐私与诊断日志',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: t.onSurfaceVariant,
              ),
            ),
          ),
          Material(
            color: t.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.55)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UsageChoice(
                    value: device.enabled,
                    onChanged: (v) => device.configure(enabled: v),
                  ),
                  if (device.writeError)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '无法保存本机设置，请检查数据目录。',
                        style: TextStyle(color: t.error),
                      ),
                    ),
                  if (device.enabled) ...[
                    Divider(
                      height: 24,
                      color: t.outlineVariant.withValues(alpha: 0.4),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '最近 ${device.total} 条记录',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => showZuoyetieDialog<void>(
                            context: context,
                            builder: (_) => UsageLogDialog(device.events),
                          ),
                          icon: const Icon(
                            Icons.receipt_long_outlined,
                            size: 18,
                          ),
                          label: const Text('查看日志'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Text(
                          '日志分析',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: device.total == 0
                              ? null
                              : () async {
                                  if (await confirmAction(
                                    context,
                                    '清空本机使用日志？',
                                    '不会删除作业或更改设置。',
                                    '清空日志',
                                  )) {
                                    await device.clear();
                                  }
                                },
                          child: const Text('清空日志'),
                        ),
                      ],
                    ),
                    for (final e in UsageEvent.values)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 115,
                              child: Text(
                                e.label,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Expanded(
                              child: LinearProgressIndicator(
                                value: device.total == 0
                                    ? 0
                                    : device.count(e) / device.total,
                                minHeight: 7,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            SizedBox(
                              width: 56,
                              child: Text(
                                '${device.count(e)}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    '日志仅保存在此电脑的当前用户目录，不随作业导出或云同步。',
                    style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class UsageLogDialog extends StatelessWidget {
  const UsageLogDialog(this.events, {super.key});
  final List<UsageEntry> events;
  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 580),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '本机使用日志',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭日志',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                '按时间倒序显示，最多保留最近 500 条。仅保存在本机。',
                style: TextStyle(color: t.onSurfaceVariant),
              ),
              const Divider(height: 28),
              Expanded(
                child: events.isEmpty
                    ? const Center(child: Text('还没有使用记录'))
                    : ListView.separated(
                        itemCount: events.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final item = events[events.length - 1 - i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              item.failed
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_outline_rounded,
                              color: item.failed ? t.error : t.primary,
                            ),
                            title: Text(item.event.label),
                            subtitle: Text(item.time),
                            trailing: Text('v${item.version}'),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandIntro extends StatelessWidget {
  const _BrandIntro({required this.finish});
  final VoidCallback finish;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '跳过开场动画',
    child: GestureDetector(
      onTap: finish,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1350),
        onEnd: finish,
        builder: (context, value, _) {
          final reveal = Curves.easeOutCubic.transform(
            (value / .55).clamp(0, 1),
          );
          final letters = Curves.easeOutCubic.transform(
            ((value - .24) / .42).clamp(0, 1),
          );
          final exit = Curves.easeIn.transform(
            ((value - .86) / .14).clamp(0, 1),
          );
          return DecoratedBox(
            key: const ValueKey('brand-intro'),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xff103f32),
                  Color(0xff00684a),
                  Color(0xff084638),
                ],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  Positioned(
                    child: Transform.scale(
                      scale: .76 + .42 * reveal + .18 * value,
                      child: Container(
                        width: 210 + i * 118.0,
                        height: 210 + i * 118.0,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: 1.2,
                            color: Colors.white.withValues(
                              alpha: (.15 - .035 * i) * reveal * (1 - exit),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Opacity(
                  opacity: (1 - exit) * reveal,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: Offset(0, 22 * (1 - reveal)),
                        child: Transform.scale(
                          scale: .68 + .32 * reveal,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .09),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .16),
                              ),
                              borderRadius: BorderRadius.circular(34),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: .15),
                                  blurRadius: 24,
                                  offset: const Offset(0, 9),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(6),
                            child: Image.asset(
                              'assets/icons/icon256.png',
                              height: 98,
                              width: 98,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Opacity(
                        opacity: letters,
                        child: Transform.translate(
                          offset: Offset(0, 10 * (1 - letters)),
                          child: const Text(
                            '作业帖',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 34,
                              letterSpacing: 4,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        width: 120 * letters,
                        height: 3,
                        decoration: BoxDecoration(
                          color: const Color(0xffa5f2c9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ),
                ),
                const Positioned(
                  bottom: 20,
                  right: 24,
                  child: Text(
                    '轻触跳过',
                    style: TextStyle(fontSize: 13, color: Colors.white70),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _StepTransition extends StatelessWidget {
  const _StepTransition({required this.step, required this.child});
  final int step;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(step),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: 1),
      child: RepaintBoundary(child: child),
      builder: (_, value, content) {
        if (value >= 0.999) return content!;
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(18 * (1 - value), 0),
            child: content,
          ),
        );
      },
    );
  }
}
