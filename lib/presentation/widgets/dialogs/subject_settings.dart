import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/id_generator.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/subject_profile.dart';
import '../../common/modal_dialog_helper.dart';
import 'card_studio.dart';

class SubjectSettings extends ConsumerStatefulWidget {
  const SubjectSettings({
    super.key,
    this.studio = false,
    this.scrollable = false,
  });
  final bool studio;
  final bool scrollable;

  @override
  ConsumerState<SubjectSettings> createState() => _SubjectSettingsState();
}

class _SubjectSettingsState extends ConsumerState<SubjectSettings> {
  bool _multiSelect = false;
  final Set<String> _selectedIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final db = ref.watch(homeworkControllerProvider).db;
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);
    final validIds = db.subjects.map((s) => s.id).toSet();
    _selectedIds.removeWhere((id) => !validIds.contains(id));

    void edit([SubjectConfig? sub]) {
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => SubjectForm(subject: sub),
      );
    }

    void design(SubjectConfig s, {List<SubjectConfig>? targets}) {
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => CardStudio(subject: s, targetSubjects: targets),
        barrierDismissible: false,
      );
    }

    void toggleMulti() {
      setState(() {
        _multiSelect = !_multiSelect;
        if (!_multiSelect) _selectedIds.clear();
      });
    }

    void openBatchDesign() {
      final picked = db.subjects
          .where((s) => _selectedIds.contains(s.id))
          .toList();
      if (picked.isEmpty) return;
      design(picked.first, targets: picked);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                studio
                    ? (_multiSelect
                          ? '已选 ${_selectedIds.length} 个科目，可一键统一设置卡片样式与布局'
                          : '点击科目单独设计，或开启「多选统一设置」批量美化多个科目')
                    : '${db.subjects.length} 个科目 · 轮盘和快捷录入同步更新',
                style: TextStyle(color: t.onSurfaceVariant),
              ),
            ),
            if (studio) ...[
              if (_multiSelect) ...[
                TextButton(
                  onPressed: () => setState(() {
                    if (_selectedIds.length == db.subjects.length) {
                      _selectedIds.clear();
                    } else {
                      _selectedIds
                        ..clear()
                        ..addAll(db.subjects.map((s) => s.id));
                    }
                  }),
                  child: Text(
                    _selectedIds.length == db.subjects.length ? '取消全选' : '全选',
                  ),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  key: const ValueKey('batch-design-subjects'),
                  onPressed: _selectedIds.isEmpty ? null : openBatchDesign,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                  label: Text('统一编辑 (${_selectedIds.length})'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: toggleMulti,
                  child: const Text('退出多选'),
                ),
              ] else
                FilledButton.tonalIcon(
                  key: const ValueKey('toggle-multi-subject-style'),
                  onPressed: toggleMulti,
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text('多选统一设置'),
                ),
            ] else
              FilledButton.icon(
                onPressed: edit,
                icon: const Icon(Icons.add_rounded),
                label: const Text('新增科目'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (widget.scrollable)
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                for (final s in db.subjects)
                  _buildSubjectTile(context, t, db, ctrl, s, studio, edit, design),
              ],
            ),
          )
        else ...[
          for (final s in db.subjects)
            _buildSubjectTile(context, t, db, ctrl, s, studio, edit, design),
        ],
        if (!studio && db.archived.isNotEmpty)
          ExpansionTile(
            title: Text('已删除科目（${db.archived.length}）'),
            children: [
              for (final id in db.archived)
                ListTile(
                  title: Text(db.subject(id)!.name),
                  trailing: TextButton(
                    onPressed: () => ctrl.archiveSubject(id, false),
                    child: const Text('恢复'),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildSubjectTile(
    BuildContext context,
    ZuoyetieTokens t,
    HomeworkDb db,
    HomeworkController ctrl,
    SubjectConfig s,
    bool studio,
    void Function([SubjectConfig?]) edit,
    void Function(SubjectConfig, {List<SubjectConfig>? targets}) design,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: studio && _multiSelect && _selectedIds.contains(s.id)
            ? t.primaryContainer.withValues(alpha: 0.45)
            : t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 4,
          ),
          onTap: () {
            if (studio && _multiSelect) {
              setState(() {
                if (!_selectedIds.remove(s.id)) {
                  _selectedIds.add(s.id);
                }
              });
            } else if (studio) {
              design(s);
            } else {
              edit(s);
            }
          },
          leading: studio && _multiSelect
              ? Checkbox(
                  value: _selectedIds.contains(s.id),
                  onChanged: (_) => setState(() {
                    if (!_selectedIds.remove(s.id)) {
                      _selectedIds.add(s.id);
                    }
                  }),
                )
              : CircleAvatar(
                  backgroundColor: s
                      .accentForTheme(t.themeId)
                      .withValues(alpha: .12),
                  child: Icon(
                    s.icon,
                    color: t.subjectIconForeground(s.accentForTheme(t.themeId)),
                  ),
                ),
          title: Text(
            s.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            studio
                ? (db.styles.containsKey(s.id)
                      ? ((db.styles[s.id]?.stickers.length ?? 0) > 0
                            ? '自定义布局 · ${db.styles[s.id]!.stickers.length} 张贴纸'
                            : '自定义布局')
                      : db.cardBg.containsKey(s.id)
                      ? '主题背景'
                      : '默认卡片')
                : '${db.booksOf(s.id).length} 本作业本 · ${db.wordsOf(s.id).length} 个任务词',
          ),
          trailing: studio
              ? (_multiSelect
                    ? Icon(
                        s.icon,
                        color: s.accentForTheme(t.themeId),
                        size: 20,
                      )
                    : OutlinedButton(
                        onPressed: () => design(s),
                        child: const Text('设计卡片'),
                      ))
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => showZuoyetieDialog<void>(
                        context: context,
                        builder: (_) => BookSettings(subject: s),
                      ),
                      child: const Text('作业本设置'),
                    ),
                    IconButton(
                      tooltip: '修改科目',
                      onPressed: () => edit(s),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                    IconButton(
                      tooltip: '删除科目',
                      onPressed: db.subjects.length <= 1
                          ? null
                          : () async {
                              if (await confirmAction(
                                context,
                                '删除${s.name}？',
                                '将从选科入口移除，保留历史作业和设置。可从已删除科目中恢复。',
                                '删除',
                              )) {
                                await ctrl.archiveSubject(s.id, true);
                              }
                            },
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class SubjectForm extends ConsumerStatefulWidget {
  const SubjectForm({super.key, this.subject, this.onCreate, this.subjects});
  final ValueChanged<SubjectProfile>? onCreate;
  final List<SubjectConfig>? subjects;
  final SubjectConfig? subject;
  @override
  ConsumerState<SubjectForm> createState() => SubjectFormState();
}

class SubjectFormState extends ConsumerState<SubjectForm> {
  late final original = widget.subject == null
      ? SubjectProfile('custom-${IdGenerator.next()}', '', '', 10, 5)
      : SubjectProfile.of(widget.subject!);
  late int icon = original.iconIndex, color = original.colorIndex;
  late String name = original.name, short = original.shortName;
  String error = '';
  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return AlertDialog(
      title: Text(widget.subject == null ? '新增科目' : '修改科目'),
      scrollable: true,
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    autofocus: true,
                    maxLength: 12,
                    initialValue: name,
                    onChanged: (v) => name = v.trim(),
                    decoration: InputDecoration(
                      labelText: '科目名称',
                      errorText: error.isEmpty ? null : error,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 122,
                  child: TextFormField(
                    maxLength: 2,
                    initialValue: short,
                    onChanged: (v) => short = v.trim(),
                    decoration: const InputDecoration(labelText: '简称'),
                  ),
                ),
              ],
            ),
            const Text('科目图标'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < subjectIcons.length; i++)
                  IconButton.filledTonal(
                    isSelected: i == icon,
                    onPressed: () => setState(() => icon = i),
                    style: IconButton.styleFrom(
                      backgroundColor: i == icon
                          ? kSubjects[color].accentForTheme(t.themeId)
                          : t.surfaceContainer,
                      foregroundColor: i == icon ? t.surface : t.onSurface,
                    ),
                    icon: Icon(subjectIcons[i]),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('主题色'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                for (var i = 0; i < kSubjects.length; i++)
                  InkWell(
                    onTap: () => setState(() => color = i),
                    child: CircleAvatar(
                      radius: 17,
                      backgroundColor: kSubjects[i].accentForTheme(t.themeId),
                      child: i == color
                          ? Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: t.surface,
                            )
                          : null,
                    ),
                  ),
              ],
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
          onPressed: () async {
            final db = ref.read(homeworkControllerProvider).db;
            if (name.isEmpty ||
                (widget.subjects ?? db.allSubjects).any(
                  (s) => s.id != original.id && s.name == name,
                )) {
              setState(
                () => error = name.isEmpty ? '请输入科目名称' : '科目已存在，请检查已删除列表',
              );
              return;
            }
            final value = SubjectProfile(
              original.id,
              name,
              short.isEmpty ? name.characters.first : short,
              icon,
              color,
            );
            if (widget.onCreate != null) {
              widget.onCreate!(value);
            } else {
              await ref
                  .read(homeworkControllerProvider.notifier)
                  .saveProfile(value);
            }
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('保存科目'),
        ),
      ],
    );
  }
}

class BookSettings extends ConsumerWidget {
  const BookSettings({super.key, required this.subject});
  final SubjectConfig subject;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(homeworkControllerProvider).db;
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final id = subject.id;
    final books = db.booksOf(id).toList();
    final words = db.wordsOf(id).toList();
    final t = ZuoyetieTokens.of(context);

    Future<void> edit(bool isBook, [int? index]) async {
      final old = index == null
          ? null
          : isBook
          ? books[index]
          : BookEntry(name: words[index], kind: BookKind.page);
      final result = await showZuoyetieDialog<BookEntry>(
        context: context,
        builder: (_) => MaterialForm(
          book: isBook,
          old: old,
          names: [...words, ...books.map((b) => b.name)],
        ),
      );
      if (result == null) return;
      if (isBook) {
        if (index == null) {
          books.add(result);
        } else {
          books[index] = result;
        }
        await ctrl.setSubjectBooks(id, books);
      } else {
        if (index == null) {
          words.add(result.name);
        } else {
          words[index] = result.name;
        }
        await ctrl.setSubjectWords(id, words);
      }
    }

    Future<void> remove(bool book, int i) async {
      if (!await confirmAction(
        context,
        '删除「${book ? books[i].name : words[i]}」？',
        '只移除快捷选项，已有作业保持原样。',
        '删除',
      )) {
        return;
      }
      if (book) {
        await ctrl.setSubjectBooks(id, books..removeAt(i));
      } else {
        await ctrl.setSubjectWords(id, words..removeAt(i));
      }
    }

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650, maxHeight: 660),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${subject.name} · 作业本设置',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: '关闭',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('作业本'),
                      subtitle: const Text('设置默认录入方式，添加作业时仍可切换'),
                      trailing: FilledButton.tonalIcon(
                        onPressed: () => edit(true),
                        icon: const Icon(Icons.add),
                        label: const Text('新增作业本'),
                      ),
                    ),
                    for (var i = 0; i < books.length; i++)
                      Card(
                        child: ListTile(
                          onTap: () => edit(true, i),
                          leading: Icon(
                            books[i].kind == BookKind.manual
                                ? Icons.edit_note_rounded
                                : books[i].kind == BookKind.page
                                ? Icons.book_outlined
                                : Icons.school_outlined,
                            color: t.primary,
                          ),
                          title: Text(books[i].name),
                          subtitle: Text(
                            books[i].kind == BookKind.manual
                                ? '自己填写'
                                : books[i].kind == BookKind.page
                                ? '页码键盘'
                                : subject.hasCatalogAsset
                                ? '课时目录'
                                : '课时号键盘',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final delta in [-1, 1])
                                IconButton(
                                  tooltip: delta < 0 ? '上移' : '下移',
                                  onPressed:
                                      i + delta < 0 || i + delta >= books.length
                                      ? null
                                      : () {
                                          books.insert(
                                            i + delta,
                                            books.removeAt(i),
                                          );
                                          ctrl.setSubjectBooks(id, books);
                                        },
                                  icon: Icon(
                                    delta < 0
                                        ? Icons.arrow_upward_rounded
                                        : Icons.arrow_downward_rounded,
                                    size: 18,
                                  ),
                                ),
                              IconButton(
                                tooltip: '编辑作业本',
                                onPressed: () => edit(true, i),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                              ),
                              IconButton(
                                tooltip: '删除作业本',
                                onPressed: () => remove(true, i),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const Divider(height: 28),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('高频任务词'),
                      subtitle: const Text('点击任务词可修改名称'),
                      trailing: OutlinedButton.icon(
                        onPressed: () => edit(false),
                        icon: const Icon(Icons.add),
                        label: const Text('新增任务词'),
                      ),
                    ),
                    Wrap(
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < words.length; i++)
                          InputChip(
                            label: Text(words[i]),
                            onPressed: () => edit(false, i),
                            onDeleted: () => remove(false, i),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      if (await confirmAction(
                        context,
                        '恢复本科目默认值？',
                        '仅重置${subject.name}的作业本及高频任务词。',
                        '恢复',
                      )) {
                        await ctrl.resetMaterials(id);
                      }
                    },
                    child: const Text('恢复本科目默认值'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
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
}

class MaterialForm extends StatefulWidget {
  const MaterialForm({
    super.key,
    required this.old,
    required this.names,
    required this.book,
  });
  final BookEntry? old;
  final List<String> names;
  final bool book;
  @override
  State<MaterialForm> createState() => MaterialFormState();
}

class MaterialFormState extends State<MaterialForm> {
  late String name = widget.old?.name ?? '';
  late BookKind kind = widget.old?.kind ?? BookKind.page;
  String? error;
  @override
  Widget build(BuildContext context) {
    final what = widget.book ? '作业本' : '任务词';
    return AlertDialog(
      title: Text('${widget.old == null ? '新增' : '修改'}$what'),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              autofocus: true,
              initialValue: name,
              maxLength: 28,
              onChanged: (v) => name = v.trim(),
              decoration: InputDecoration(
                labelText: '$what名称',
                errorText: error,
              ),
            ),
            if (widget.book)
              SegmentedButton<BookKind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: BookKind.page, label: Text('页码')),
                  ButtonSegment(value: BookKind.lesson, label: Text('课时')),
                  ButtonSegment(value: BookKind.manual, label: Text('自己填写')),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setState(() => kind = s.first),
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
          onPressed: () {
            if (name.isEmpty ||
                name != widget.old?.name && widget.names.contains(name)) {
              setState(() => error = name.isEmpty ? '请输入名称' : '已存在同名选项');
              return;
            }
            Navigator.pop(
              context,
              BookEntry(
                id: widget.old?.id ?? IdGenerator.next(),
                name: name,
                kind: kind,
              ),
            );
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
