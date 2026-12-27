import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/device_usage.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import '../../../domain/entities/textbook_catalog.dart';
import '../../common/voice_text_field.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';
import '../plugins/plugin_extension_host.dart';
import 'subject_settings.dart';

enum _Step2Mode { page, lesson, chineseRecite, englishRecite, correct, generic }

/// A touch-first book picker and assignment composer.
class HomeworkEditorDialog extends ConsumerStatefulWidget {
  const HomeworkEditorDialog({
    super.key,
    required this.subjectId,
    required this.onBackToRing,
    this.initialEditItem,
  });

  final String subjectId;
  final VoidCallback onBackToRing;
  final HomeworkItem? initialEditItem;

  @override
  ConsumerState<HomeworkEditorDialog> createState() =>
      _HomeworkEditorDialogState();
}

class _HomeworkEditorDialogState extends ConsumerState<HomeworkEditorDialog> {
  // Tabs: 0 = Quick, 1 = Custom
  int _tabIndex = 0;
  // Quick step: 1 = pick book/word, 2 = fill detail
  int _quickStep = 1;
  bool _expandAllPoems = false;
  bool _showMoreDue = false;
  bool _showQuestionBuilder = false;

  // Editing target
  HomeworkItem? _editing;

  // Quick wizard state
  String _pickedBook = '';
  _Step2Mode _mode = _Step2Mode.page;
  bool _usePagePrefix = true;
  String _detailText = '';
  String _lessonTitle = '';
  String _selectedChapter = '全部章节';
  String _lessonSearch = '';
  String _comboGroupA = '';
  String _comboGroupB = '';

  // Extended due & multi-clause note builder
  String _dueDay = '不设';
  String _duePeriod = '不限';
  String _clauseType = AppConstants.noteClauseTypes.first.label;
  int _questionPage = 0; // 0..2 (1-40, 41-80, 81-120)
  final Set<int> _selectedNumbers = <int>{};

  // Text controllers
  final TextEditingController _lessonSearchCtrl = TextEditingController();
  final TextEditingController _dueCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  final TextEditingController _customTitleCtrl = TextEditingController();
  final TextEditingController _customBodyCtrl = TextEditingController();
  final TextEditingController _customNoteCtrl = TextEditingController();

  TextbookCatalog? _catalog;

  SubjectConfig get _subject =>
      ref.read(homeworkControllerProvider).db.subject(widget.subjectId)!;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCatalog());
    if (widget.initialEditItem != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _beginEdit(widget.initialEditItem!);
      });
    }
  }

  Future<void> _loadCatalog() async {
    final cat = await ref
        .read(textbookRepositoryProvider)
        .loadForSubject(widget.subjectId);
    if (mounted) setState(() => _catalog = cat);
  }

  @override
  void dispose() {
    _manualText.dispose();
    _lessonSearchCtrl.dispose();
    _dueCtrl.dispose();
    _noteCtrl.dispose();
    _customTitleCtrl.dispose();
    _customBodyCtrl.dispose();
    _customNoteCtrl.dispose();
    super.dispose();
  }

  _Step2Mode _detectMode(String bookName, BookKind? explicitKind) {
    if (explicitKind == BookKind.page || explicitKind == BookKind.manual) {
      return _Step2Mode.page;
    }
    if (explicitKind == BookKind.lesson || bookName.contains('导学案')) {
      return _Step2Mode.lesson;
    }
    if (widget.subjectId == 'chinese' &&
        RegExp(r'背|默|背诵|默写|翻译|预习|复习|评析').hasMatch(bookName)) {
      return _Step2Mode.chineseRecite;
    }
    if (widget.subjectId == 'english' &&
        RegExp(r'背诵|听写|默写|朗读').hasMatch(bookName)) {
      return _Step2Mode.englishRecite;
    }
    if (RegExp(r'订正|错题').hasMatch(bookName)) {
      return _Step2Mode.correct;
    }

    final words = ref
        .read(homeworkControllerProvider)
        .db
        .wordsOf(widget.subjectId);
    if (words.contains(bookName)) return _Step2Mode.generic;
    return _Step2Mode.page;
  }

  void _pickBookOrWord(String name, {BookKind? kind, HomeworkItem? prefill}) {
    final matched = ref
        .read(homeworkControllerProvider)
        .db
        .booksOf(widget.subjectId)
        .where((b) => b.name == name)
        .firstOrNull;
    final mode = _detectMode(name, kind ?? matched?.kind);
    setState(() {
      _pickedBook = name;
      _mode = mode;
      _free = prefill?.manual ?? ((kind ?? matched?.kind) == BookKind.manual);
      _catalogSelected =
          !_free &&
          (prefill == null
              ? mode == _Step2Mode.lesson
              : prefill.lessonTitle.isNotEmpty);
      _savedDigits = '';
      _savedLesson = '';
      _savedTitle = '';
      _manualText.text = _free ? prefill?.detail ?? '' : '';

      _quickStep = 2;
      _usePagePrefix = prefill != null && prefill.detail.isNotEmpty
          ? prefill.detail.startsWith('P')
          : mode != _Step2Mode.lesson &&
                !DetailParser.preferSerialPrefix(widget.subjectId, name);
      _detailText = prefill?.detail ?? '';
      _lessonTitle = prefill?.lessonTitle ?? '';
      _comboGroupA = '';
      _comboGroupB = '';
      _dueCtrl.text = prefill?.due ?? '';
      _noteCtrl.text = prefill?.note ?? '';
      _showQuestionBuilder = false;
      _showMoreDue = false;
      _dueDay = '不设';
      _duePeriod = '不限';
      _selectedChapter = '全部章节';
      _lessonSearch = '';
      _lessonSearchCtrl.clear();
      _questionPage = 0;
      _selectedNumbers.clear();
    });
  }

  void _beginEdit(HomeworkItem item) {
    final db = ref.read(homeworkControllerProvider).db;
    final matchedBook = db
        .booksOf(widget.subjectId)
        .where((b) => b.name == item.book)
        .firstOrNull;
    setState(() {
      _editing = item;
      _tabIndex = 0;
    });
    _pickBookOrWord(item.book, kind: matchedBook?.kind, prefill: item);
  }

  void _cancelEdit() {
    setState(() {
      _editing = null;
      _tabIndex = 0;
      _quickStep = 1;
      _pickedBook = '';
      _detailText = '';
      _lessonTitle = '';
      _dueCtrl.clear();
      _noteCtrl.clear();
      _customTitleCtrl.clear();
      _customBodyCtrl.clear();
      _customNoteCtrl.clear();
    });
  }

  bool _saving = false;
  Future<void> _submit({bool again = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _persist(again);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _persist(bool again) async {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    late final String book;
    late final String detail;
    late final String due;
    late final String note;
    var lessonTitle = '';

    if (_tabIndex == 1) {
      book = _customTitleCtrl.text.trim();
      detail = _customBodyCtrl.text.trim();
      due = _dueCtrl.text.trim();
      note = _customNoteCtrl.text.trim();
      if (_customBodyCtrl.text.trim() == _detailText.trim()) {
        lessonTitle = _lessonTitle;
      }
    } else {
      if (_quickStep == 1 || _pickedBook.trim().isEmpty) {
        showZuoyetieSnackBar(context, '请先选择一本作业本或任务');
        return;
      }
      book = _pickedBook.trim();
      detail = _detailText.trim();
      due = _dueCtrl.text.trim();
      note = _noteCtrl.text.trim();
      lessonTitle = _lessonTitle.trim();
    }

    if (book.isEmpty) {
      showZuoyetieSnackBar(context, '请填写作业名称');
      return;
    }

    final manual = _tabIndex == 1 || _free;
    final hwState = ref.read(homeworkControllerProvider);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    final editing = _editing;
    final isEdit = editing != null;
    final beforeDecision = await pluginCtrl.runBeforeHook(
      event: isEdit ? 'homework.beforeUpdate' : 'homework.beforeAdd',
      payload: <String, dynamic>{
        'subjectId': widget.subjectId,
        'subjectName': _subject.name,
        'book': book,
        'detail': detail,
        'due': due,
        'note': note,
        'lessonTitle': lessonTitle,
        'manual': manual,
        if (_editing != null) 'itemId': _editing!.id,
      },
      db: hwState.db,
      activeDate: hwState.activeDate,
    );
    if (!mounted) return;
    if (!beforeDecision.allow) {
      await showPluginHookRejectionDialog(context, beforeDecision);
      return;
    }
    if (!identical(editing, _editing) || ctrl.readOnly) return;
    String field(String key, String fallback) {
      final value = beforeDecision.modified[key];
      return value is String ? value.trim() : fallback;
    }
    final changedBook = field('book', book);
    final finalBook = changedBook.isEmpty ? book : changedBook;
    final finalDetail = field('detail', detail);
    final finalDue = field('due', due);
    final finalNote = field('note', note);
    final finalLesson = field('lessonTitle', lessonTitle);

    if (editing != null) {
      await ctrl.updateHomework(
        dateKey: hwState.activeDate,
        subjectId: widget.subjectId,
        updated: editing.copyWith(
          book: finalBook,
          detail: finalDetail,
          due: finalDue,
          note: finalNote,
          lessonTitle: finalLesson,
          manual: manual,
        ),
      );
    } else {
      await ctrl.addHomework(
        dateKey: hwState.activeDate,
        subjectId: widget.subjectId,
        book: finalBook,
        detail: finalDetail,
        due: finalDue,
        note: finalNote,
        lessonTitle: finalLesson,
        manual: manual,
      );
    }
    if (!mounted) return;
    final afterState = ref.read(homeworkControllerProvider);
    unawaited(
      pluginCtrl.emitAfterHook(
        event: isEdit ? 'homework.afterUpdate' : 'homework.afterAdd',
        payload: <String, dynamic>{
          'subjectId': widget.subjectId,
          'book': finalBook,
          'detail': finalDetail,
          'due': finalDue,
          'note': finalNote,
          'lessonTitle': finalLesson,
          'manual': manual,
          if (editing != null) 'itemId': editing.id,
        },
        db: afterState.db,
        activeDate: hwState.activeDate,
      ),
    );
    if (!mounted) return;
    if (_editing == null) {
      ref
          .read(deviceUsageProvider)
          .record(
            manual
                ? UsageEvent.manual
                : !_usesBooks
                ? UsageEvent.quick
                : _inCatalog
                ? UsageEvent.lesson
                : UsageEvent.keypad,
          );
    }
    if (again || (!isEdit && afterState.db.prefs.keepEditorOpenAfterAdd)) {
      _cancelEdit();
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _deleteItem(HomeworkItem item, String date) async {
    if (!await confirmAction(context, '删除这条作业？', '${item.book} ${item.detail}', '删除') || !mounted) return;
    final plugins = ref.read(pluginControllerProvider.notifier);
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final payload = {'subjectId': widget.subjectId, 'itemId': item.id, ...item.toJson()};
    final decision = await plugins.runBeforeHook(event: 'homework.beforeDelete',
      payload: payload, db: ref.read(homeworkControllerProvider).db, activeDate: date);
    if (!mounted || ctrl.readOnly) return;
    if (!decision.allow) {
      await showPluginHookRejectionDialog(context, decision);
      return;
    }
    await ctrl.deleteHomework(subjectId: widget.subjectId, itemId: item.id, dateKey: date);
    if (!mounted) return;
    unawaited(plugins.emitAfterHook(event: 'homework.afterDelete', payload: payload,
        db: ref.read(homeworkControllerProvider).db, activeDate: date));
    if (_editing?.id == item.id) _cancelEdit();
  }

  void _openCustom() {
    setState(() {
      if (_quickStep == 2) {
        _customTitleCtrl.text = _pickedBook;
        _customBodyCtrl.text = _detailText;
        _customNoteCtrl.text = _noteCtrl.text;
      } else {
        _customTitleCtrl.clear();
        _customBodyCtrl.clear();
        _customNoteCtrl.clear();
        _dueCtrl.clear();
        _lessonTitle = '';
      }
      _tabIndex = 1;
    });
  }

  Future<void> _showAdded(ZuoyetieTokens t, Color accent) async {
    final picked = await showZuoyetieDialog<HomeworkItem>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final hw = ref.watch(homeworkControllerProvider);
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 500),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                  Expanded(
                    child: _buildRightPane(
                      todayItems: hw.db.itemsFor(
                        hw.activeDate,
                        widget.subjectId,
                      ),
                      t: t,
                      accent: accent,
                      onPick: (item) => Navigator.pop(ctx, item),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || picked == null) return;
    _beginEdit(picked);
  }

  final _manualText = TextEditingController();
  bool _free = false;
  bool _catalogSelected = false;
  String _savedDigits = '';
  String _savedLesson = '';
  String _savedTitle = '';
  bool get _usesBooks => _mode == _Step2Mode.lesson || _mode == _Step2Mode.page;
  bool get _inCatalog =>
      !_free && _catalogSelected && (_catalog?.lessons.isNotEmpty ?? false);
  String get _inputKind => _free
      ? 'manual'
      : _inCatalog
      ? 'lesson'
      : _usePagePrefix
      ? 'page'
      : 'number';

  void _switchEntry(String next) {
    if (next == _inputKind) return;
    setState(() {
      if (_inCatalog) {
        _savedLesson = _detailText;
        _savedTitle = _lessonTitle;
      } else if (!_free) {
        _savedDigits = _detailText;
      }
      _free = next == 'manual';
      _catalogSelected = next == 'lesson';
      _lessonTitle = '';
      if (_free) {
        _detailText = _manualText.text;
      } else if (_catalogSelected) {
        _detailText = _savedLesson;
        _lessonTitle = _savedTitle;
      } else {
        _usePagePrefix = next == 'page';
        _detailText = _savedDigits;
        if (_usePagePrefix && RegExp(r'^\d').hasMatch(_detailText)) {
          _detailText = 'P$_detailText';
        } else if (!_usePagePrefix && RegExp(r'^P\d').hasMatch(_detailText)) {
          _detailText = _detailText.substring(1);
        }
      }
    });
  }

  Widget _modeSwitch(Color accent) {
    final hasLessons =
        _mode == _Step2Mode.lesson && (_catalog?.lessons.isNotEmpty ?? false);
    final next = switch (_inputKind) {
      'page' || 'lesson' => 'number',
      'number' => 'manual',
      _ => hasLessons ? 'lesson' : 'page',
    };
    const labels = {
      'page': '页码',
      'number': '序号',
      'lesson': '课时目录',
      'manual': '自己填写',
    };
    return TextButton(
      key: const ValueKey('entry-switch'),
      style: TextButton.styleFrom(
        foregroundColor: accent,
        minimumSize: const Size(68, 48),
        padding: const EdgeInsets.symmetric(horizontal: 6),
      ),
      onPressed: () => _switchEntry(next),
      child: Tooltip(
        message: '切换到${labels[next]}',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              labels[_inputKind]!,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 7),
            const Icon(Icons.swap_horiz_rounded, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _modeHeader(Color accent, Widget content) {
    final compact = MediaQuery.sizeOf(context).height < 700;
    return Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .075),
        borderRadius: BorderRadius.circular(18),
      ),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 6 : 12),
      child: Row(
        children: [
          _modeSwitch(accent),
          SizedBox(
            height: 24,
            child: VerticalDivider(
              width: 24,
              color: accent.withValues(alpha: .18),
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hw = ref.watch(homeworkControllerProvider);
    final db = hw.db;
    final t = ZuoyetieTokens.of(context);
    final accent = t.accent(_subject);
    final archived = db.archived.contains(widget.subjectId);
    final items = db.itemsFor(hw.activeDate, widget.subjectId);
    final choosing = _quickStep == 1 && _tabIndex == 0;
    final custom = _tabIndex == 1;
    final editing = _editing != null;
    final heading = custom
        ? (editing ? '编辑作业' : '自定义作业')
        : choosing
        ? _subject.name
        : _pickedBook;
    final screenSize = MediaQuery.sizeOf(context);
    final short = screenSize.height < 700;
    final showSplitRight = screenSize.width >= 860 && (!archived || editing);
    final rightWidth = screenSize.width >= 1120 ? 336.0 : 276.0;
    final leftWidth = custom
        ? (screenSize.width >= 1120 ? 640.0 : 540.0)
        : (screenSize.width >= 1120 ? 580.0 : 520.0);
    final splitHeight = short
        ? (screenSize.height - 32).clamp(460.0, 560.0)
        : (custom ? 660.0 : 610.0);
    final dialogShadowColor = Colors.black.withValues(
      alpha: t.isDark ? 0.34 : 0.10,
    );
    final dialogRadius = t.pack.number('chrome', 'dialogRadius', 28);
    final dialogShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(dialogRadius),
      side: BorderSide(
        color: t.outlineVariant.withValues(alpha: t.isDark ? 0.65 : 0.8),
      ),
    );
    final label = editing
        ? '保存修改'
        : hw.isViewingToday
        ? '添加到今天'
        : '添加到 ${hw.activeDate.substring(5)}';
    void back() {
      if (custom && _quickStep == 2) {
        setState(() => _tabIndex = 0);
      } else if (choosing) {
        Navigator.pop(context);
        widget.onBackToRing();
      } else {
        setState(() {
          _tabIndex = 0;
          _quickStep = 1;
          _editing = null;
        });
      }
    }

    final leftBody = archived && !editing
        ? _buildRightPane(
            todayItems: items,
            t: t,
            accent: accent,
            onPick: _beginEdit,
          )
        : custom
        ? _buildCustomTab(t)
        : choosing
        ? _buildStep1(db, hw.activeDate, t, accent)
        : SingleChildScrollView(
            key: const ValueKey('details'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_inCatalog || _free) ...[
                  _modeHeader(
                    accent,
                    Text(
                      _free
                          ? '填写作业内容'
                          : _detailText.isEmpty
                          ? '请选择课时'
                          : '$_detailText  $_lessonTitle',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, color: t.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 15),
                ],
                if (!_usesBooks && !_free && _detailText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _detailText,
                      style: TextStyle(
                        fontSize: 18,
                        color: accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (_free)
                  VoiceTextField(
                    key: const ValueKey('manual-detail'),
                    controller: _manualText,
                    maxLines: 4,
                    labelText: '作业内容',
                    hintText: '例如：完成单元复习，订正错题',
                    onChanged: (value) {
                      _detailText = value;
                    },
                  )
                else if (_inCatalog)
                  _buildModeBLessonCatalog(db, hw.activeDate, t, accent)
                else if (_usesBooks)
                  _buildModeAPageKeypad(db, hw.activeDate, t, accent)
                else
                  _buildModeCSmartCombo(db, t, accent),
              ],
            ),
          );

    final leftCard = Material(
      color: t.surfaceContainerHigh,
      elevation: 2,
      shadowColor: dialogShadowColor,
      surfaceTintColor: Colors.transparent,
      shape: dialogShape,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: showSplitRight ? leftWidth : (custom ? 730 : 620),
          maxHeight: showSplitRight ? splitHeight : (custom ? 730 : 660),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            short ? 12 : 20,
            22,
            short ? 12 : 20,
          ),
          child: Column(
            mainAxisSize: showSplitRight ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: choosing ? '换个科目' : '返回',
                    onPressed: back,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(_subject.icon, color: accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          heading,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          [
                            if (!choosing) _subject.name,
                            if (editing) '编辑中',
                            ZuoyetieDateUtils.formatDisplay(hw.activeDate),
                          ].join('  ·  '),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!showSplitRight && choosing && items.isNotEmpty && !archived)
                    TextButton(
                      onPressed: () => _showAdded(t, accent),
                      child: Text('已添加 ${items.length}'),
                    ),
                  if (!choosing && !custom && (!archived || editing))
                    TextButton.icon(
                      key: const ValueKey('header-custom-entry'),
                      onPressed: _openCustom,
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('自定义填写'),
                    ),
                  PopupMenuButton<String>(
                    tooltip: '更多操作',
                    icon: const Icon(Icons.more_horiz_rounded),
                    itemBuilder: (_) => [
                      if (!choosing && !editing && !archived)
                        const PopupMenuItem(
                          value: 'again',
                          child: Text('保存并继续'),
                        ),
                      if (editing)
                        const PopupMenuItem(
                          value: 'cancel',
                          child: Text('取消编辑'),
                        ),
                      if (!showSplitRight && !choosing && items.isNotEmpty)
                        const PopupMenuItem(
                          value: 'added',
                          child: Text('查看已添加'),
                        ),
                      if (!archived)
                        const PopupMenuItem(
                          value: 'settings',
                          child: Text('作业本设置'),
                        ),
                      const PopupMenuItem(value: 'switch', child: Text('换个科目')),
                    ],
                    onSelected: (v) {
                      switch (v) {
                        case 'again':
                          _submit(again: true);
                        case 'cancel':
                          _cancelEdit();
                        case 'added':
                          _showAdded(t, accent);
                        case 'settings':
                          showZuoyetieDialog<void>(
                            context: context,
                            builder: (_) => BookSettings(subject: _subject),
                          );
                        case 'switch':
                          Navigator.pop(context);
                          widget.onBackToRing();
                      }
                    },
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              SizedBox(height: short ? 12 : 20),
              PluginSlotHost(
                slot: 'editor.top',
                slotVars: <String, String>{
                  'subjectId': widget.subjectId,
                  'subjectName': _subject.name,
                },
                padding: const EdgeInsets.only(bottom: 10),
              ),
              if (showSplitRight)
                Expanded(child: leftBody)
              else
                Flexible(child: leftBody),
              if (!choosing) ...[
                PluginOverrideHost(
                  target: 'homeworkEditorExtra',
                  slotVars: <String, String>{
                    'subjectId': widget.subjectId,
                    'subjectName': _subject.name,
                    'book': _pickedBook,
                  },
                  fallback: PluginSlotHost(
                    slot: 'editor.footer',
                    slotVars: <String, String>{
                      'subjectId': widget.subjectId,
                      'subjectName': _subject.name,
                    },
                    padding: const EdgeInsets.only(top: 8),
                  ),
                ),
                SizedBox(height: short ? 12 : 18),
                Row(
                  children: [
                    if (!custom) ...[
                      Flexible(
                        child: _optionButton(
                          0,
                          _dueCtrl.text,
                          '截止时间',
                          Icons.schedule_rounded,
                          t,
                          accent,
                        ),
                      ),
                      Flexible(
                        child: _optionButton(
                          1,
                          _noteCtrl.text,
                          '备注与题号',
                          Icons.edit_note_rounded,
                          t,
                          accent,
                        ),
                      ),
                    ] else
                      const Spacer(),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: !_saving && (!archived || editing)
                          ? _submit
                          : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(136, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (!showSplitRight) {
      return Dialog(
        insetPadding: const EdgeInsets.all(14),
        backgroundColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        clipBehavior: Clip.none,
        child: leftCard,
      );
    }

    final rightWindow = Material(
      key: const ValueKey('added-homework-window'),
      color: t.surfaceContainerHigh,
      elevation: 2,
      shadowColor: dialogShadowColor,
      surfaceTintColor: Colors.transparent,
      shape: dialogShape,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: rightWidth,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            short ? 14 : 20,
            18,
            short ? 14 : 20,
          ),
          child: _buildRightPane(
            todayItems: items,
            t: t,
            accent: accent,
            onPick: _beginEdit,
            standaloneWindow: true,
          ),
        ),
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(side: BorderSide.none),
      clipBehavior: Clip.none,
      child: SizedBox(
        height: splitHeight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(width: leftWidth, child: leftCard),
            const SizedBox(width: 24),
            rightWindow,
          ],
        ),
      ),
    );
  }

  Widget _optionButton(
    int choice,
    String value,
    String hint,
    IconData icon,
    ZuoyetieTokens t,
    Color accent,
  ) => TextButton(
    onPressed: () => _showExtra(choice, t, accent),
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 48),
      foregroundColor: value.isEmpty ? t.onSurfaceVariant : accent,
    ),
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            value.isEmpty ? hint : value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );

  Widget _buildStep1(
    HomeworkDb db,
    String activeDate,
    ZuoyetieTokens t,
    Color accent,
  ) {
    final books = _sortedBooksWithHistory(db, activeDate);
    final carry = _findCarryOverItems(db, activeDate);
    final ai =
        db.aiPick[activeDate]?[widget.subjectId]?.names ?? const <String>[];
    final words = [...db.wordsOf(widget.subjectId)];
    if (ZuoyetieDateUtils.isWeekendSoon()) {
      int rank(String word) => RegExp(r'周练|周末作业|试卷').hasMatch(word) ? 0 : 1;
      words.sort((a, b) => rank(a).compareTo(rank(b)));
    }
    final bookNames = books.map((b) => b.entry.name).toSet();
    final tasks = {
      ...ai,
      ...words,
    }.where((w) => !bookNames.contains(w)).toList();
    final shown = books.take(4);
    Widget bookLine(_ScoredBook b, {BuildContext? dialog}) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minTileHeight: 62,
      leading: Icon(
        b.entry.kind == BookKind.manual
            ? Icons.edit_note_rounded
            : b.entry.kind == BookKind.lesson
            ? Icons.library_books_outlined
            : Icons.menu_book_rounded,
        size: 22,
        color: accent,
      ),
      title: Text(
        b.entry.name,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ai.contains(b.entry.name))
            Text('推荐', style: TextStyle(color: accent))
          else if (b.lastDetail.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                '上次 ${b.lastDetail}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: t.onSurfaceVariant),
              ),
            ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: t.outline),
        ],
      ),
      onTap: () {
        if (dialog != null) Navigator.pop(dialog);
        _pickBookOrWord(b.entry.name, kind: b.entry.kind);
      },
    );
    void openLibrary() => showZuoyetieDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '全部作业',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (carry.isNotEmpty) ...[
                        const Text('沿用上次'),
                        for (final item in carry)
                          ListTile(
                            leading: const Icon(Icons.history_rounded),
                            title: Text('${item.book}  ${item.detail}'),
                            onTap: () {
                              Navigator.pop(ctx);
                              _pickBookOrWord(item.book, prefill: item);
                            },
                          ),
                        const Divider(),
                      ],
                      for (final b in books) bookLine(b, dialog: ctx),
                      if (tasks.isNotEmpty) ...[
                        const Divider(),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final word in tasks)
                              ActionChip(
                                label: Text(word),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _pickBookOrWord(word);
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return SingleChildScrollView(
      key: const ValueKey('books'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                books.isEmpty ? '选择任务' : '选择作业本',
                style: TextStyle(
                  color: t.onSurfaceVariant,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (books.length > 4 || tasks.length > 4 || carry.isNotEmpty)
                TextButton(onPressed: openLibrary, child: const Text('查看全部 ›')),
            ],
          ),
          if (books.isNotEmpty)
            Material(
              color: t.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final b in shown) ...[
                    bookLine(b),
                    if (b != shown.last)
                      const Divider(height: 1, indent: 52, endIndent: 18),
                  ],
                ],
              ),
            ),
          if (tasks.isNotEmpty) ...[
            if (books.isNotEmpty) const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final word in tasks.take(4))
                  TextButton(
                    onPressed: () => _pickBookOrWord(word),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(82, 48),
                      backgroundColor: accent.withValues(alpha: .075),
                      foregroundColor: accent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      word,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (tasks.isEmpty && books.isEmpty)
            FilledButton.tonalIcon(
              onPressed: () => showZuoyetieDialog<void>(
                context: context,
                builder: (_) => BookSettings(subject: _subject),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text('作业本设置'),
            ),
          const SizedBox(height: 16),
          Material(
            key: const ValueKey('custom-homework-entry'),
            color: accent.withValues(alpha: t.isDark ? 0.14 : 0.08),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: accent.withValues(alpha: t.isDark ? 0.34 : 0.24),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.edit_note_rounded,
                  size: 22,
                  color: accent,
                ),
              ),
              title: Text(
                '自定义填写作业',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: t.onSurface,
                ),
              ),
              subtitle: Text(
                '自由输入作业名称、内容、截止时间与备注',
                style: TextStyle(
                  fontSize: 13,
                  color: t.onSurfaceVariant,
                ),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: accent),
              onTap: _openCustom,
            ),
          ),
        ],
      ),
    );
  }

  // Mode A: Page / Serial Keypad
  Widget _buildModeAPageKeypad(
    HomeworkDb db,
    String activeDate,
    ZuoyetieTokens t,
    Color accent,
  ) {
    final lastDetail = _findLastDetailForBook(db, activeDate, _pickedBook);
    final suggestions = DetailParser.buildNextSuggestions(lastDetail);
    final recents =
        (db.recentPages['${widget.subjectId}/$_pickedBook'] ?? const <String>[])
            .take(5)
            .toList();

    void appendKey(String token) {
      setState(() {
        _lessonTitle = '';
        if (token == 'CLEAR') {
          _detailText = '';
          return;
        }
        if (token == 'BKSP') {
          if (_detailText.isNotEmpty) {
            _detailText = _detailText.characters.skipLast(1).toString();
            if (_detailText == 'P') _detailText = '';
          }
          return;
        }
        if (_detailText.length >= AppConstants.maxDetailLength) return;
        if (_detailText.isEmpty &&
            _usePagePrefix &&
            RegExp(r'^\d$').hasMatch(token)) {
          _detailText = 'P$token';
        } else {
          _detailText = '$_detailText$token';
        }
      });
    }

    final compact = MediaQuery.sizeOf(context).height < 700;
    final top = suggestions.firstOrNull;
    final detail = _detailText;
    void choose(String text) => setState(() {
      _detailText = text;
      _lessonTitle = '';
      _usePagePrefix = text.startsWith('P');
    });

    void more() => showZuoyetieDialog<void>(
      context: context,
      builder: (ctx) {
        Widget option(String label, VoidCallback apply) => FilledButton.tonal(
          onPressed: () {
            Navigator.pop(ctx);
            apply();
          },
          style: FilledButton.styleFrom(minimumSize: const Size(78, 48)),
          child: Text(label),
        );
        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '快捷内容',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final mod in AppConstants.pageModifiers)
                        option(
                          mod,
                          () => appendKey(detail.isEmpty ? mod : ' $mod'),
                        ),
                      option('顿号 、', () => appendKey('、')),
                      option('小数点 .', () => appendKey('.')),
                      option('清空', () => appendKey('CLEAR')),
                    ],
                  ),
                  if (suggestions.isNotEmpty || recents.isNotEmpty) ...[
                    const Divider(height: 32),
                    const Text('最近与推荐'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final s in suggestions)
                          option(s.label, () => choose(s.value)),
                        for (final r in recents) option(r, () => choose(r)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
    Widget padKey(String token) {
      final isBack = token == 'BKSP';
      final isSymbol = isBack || token == '-' || token == '.';
      return Expanded(
        child: InkWell(
          onTap: () => appendKey(token),
          onLongPress: isBack ? () => appendKey('CLEAR') : null,
          borderRadius: BorderRadius.circular(14),
          child: Center(
            child: isBack
                ? Tooltip(
                    message: '退格，长按清空',
                    child: Icon(Icons.backspace_outlined, color: accent),
                  )
                : Text(
                    token,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: isSymbol ? accent : t.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
          ),
        ),
      );
    }

    final rows = [
      ['1', '2', '3', 'BKSP'],
      ['4', '5', '6', '-'],
      ['7', '8', '9', '.'],
      ['、', '0', 'more'],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _modeHeader(
          accent,
          Row(
            children: [
              Expanded(
                child: Text(
                  detail.isEmpty ? (_usePagePrefix ? '点选页码' : '点选序号') : detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: detail.isEmpty ? 18 : 24,
                    color: detail.isEmpty ? t.onSurfaceVariant : t.onSurface,
                    fontWeight: detail.isEmpty
                        ? FontWeight.w400
                        : FontWeight.bold,
                  ),
                ),
              ),
              if (top != null && detail.isEmpty)
                TextButton(
                  onPressed: () => choose(top.value),
                  style: TextButton.styleFrom(foregroundColor: accent),
                  child: Text(top.label),
                ),
            ],
          ),
        ),
        SizedBox(height: compact ? 10 : 16),
        Material(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final row in rows) ...[
                SizedBox(
                  height: compact ? 56 : 68,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final k in row)
                        if (k == 'more')
                          Expanded(
                            flex: 2,
                            child: InkWell(
                              onTap: more,
                              child: Center(
                                child: Text(
                                  '快捷内容  ···',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          padKey(k),
                    ],
                  ),
                ),
                if (row != rows.last)
                  Divider(
                    height: 1,
                    indent: 18,
                    endIndent: 18,
                    color: t.outlineVariant.withValues(alpha: .55),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModeBLessonCatalog(
    HomeworkDb db,
    String activeDate,
    ZuoyetieTokens t,
    Color accent,
  ) {
    final cat = _catalog;
    final lastItem = _findLastItemForBook(db, activeDate, _pickedBook);
    final lastIdx =
        cat?.findLessonIndex(
          detail: lastItem?.detail,
          lessonTitle: lastItem?.lessonTitle,
        ) ??
        -1;
    final nextIdx =
        (cat != null && lastIdx >= 0 && lastIdx + 1 < cat.lessons.length)
        ? lastIdx + 1
        : -1;

    final chapters = <String>['全部章节', ...?cat?.chapters];
    final filtered = (cat?.lessons ?? const <LessonEntry>[]).where((l) {
      if (_selectedChapter != '全部章节' && l.chapter != _selectedChapter) {
        return false;
      }
      if (_lessonSearch.trim().isNotEmpty) {
        final q = _lessonSearch.trim().toLowerCase();
        return l.no.toLowerCase().contains(q) ||
            l.title.toLowerCase().contains(q) ||
            l.chapter.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_subject.hideLessonTitleNotice)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: t.tertiaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '由于特殊原因，暂不提供具体课程名称',
              style: TextStyle(fontSize: 13, color: t.onTertiaryContainer),
            ),
          ),

        // Chapter picker with optional search.
        Row(
          children: <Widget>[
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: chapters.contains(_selectedChapter)
                    ? _selectedChapter
                    : '全部章节',
                items: chapters
                    .map(
                      (c) => DropdownMenuItem<String>(
                        value: c,
                        child: Text(c, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedChapter = v);
                },
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              tooltip: _lessonSearch.isEmpty ? '搜索课时' : '清除搜索',
              icon: Icon(
                _lessonSearch.isEmpty
                    ? Icons.search_rounded
                    : Icons.close_rounded,
              ),
              onPressed: () async {
                if (_lessonSearch.isNotEmpty) {
                  setState(() {
                    _lessonSearch = '';
                    _lessonSearchCtrl.clear();
                  });
                  return;
                }
                _lessonSearchCtrl.clear();
                final query = await showZuoyetieDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('搜索课时'),
                    content: VoiceTextField(
                      controller: _lessonSearchCtrl,
                      hintText: '课时号或篇目',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: () =>
                            Navigator.pop(ctx, _lessonSearchCtrl.text.trim()),
                        child: const Text('搜索'),
                      ),
                    ],
                  ),
                );
                if (query != null && mounted) {
                  setState(() => _lessonSearch = query);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Lesson list
        SizedBox(
          height: 220,
          child: Material(
            color: t.surfaceContainerLow,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: t.outlineVariant),
            ),
            child: filtered.isEmpty
              ? Center(
                  child: Text(
                    '无匹配课时，可切换到点选课时号',
                    style: TextStyle(color: t.onSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final l = filtered[i];
                    final origIdx = cat?.lessons.indexOf(l) ?? -1;
                    final isLast = origIdx >= 0 && origIdx == lastIdx;
                    final isNext = origIdx >= 0 && origIdx == nextIdx;
                    final selected =
                        _detailText == l.no && _lessonTitle == l.title;

                    return ListTile(
                      dense: true,
                      selected: selected,
                      selectedTileColor: accent.withValues(alpha: 0.14),
                      title: Row(
                        children: <Widget>[
                          Text(
                            l.no,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          if (l.title.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ] else
                            const Spacer(),
                          if (isLast)
                            _LessonBadge(label: '上次', color: t.outline),
                          if (isNext)
                            _LessonBadge(label: '下一课', color: t.primary),
                        ],
                      ),
                      subtitle: Text(
                        l.chapter,
                        style: TextStyle(
                          fontSize: 11,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                      onTap: () {
                        setState(() {
                          _detailText = l.no;
                          _lessonTitle = l.title;
                        });
                      },
                    );
                  },
                ),
          ),
        ),
      ],
    );
  }

  // Mode C: Subject Smart Combo (Chinese recite / English recite / Correct / Generic)
  Widget _buildModeCSmartCombo(HomeworkDb db, ZuoyetieTokens t, Color accent) {
    final groupA = <String>[];
    final groupB = <String>[];
    String titleA = '范围 / 对象';
    const titleB = '具体要求';

    switch (_mode) {
      case _Step2Mode.chineseRecite:
        titleA = '选择篇目';
        final poems = (_catalog?.lessons ?? const <LessonEntry>[])
            .map((l) => l.title)
            .where((e) => e.isNotEmpty)
            .toList();
        groupA.addAll(_expandAllPoems ? poems : poems.take(8));
        groupB.addAll(AppConstants.chineseReciteScopes);
      case _Step2Mode.englishRecite:
        titleA = '选择单元';
        groupA.addAll(AppConstants.englishUnits);
        groupB.addAll(AppConstants.englishReciteScopes);
      case _Step2Mode.correct:
        titleA = '订正对象';
        groupA.addAll(AppConstants.correctTargets);
        groupB.addAll(AppConstants.correctMethods);
      default:
        titleA = '快捷内容';
        if (RegExp(r'周练|试卷').hasMatch(_pickedBook)) {
          groupA.addAll(const <String>[
            '全写',
            '第一面',
            '一张',
            '两张',
            '选择题',
            '大题',
            '剩下的写完',
          ]);
        } else if (RegExp(r'作文|小练笔').hasMatch(_pickedBook)) {
          groupA.addAll(const <String>['200字以上', '修改', '写在练笔本', '800字']);
        } else if (_pickedBook.contains('思考题')) {
          groupA.addAll(const <String>['写书上', '课上提问']);
        } else {
          groupA.addAll(const <String>['全背', '背熟', '提纲', '知识点', '自主预习']);
        }
    }

    void syncCombo() {
      final joined = <String>[
        if (_comboGroupA.isNotEmpty) _comboGroupA,
        if (_comboGroupB.isNotEmpty) _comboGroupB,
      ].join(' ');
      _detailText = joined;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              titleA,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: t.onSurfaceVariant,
              ),
            ),
            if (_mode == _Step2Mode.chineseRecite &&
                (_catalog?.lessons.length ?? 0) > 8) ...<Widget>[
              const Spacer(),
              TextButton(
                onPressed: () =>
                    setState(() => _expandAllPoems = !_expandAllPoems),
                child: Text(_expandAllPoems ? '收起篇目' : '展开全部篇目'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final a in groupA)
              ChoiceChip(
                label: Text(a),
                selected: _comboGroupA == a,
                onSelected: (sel) => setState(() {
                  _comboGroupA = sel ? a : '';
                  syncCombo();
                }),
              ),
          ],
        ),
        if (groupB.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            titleB,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: t.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final b in groupB)
                ChoiceChip(
                  label: Text(b),
                  selected: _comboGroupB == b,
                  onSelected: (sel) => setState(() {
                    _comboGroupB = sel ? b : '';
                    syncCombo();
                  }),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // Persistent Bottom Extra: Due + Note + Multi-Clause 120-Question Builder
  Future<void> _showExtra(int option, ZuoyetieTokens t, Color accent) async {
    final due = _dueCtrl.text;
    final note = _noteCtrl.text;
    final previousDay = _dueDay;
    final previousPeriod = _duePeriod;
    _showQuestionBuilder = option == 2;
    _selectedNumbers.clear();
    final result = await showZuoyetieDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, refresh) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 630, maxHeight: 695),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        ['截止时间', '备注要求', '题号与条款'][option],
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: '取消',
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Flexible(
                    child: SingleChildScrollView(
                      child: _buildPersistentExtra(t, accent, refresh, option),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: () {
                          if (_showQuestionBuilder &&
                              _selectedNumbers.isNotEmpty) {
                            final clause = DetailParser.buildNoteClause(
                              _clauseType,
                              _selectedNumbers.toList(),
                            );
                            final parts =
                                _noteCtrl.text
                                    .split('；')
                                    .where((e) => e.trim().isNotEmpty)
                                    .toSet()
                                  ..add(clause);
                            _noteCtrl.text = parts.join('；');
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('应用'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (result != true) {
        _dueCtrl.text = due;
        _noteCtrl.text = note;
        _dueDay = previousDay;
        _duePeriod = previousPeriod;
      }
      _selectedNumbers.clear();
    });
  }

  Widget _buildPersistentExtra(
    ZuoyetieTokens t,
    Color accent,
    StateSetter refresh,
    int option,
  ) {
    final duePresets = List<String>.from(AppConstants.dueQuickPresets);
    if (ZuoyetieDateUtils.isWeekendSoon() && duePresets.remove('下周一交')) {
      duePresets.insert(0, '下周一交');
    }

    final currentClauseSpec = AppConstants.noteClauseTypes.firstWhere(
      (c) => c.label == _clauseType,
      orElse: () => AppConstants.noteClauseTypes.first,
    );

    void appendNoteClause(String clause) {
      final clean = clause.trim();
      if (clean.isEmpty) return;
      final existing = _noteCtrl.text
          .split('；')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (!existing.contains(clean)) {
        existing.add(clean);
      }
      _noteCtrl.text = existing.join('；');
      refresh(() {});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (option == 0) ...[
          Row(
            children: <Widget>[
              Text(
                '交作业时间',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: t.onSurface,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => refresh(() => _showMoreDue = !_showMoreDue),
                child: Text(_showMoreDue ? '收起更多时间' : '更多时间（天×节次）'),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final d in duePresets)
                ChoiceChip(
                  label: Text(d),
                  selected: _dueCtrl.text.trim() == d,
                  onSelected: (sel) => refresh(() {
                    _dueCtrl.text = sel ? d : '';
                  }),
                ),
            ],
          ),
          if (_showMoreDue) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final day in AppConstants.dueDays)
                        ChoiceChip(
                          label: Text(day),
                          selected: _dueDay == day,
                          onSelected: (_) => refresh(() {
                            _dueDay = day;
                            _dueCtrl.text = DetailParser.combineDue(
                              _dueDay,
                              _duePeriod,
                            );
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final p in AppConstants.duePeriods)
                        ChoiceChip(
                          label: Text(p),
                          selected: _duePeriod == p,
                          onSelected: (_) => refresh(() {
                            _duePeriod = p;
                            _dueCtrl.text = DetailParser.combineDue(
                              _dueDay,
                              _duePeriod,
                            );
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          VoiceTextField(
            key: const ValueKey('quick-due-input'),
            controller: _dueCtrl,
            labelText: '自定义交作业时间',
            hintText: '直接输入时间，或点击上方快捷选项',
            onChanged: (_) => refresh(() {}),
          ),
          const SizedBox(height: 8),
          if (_dueCtrl.text.trim().isNotEmpty)
            InputChip(
              label: Text(_dueCtrl.text),
              onDeleted: () => refresh(() {
                _dueCtrl.clear();
                _dueDay = '不设';
                _duePeriod = '不限';
              }),
            ),
          const SizedBox(height: 12),
        ] else ...[
          VoiceTextField(
            key: const ValueKey('quick-note-input'),
            controller: _noteCtrl,
            labelText: '自定义备注',
            hintText: '直接输入备注内容，多条可用「；」分隔，或点下方快捷词',
            maxLines: 2,
            onChanged: (_) => refresh(() {}),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Text(
                '快捷备注词与题号',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: t.onSurface,
                ),
              ),
              const Spacer(),
              if (_noteCtrl.text.trim().isNotEmpty)
                TextButton(
                  onPressed: () => refresh(() {
                    _noteCtrl.clear();
                    _selectedNumbers.clear();
                  }),
                  child: const Text('清空'),
                ),
              TextButton.icon(
                onPressed: () =>
                    refresh(() => _showQuestionBuilder = !_showQuestionBuilder),
                icon: const Icon(Icons.dialpad_rounded, size: 16),
                label: Text(_showQuestionBuilder ? '收起题号器' : '选择题号'),
              ),
            ],
          ),
          Builder(
            builder: (_) {
              final notePresets = ref
                  .read(homeworkControllerProvider)
                  .db
                  .prefs
                  .effectiveNotePresets;
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final n in notePresets)
                    ActionChip(
                      label: Text(n),
                      onPressed: () => appendNoteClause(n),
                    ),
                ],
              );
            },
          ),
          if (_showQuestionBuilder) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: t.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final ct in AppConstants.noteClauseTypes)
                        ChoiceChip(
                          label: Text(ct.label),
                          selected: _clauseType == ct.label,
                          onSelected: (_) =>
                              refresh(() => _clauseType = ct.label),
                        ),
                    ],
                  ),
                  if (currentClauseSpec.supportsNumber) ...<Widget>[
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        const Text(
                          '选择题号：',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        for (var pg = 0; pg < 3; pg++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text('${pg * 40 + 1}-${(pg + 1) * 40}'),
                              selected: _questionPage == pg,
                              onSelected: (_) =>
                                  refresh(() => _questionPage = pg),
                            ),
                          ),
                        const Spacer(),
                        if (_selectedNumbers.isNotEmpty)
                          TextButton(
                            onPressed: () =>
                                refresh(() => _selectedNumbers.clear()),
                            child: const Text('清空题号'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: <Widget>[
                        for (
                          var n = _questionPage * 40 + 1;
                          n <= (_questionPage + 1) * 40;
                          n++
                        )
                          FilterChip(
                            label: Text('$n'),
                            visualDensity: VisualDensity.compact,
                            selected: _selectedNumbers.contains(n),
                            onSelected: (sel) => refresh(() {
                              if (sel) {
                                _selectedNumbers.add(n);
                              } else {
                                _selectedNumbers.remove(n);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      onPressed: () {
                        final clause = DetailParser.buildNoteClause(
                          _clauseType,
                          currentClauseSpec.supportsNumber
                              ? _selectedNumbers.toList()
                              : const <int>[],
                        );
                        appendNoteClause(clause);
                        refresh(() => _selectedNumbers.clear());
                      },
                      child: const Text('插入此条备注'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final clause
                  in _noteCtrl.text.split('；').where((s) => s.isNotEmpty))
                InputChip(
                  label: Text(clause),
                  onDeleted: () => refresh(() {
                    _noteCtrl.text = _noteCtrl.text
                        .split('；')
                        .where((s) => s != clause)
                        .join('；');
                  }),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ---------------- Tab 2: Custom Editor ----------------

  Widget _buildCustomTab(ZuoyetieTokens t) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          VoiceTextField(
            controller: _customTitleCtrl,
            labelText: '作业名称 / 标题 *',
            hintText: '如：校本作业、试卷、作文',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final preset in AppConstants.customTitlePresets)
                ActionChip(
                  label: Text(preset),
                  onPressed: () =>
                      setState(() => _customTitleCtrl.text = preset),
                ),
            ],
          ),
          const SizedBox(height: 14),
          VoiceTextField(
            controller: _customBodyCtrl,
            labelText: '具体内容 / 页码 / 范围',
            hintText: '如：P12-14、全册复习',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final preset in AppConstants.customBodyPresets)
                ActionChip(
                  label: Text(preset),
                  onPressed: () =>
                      setState(() => _customBodyCtrl.text = preset),
                ),
            ],
          ),
          const SizedBox(height: 14),
          VoiceTextField(
            controller: _dueCtrl,
            labelText: '交作业时间',
            hintText: '如：明天交、晚自习下课交',
          ),
          const SizedBox(height: 14),
          VoiceTextField(
            controller: _customNoteCtrl,
            labelText: '备注要求',
            maxLines: 2,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final w
                  in ref.read(homeworkControllerProvider).db.prefs.customNotePresets ??
                      AppConstants.customNotePresets)
                ActionChip(
                  label: Text(w),
                  onPressed: () {
                    final cur = _customNoteCtrl.text.trim();
                    _customNoteCtrl.text = cur.isEmpty ? w : '$cur；$w';
                    setState(() {});
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- Right Pane: Today's Items ----------------

  Widget _buildRightPane({
    required ValueChanged<HomeworkItem> onPick,
    required List<HomeworkItem> todayItems,
    required ZuoyetieTokens t,
    required Color accent,
    bool standaloneWindow = false,
  }) {
    return Container(
      padding: EdgeInsets.all(standaloneWindow ? 8 : 14),
      decoration: BoxDecoration(
        color: standaloneWindow ? Colors.transparent : t.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (standaloneWindow) ...[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.playlist_add_check_rounded,
                    size: 18,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '已添加作业 · ${todayItems.length} 项',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                    if (standaloneWindow)
                      Text(
                        '点击条目可直接在左侧编辑',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (todayItems.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    if (await confirmAction(
                          context,
                          '清空本科作业？',
                          '将移除当前日期的全部${_subject.name}作业。',
                          '清空',
                        ) &&
                        mounted) {
                      await ref
                          .read(homeworkControllerProvider.notifier)
                          .clearSubject(widget.subjectId);
                      if (mounted) _cancelEdit();
                    }
                  },
                  child: Text('清空本科', style: TextStyle(color: t.error)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: todayItems.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.inbox_outlined,
                          size: 36,
                          color: t.onSurfaceVariant.withValues(alpha: 0.45),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '还没有添加${_subject.name}作业',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '在左侧选好保存后，会实时显示在这里',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: t.onSurfaceVariant.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: todayItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final item = todayItems[idx];
                      final isEditingThis = _editing?.id == item.id;
                      return Material(
                        color: isEditingThis
                            ? accent.withValues(alpha: 0.16)
                            : t.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => onPick(item),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isEditingThis
                                    ? accent
                                    : t.outlineVariant.withValues(alpha: 0.55),
                                width: isEditingThis ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Text(
                                              '${item.book}${item.detail.isNotEmpty ? ' ${item.detail}' : ''}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: t.onSurface,
                                              ),
                                            ),
                                          ),
                                          if (isEditingThis)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                left: 6,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: accent,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                '编辑中',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (item.due.isNotEmpty ||
                                          item.note.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 3,
                                          ),
                                          child: Text(
                                            <String>[
                                              if (item.due.isNotEmpty) item.due,
                                              if (item.note.isNotEmpty)
                                                item.note,
                                            ].join(' · '),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: t.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: '删除',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _saving ? null : () => _deleteItem(item, ref.read(homeworkControllerProvider).activeDate),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: t.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ---------------- History Intelligence Helpers ----------------

  List<HomeworkItem> _findCarryOverItems(HomeworkDb db, String activeDate) {
    final todayList = db.itemsFor(activeDate, widget.subjectId);
    final priorDates =
        db.days.keys.where((dk) => dk.compareTo(activeDate) < 0).toList()
          ..sort((a, b) => b.compareTo(a));

    for (final dk in priorDates) {
      final list = db.itemsFor(dk, widget.subjectId);
      if (list.isEmpty) continue;
      final out = <HomeworkItem>[];
      for (final item in list) {
        final dup = todayList.any(
          (x) => x.book == item.book && x.detail == item.detail,
        );
        if (!dup) out.add(item);
        if (out.length >= 2) break;
      }
      if (out.isNotEmpty) return out;
    }
    return const <HomeworkItem>[];
  }

  List<_ScoredBook> _sortedBooksWithHistory(HomeworkDb db, String activeDate) {
    final baseBooks = db.booksOf(widget.subjectId);
    final freq = <String, int>{};
    final recentCount = <String, int>{};
    final lastDetail = <String, String>{};
    final lastAgo = <String, int>{};

    final dates = db.days.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final dk in dates) {
      final ago = ZuoyetieDateUtils.daysBetween(dk, activeDate).clamp(0, 999);
      for (final item in db.itemsFor(dk, widget.subjectId)) {
        final canonical = DetailParser.canonicalBookName(item.book);
        freq[canonical] = (freq[canonical] ?? 0) + 1;
        if (ago <= 14) {
          recentCount[canonical] = (recentCount[canonical] ?? 0) + 1;
        }
        if (!lastDetail.containsKey(canonical)) {
          lastDetail[canonical] = item.detail;
          lastAgo[canonical] = ago;
        }
      }
    }

    final result = <_ScoredBook>[];
    for (final b in baseBooks) {
      final c = DetailParser.canonicalBookName(b.name);
      final r = recentCount[c] ?? 0;
      final f = freq[c] ?? 0;
      final ago = lastAgo[c] ?? 35;
      final score = r * 3.2 + f * 0.7 - ago.clamp(0, 35) * 1.1;
      result.add(
        _ScoredBook(
          entry: b,
          score: score,
          lastDetail: lastDetail[c] ?? '',
          daysAgo: lastAgo[c] ?? 0,
        ),
      );
    }
    if (!db.books.containsKey(widget.subjectId)) {
      result.sort((a, b) => b.score.compareTo(a.score));
    }
    return result;
  }

  HomeworkItem? _findLastItemForBook(
    HomeworkDb db,
    String activeDate,
    String bookName,
  ) {
    final dates = db.days.keys.toList()..sort((a, b) => b.compareTo(a));
    final target = DetailParser.canonicalBookName(bookName);
    for (final dk in dates) {
      for (final item in db.itemsFor(dk, widget.subjectId).reversed) {
        if (DetailParser.canonicalBookName(item.book) == target) {
          return item;
        }
      }
    }
    return null;
  }

  String? _findLastDetailForBook(
    HomeworkDb db,
    String activeDate,
    String bookName,
  ) {
    return _findLastItemForBook(db, activeDate, bookName)?.detail;
  }
}

class _ScoredBook {
  const _ScoredBook({
    required this.entry,
    required this.score,
    required this.lastDetail,
    required this.daysAgo,
  });

  final BookEntry entry;
  final double score;
  final String lastDetail;
  final int daysAgo;
}

class _LessonBadge extends StatelessWidget {
  const _LessonBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
