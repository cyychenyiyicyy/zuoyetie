import 'dart:async';

import 'device_usage.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/subjects.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/id_generator.dart';
import '../../data/repositories/server_cloud_sync_repository.dart';
import '../../data/repositories/local_homework_repository.dart';
import '../../data/repositories/signed_update_repository.dart';
import '../../data/repositories/textbook_asset_repository.dart';
import '../../data/repositories/tiecloud_ai_repository.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
import '../../domain/entities/subject_profile.dart';
import '../../domain/entities/card_style.dart';
import '../../domain/repositories/ai_service_repository.dart';
import '../../domain/repositories/cloud_sync_repository.dart';
import '../../domain/repositories/homework_repository.dart';
import '../../domain/repositories/update_repository.dart';

enum SyncIndicatorStatus { off, pending, syncing, ok, error }

class UndoSnapshot {
  const UndoSnapshot({required this.label, required this.previousDb});

  final String label;
  final HomeworkDb previousDb;
}

class HomeworkState {
  const HomeworkState({
    required this.db,
    required this.activeDate,
    this.loaded = false,
    this.hotSubjectId,
    this.syncStatus = SyncIndicatorStatus.off,
    this.syncStatusText = '未连接',
    this.dockNotice = '',
    this.pendingUndo,
  });

  final HomeworkDb db;
  final String activeDate;
  final bool loaded;
  final String? hotSubjectId;
  final SyncIndicatorStatus syncStatus;
  final String syncStatusText;
  final String dockNotice;
  final UndoSnapshot? pendingUndo;

  Map<String, List<HomeworkItem>> get activeDayMap => db.dayMap(activeDate);

  int get activeTotalCount => db.totalCountForDate(activeDate);

  bool get isViewingToday => activeDate == ZuoyetieDateUtils.todayKey();

  HomeworkState copyWith({
    HomeworkDb? db,
    String? activeDate,
    bool? loaded,
    String? hotSubjectId,
    bool clearHotSubject = false,
    SyncIndicatorStatus? syncStatus,
    String? syncStatusText,
    String? dockNotice,
    UndoSnapshot? pendingUndo,
    bool clearUndo = false,
  }) {
    return HomeworkState(
      db: db ?? this.db,
      activeDate: activeDate ?? this.activeDate,
      loaded: loaded ?? this.loaded,
      hotSubjectId: clearHotSubject
          ? null
          : (hotSubjectId ?? this.hotSubjectId),
      syncStatus: syncStatus ?? this.syncStatus,
      syncStatusText: syncStatusText ?? this.syncStatusText,
      dockNotice: dockNotice ?? this.dockNotice,
      pendingUndo: clearUndo ? null : (pendingUndo ?? this.pendingUndo),
    );
  }
}

// Repository Providers
final homeworkRepositoryProvider = Provider<HomeworkRepository>((ref) {
  return LocalHomeworkRepository();
});

final textbookRepositoryProvider = Provider<TextbookAssetRepository>((ref) {
  final hwRepo = ref.watch(homeworkRepositoryProvider);
  return TextbookAssetRepository(
    hotAssetsDirProvider: () async {
      final dataDir = await hwRepo.getDataDirectoryPath();
      return '$dataDir/../hot_assets';
    },
  );
});

final cloudSyncRepositoryProvider = Provider<CloudSyncRepository>((ref) {
  final service = ServerCloudSyncRepository();
  ref.onDispose(service.close);
  return service;
});

final aiServiceRepositoryProvider = Provider<AiServiceRepository>((ref) {
  return TieCloudAiRepository(
    subjects: () => ref.read(homeworkControllerProvider).db.subjects,
  );
});

final updateRepositoryProvider = Provider<UpdateRepository>((ref) {
  final hwRepo = ref.watch(homeworkRepositoryProvider);
  return SignedUpdateRepository(
    hotAssetsDirProvider: () async {
      final dataDir = await hwRepo.getDataDirectoryPath();
      return '$dataDir/../hot_assets';
    },
  );
});

final homeworkControllerProvider =
    NotifierProvider<HomeworkController, HomeworkState>(HomeworkController.new);

class HomeworkController extends Notifier<HomeworkState> {
  Timer? _autoSyncTimer;
  Timer? _midnightTimer;
  Timer? _hotFlashTimer;
  Timer? _aiOrderTimer;
  String _lastKnownToday = ZuoyetieDateUtils.todayKey();
  Timer? _pollTimer;
  bool _syncing = false;

  HomeworkRepository get _repo => ref.read(homeworkRepositoryProvider);
  CloudSyncRepository get _syncRepo => ref.read(cloudSyncRepositoryProvider);
  AiServiceRepository get _aiRepo => ref.read(aiServiceRepositoryProvider);

  @override
  HomeworkState build() {
    ref.onDispose(() {
      _autoSyncTimer?.cancel();
      _pollTimer?.cancel();
      _midnightTimer?.cancel();
      _hotFlashTimer?.cancel();
      _aiOrderTimer?.cancel();
    });
    final today = ZuoyetieDateUtils.todayKey();
    _lastKnownToday = today;
    unawaited(_init());
    return HomeworkState(db: HomeworkDb.blank(), activeDate: today);
  }

  Future<void> _init() async {
    final HomeworkDb db;
    try {
      db = await _repo.load();
    } catch (_) {
      ref.read(deviceUsageProvider).record(UsageEvent.loadFailed);
      rethrow;
    }

    final syncState = _computeInitialSyncStatus(db);
    state = state.copyWith(
      db: db,
      loaded: true,
      syncStatus: syncState.$1,
      syncStatusText: syncState.$2,
    );

    _startMidnightWatcher();
    _startSync();
    _scheduleAiOrderRefresh();
  }

  (SyncIndicatorStatus, String) _computeInitialSyncStatus(HomeworkDb db) {
    if (!db.sync.enabled || !db.sync.isConfigured) {
      return (SyncIndicatorStatus.off, db.sync.isConfigured ? '已暂停' : '未连接');
    }
    return (SyncIndicatorStatus.pending, '待同步');
  }

  void _startMidnightWatcher() {
    _midnightTimer?.cancel();
    _midnightTimer = Timer.periodic(AppConstants.midnightPollInterval, (_) {
      final nowToday = ZuoyetieDateUtils.todayKey();
      if (nowToday != _lastKnownToday) {
        final wasOnOldToday = state.activeDate == _lastKnownToday;
        _lastKnownToday = nowToday;
        if (wasOnOldToday) {
          state = state.copyWith(activeDate: nowToday);
        }
      }
    });
  }

  Future<void> _commit(
    HomeworkDb nextDb, {
    String? hotSubjectId,
    UndoSnapshot? undo,
    bool triggerSync = true,
  }) async {
    state = state.copyWith(
      db: nextDb,
      hotSubjectId: hotSubjectId,
      pendingUndo: undo,
      clearUndo: undo == null,
    );
    try {
      await _repo.save(nextDb);
    } catch (_) {
      ref.read(deviceUsageProvider).record(UsageEvent.writeFailed);
      rethrow;
    }

    if (hotSubjectId != null) {
      _hotFlashTimer?.cancel();
      _hotFlashTimer = Timer(const Duration(milliseconds: 1200), () {
        state = state.copyWith(clearHotSubject: true);
      });
    }

    if (triggerSync) {
      _scheduleAutoSync();
      _scheduleAiOrderRefresh();
    }
  }

  void setDate(String dateKey) {
    if (!ZuoyetieDateUtils.isValidDateKey(dateKey)) return;
    state = state.copyWith(activeDate: dateKey);
  }

  void shiftDate(int deltaDays) {
    setDate(ZuoyetieDateUtils.shiftKey(state.activeDate, deltaDays));
  }

  void goToday() {
    setDate(ZuoyetieDateUtils.todayKey());
  }

  Future<void> cycleTheme() async {
    final next = state.db.prefs.theme == 'dark' ? 'light' : 'dark';
    await setTheme(next);
  }

  Future<void> setTheme(String themeId) async {
    if (themeId != 'light' && themeId != 'dark') return;
    await _commit(
      state.db.copyWith(prefs: state.db.prefs.copyWith(theme: themeId)),
      triggerSync: false,
    );
  }

  /// Called ONLY on slider release (`onChangeEnd`) or keyboard step, keeping drag 60fps.
  Future<void> setZoomScale(double scale) async {
    final clamped = scale.clamp(AppConstants.minScale, AppConstants.maxScale);
    final snapped =
        (clamped / AppConstants.scaleStep).round() * AppConstants.scaleStep;
    await _commit(
      state.db.copyWith(prefs: state.db.prefs.copyWith(scale: snapped)),
      triggerSync: false,
    );
  }

  Future<void> stepZoom(double delta) async {
    await setZoomScale(state.db.prefs.scale + delta);
  }

  void setDockNotice(String text) {
    state = state.copyWith(dockNotice: text.trim());
  }

  Future<void> addHomework({
    required String subjectId,
    required String book,
    String detail = '',
    String due = '',
    String note = '',
    String lessonTitle = '',
    String? source,
    String? dateKey,
    bool manual = false,
  }) async {
    final cleanBook = book.trim();
    if (cleanBook.isEmpty ||
        state.db.subject(subjectId) == null ||
        state.db.archived.contains(subjectId)) {
      return;
    }
    final dk = dateKey ?? state.activeDate;

    final item = HomeworkItem(
      id: IdGenerator.next(),
      book: cleanBook,
      manual: manual,
      detail: detail.trim(),
      due: due.trim(),
      note: note.trim(),
      lessonTitle: lessonTitle.trim(),
      ts: DateTime.now().millisecondsSinceEpoch,
      source: source == 'ai-lab' ? 'ai-lab' : null,
    );

    final nextDays = _cloneDays(state.db.days);
    final dayMap = nextDays.putIfAbsent(
      dk,
      () => <String, List<HomeworkItem>>{},
    );
    final list = dayMap.putIfAbsent(subjectId, () => <HomeworkItem>[]);
    list.add(item);

    final nextRecent = _recordRecentPage(
      state.db.recentPages,
      subjectId,
      cleanBook,
      item.detail,
    );

    await _commit(
      state.db.copyWith(days: nextDays, recentPages: nextRecent),
      hotSubjectId: subjectId,
    );
  }

  Future<void> updateHomework({
    required String subjectId,
    required HomeworkItem updated,
    String? dateKey,
  }) async {
    final dk = dateKey ?? state.activeDate;
    final nextDays = _cloneDays(state.db.days);
    final list = nextDays[dk]?[subjectId];
    if (list == null) return;
    final idx = list.indexWhere((e) => e.id == updated.id);
    if (idx < 0) return;
    list[idx] = updated;

    final nextRecent = _recordRecentPage(
      state.db.recentPages,
      subjectId,
      updated.book,
      updated.detail,
    );

    await _commit(
      state.db.copyWith(days: nextDays, recentPages: nextRecent),
      hotSubjectId: subjectId,
    );
    ref.read(deviceUsageProvider).record(UsageEvent.edit);
  }

  Future<void> deleteHomework({
    required String subjectId,
    required String itemId,
    String? dateKey,
  }) async {
    final dk = dateKey ?? state.activeDate;
    final prev = state.db;
    final nextDays = _cloneDays(prev.days);
    final list = nextDays[dk]?[subjectId];
    if (list == null) return;
    list.removeWhere((e) => e.id == itemId);
    if (list.isEmpty) {
      nextDays[dk]?.remove(subjectId);
      if (nextDays[dk]?.isEmpty ?? false) nextDays.remove(dk);
    }

    await _commit(
      prev.copyWith(days: nextDays),
      undo: UndoSnapshot(label: '已删除 1 条作业', previousDb: prev),
    );
    ref.read(deviceUsageProvider).record(UsageEvent.remove);
  }

  Future<void> clearSubject(String subjectId, {String? dateKey}) async {
    final dk = dateKey ?? state.activeDate;
    final prev = state.db;
    final existing = prev.itemsFor(dk, subjectId);
    if (existing.isEmpty) return;

    final nextDays = _cloneDays(prev.days);
    nextDays[dk]?.remove(subjectId);
    if (nextDays[dk]?.isEmpty ?? false) nextDays.remove(dk);

    final subName = prev.subject(subjectId)?.name ?? subjectId;
    await _commit(
      prev.copyWith(days: nextDays),
      undo: UndoSnapshot(
        label: '已清空$subName全部 ${existing.length} 条作业',
        previousDb: prev,
      ),
    );
  }

  Future<void> clearCurrentDay() async {
    final dk = state.activeDate;
    final count = state.db.totalCountForDate(dk);
    if (count == 0) return;
    final prev = state.db;
    final nextDays = _cloneDays(prev.days)..remove(dk);
    await _commit(
      prev.copyWith(days: nextDays),
      undo: UndoSnapshot(label: '已清空当日 $count 条作业', previousDb: prev),
    );
  }

  Future<int> copyFromYesterday() async {
    final dk = state.activeDate;
    final prevKey = ZuoyetieDateUtils.shiftKey(dk, -1);
    final yesterdayMap = state.db.dayMap(prevKey);
    if (yesterdayMap.isEmpty) return 0;

    final prevDb = state.db;
    final nextDays = _cloneDays(prevDb.days);
    final targetDay = nextDays.putIfAbsent(
      dk,
      () => <String, List<HomeworkItem>>{},
    );
    var added = 0;

    for (final e in yesterdayMap.entries) {
      final list = targetDay.putIfAbsent(e.key, () => <HomeworkItem>[]);
      for (final item in e.value) {
        final exists = list.any(
          (x) => x.book == item.book && x.detail == item.detail,
        );
        if (!exists) {
          list.add(
            item.copyWith(
              id: IdGenerator.next(),
              ts: DateTime.now().millisecondsSinceEpoch,
              clearSource: true,
            ),
          );
          added++;
        }
      }
    }

    if (added == 0) return 0;
    await _commit(
      prevDb.copyWith(days: nextDays),
      undo: UndoSnapshot(label: '已沿用昨天 $added 条作业', previousDb: prevDb),
    );
    return added;
  }

  Future<void> undoLast() async {
    final snap = state.pendingUndo;
    if (snap == null) return;
    await _commit(
      snap.previousDb.copyWith(sync: state.db.sync),
      triggerSync: true,
    );
  }

  // --- Books, Quick Words & Card Bubble Backgrounds ---

  Future<void> setSubjectBooks(
    String subjectId,
    List<BookEntry> entries,
  ) async {
    if (state.db.subject(subjectId) == null) return;
    final nextBooks = Map<String, List<BookEntry>>.from(state.db.books);
    nextBooks[subjectId] = List<BookEntry>.from(entries);
    await _commit(state.db.copyWith(books: nextBooks));
  }

  Future<void> applySetup(HomeworkDb draft) async {
    if (draft.subjects.isEmpty) throw ArgumentError('请至少保留一个科目');
    final next = state.db.copyWith(
      archived: draft.archived,
      profiles: draft.profiles,
      books: draft.books,
      words: draft.words,
      prefs: draft.prefs,
      aiOrder: const {},
    );
    await _repo.save(next);
    state = state.copyWith(db: next, clearUndo: true);
    _scheduleAutoSync();
    _scheduleAiOrderRefresh();
  }

  Future<void> saveProfile(SubjectProfile p) async {
    final db = state.db;
    if (db.allSubjects.any((s) => s.id != p.id && s.name == p.name)) {
      throw ArgumentError('已存在同名科目');
    }
    await _commit(
      db.copyWith(profiles: {...db.profiles, p.id: p}, aiOrder: const {}),
    );
  }

  Future<void> archiveSubject(String id, bool remove) async {
    final db = state.db;
    final next = {...db.archived};
    if (remove) {
      next.add(id);
    } else {
      next.remove(id);
    }
    if (db.allSubjects.every((s) => next.contains(s.id))) return;
    await _commit(db.copyWith(archived: next));
  }

  Future<void> saveStyle(String id, CardStyle? style, String? theme) async {
    final db = state.db;
    final styles = {...db.styles}..remove(id);
    final bg = {...db.cardBg}..remove(id);
    if (style != null) styles[id] = style;
    if (theme != null) bg[id] = CardBgConfig(on: 1, theme: theme);
    await _commit(db.copyWith(styles: styles, cardBg: bg));
    if (style != null) ref.read(deviceUsageProvider).record(UsageEvent.style);
  }

  Future<void> resetMaterials(String id) async {
    final db = state.db;
    await _commit(
      db.copyWith(
        books: {...db.books}..remove(id),
        words: {...db.words}..remove(id),
      ),
    );
  }

  Future<void> resetDefaultBooks() async {
    await _commit(state.db.copyWith(books: const <String, List<BookEntry>>{}));
  }

  Future<void> setSubjectWords(String subjectId, List<String> words) async {
    final nextWords = Map<String, List<String>>.from(state.db.words);
    nextWords[subjectId] = List<String>.from(words);
    await _commit(state.db.copyWith(words: nextWords));
  }

  Future<void> setCardBackground(String subjectId, String? themeId) async {
    final nextBg = Map<String, CardBgConfig>.from(state.db.cardBg);
    if (themeId == null || themeId.isEmpty) {
      nextBg.remove(subjectId);
    } else {
      nextBg[subjectId] = CardBgConfig(on: 1, theme: themeId);
    }
    await _commit(state.db.copyWith(cardBg: nextBg));
  }

  // --- Cloud Sync & AI Config ---

  Future<void> flushPendingWrites() => _repo.save(state.db);

  Future<void> updateSyncConfig(SyncConfig config) async {
    final nextDb = state.db.copyWith(sync: config);
    final status = _computeInitialSyncStatus(nextDb);
    state = state.copyWith(syncStatus: status.$1, syncStatusText: status.$2);
    await _commit(nextDb, triggerSync: false);
    _startSync();
  }

  Future<void> updateAiConfig(AiConfig config) async {
    await _commit(state.db.copyWith(ai: config), triggerSync: false);
    _scheduleAiOrderRefresh();
  }

  Future<void> updateUpdatePrefs(UpdatePrefs prefs) async {
    await _commit(state.db.copyWith(update: prefs), triggerSync: false);
  }

  Future<void> hideVoiceTip() => _commit(
    state.db.copyWith(prefs: state.db.prefs.copyWith(hideVoiceTip: true)),
    triggerSync: false,
  );

  Future<void> hideAiOrderToday() async {
    await _commit(
      state.db.copyWith(
        aiHidden: AiHiddenMarker(
          date: state.activeDate,
          at: DateTime.now().millisecondsSinceEpoch,
        ),
      ),
      triggerSync: false,
    );
  }

  void _startSync() {
    _autoSyncTimer?.cancel();
    _pollTimer?.cancel();
    if (!state.db.sync.enabled || !state.db.sync.isConfigured) return;
    _pollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(syncNow()),
    );
    unawaited(syncNow());
  }

  void _scheduleAutoSync() {
    if (!state.db.sync.enabled || !state.db.sync.isConfigured) return;
    state = state.copyWith(
      syncStatus: SyncIndicatorStatus.pending,
      syncStatusText: '待同步',
    );
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(
      AppConstants.autoSyncDelay,
      () => unawaited(syncNow()),
    );
  }

  Future<void> syncNow() async {
    final sent = state.db;
    if (!sent.sync.enabled || !sent.sync.isConfigured) return;
    if (_syncing) {
      _scheduleAutoSync();
      return;
    }
    _syncing = true;
    _autoSyncTimer?.cancel();
    state = state.copyWith(
      syncStatus: SyncIndicatorStatus.syncing,
      syncStatusText: '同步中',
    );
    try {
      final result = await _syncRepo.synchronize(sent);
      if (!ref.mounted || !identical(sent.sync, state.db.sync)) return;
      final current = state.db;
      final merged = result.mergedDb;
      if (!result.ok || merged == null) {
        state = state.copyWith(
          db: current.copyWith(
            sync: current.sync.copyWith(lastMsg: result.message),
          ),
          syncStatus: SyncIndicatorStatus.error,
          syncStatusText: '同步失败',
        );
        return;
      }
      // Preserve edits made while the network was in flight, including deletes.
      final changed =
          _syncRepo.computeSyncHash(current) != _syncRepo.computeSyncHash(sent);
      final next = ServerCloudSyncRepository.mergeRemoteDays(
        current,
        merged,
        previous: sent,
      ).$1.copyWith(sync: merged.sync.copyWith(lastMsg: result.message));
      final remoteChanged =
          _syncRepo.computeSyncHash(current) != _syncRepo.computeSyncHash(next);
      if (remoteChanged ||
          current.sync.baseline.isEmpty ||
          changed ||
          _syncRepo.computeSyncHash(
                HomeworkDb.fromJson(current.sync.baseline),
              ) !=
              _syncRepo.computeSyncHash(merged)) {
        state = state.copyWith(
          db: next,
          clearUndo: remoteChanged,
          syncStatus: SyncIndicatorStatus.ok,
          syncStatusText: '已同步',
        );
        await _repo.save(next);
      } else {
        state = state.copyWith(
          db: next,
          syncStatus: SyncIndicatorStatus.ok,
          syncStatusText: '已同步',
        );
      }
      if (changed && ref.mounted) _scheduleAutoSync();
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(
          syncStatus: SyncIndicatorStatus.error,
          syncStatusText: '同步失败',
        );
      }
    } finally {
      _syncing = false;
    }
  }

  void _scheduleAiOrderRefresh() {
    _aiOrderTimer?.cancel();
    final db = state.db;
    final dk = state.activeDate;
    if (!db.ai.isReady('llm')) return;
    if (db.aiHidden?.date == dk) return;
    final dayMap = db.dayMap(dk);
    final activeSubjects = dayMap.length;
    final total = db.totalCountForDate(dk);
    if (activeSubjects > 5 || total < 2) return;
    final sig = db.signatureForDate(dk);
    if (db.aiOrder[dk]?.sig == sig) return;

    _aiOrderTimer = Timer(AppConstants.aiOrderDebounce, () async {
      final freshDb = state.db;
      if (!freshDb.ai.isReady('llm')) return;
      final cached = await _aiRepo.generateDailyOrder(
        config: freshDb.ai,
        db: freshDb,
        dateKey: dk,
      );
      if (cached == null) return;
      final nextOrder = Map<String, AiOrderCache>.from(state.db.aiOrder);
      nextOrder[dk] = cached;
      await _commit(state.db.copyWith(aiOrder: nextOrder), triggerSync: false);
    });
  }

  // --- Data Export / Import / Wipe ---

  String exportMarkdownForActiveDate() =>
      _repo.exportMarkdown(state.db, state.activeDate);

  String exportAllJson() => _repo.exportJsonString(state.db);

  Future<void> importJsonData(String rawJson) async {
    final merged = _repo.mergeImportedJson(state.db, rawJson);
    await _commit(merged, triggerSync: true);
  }

  Future<void> wipeAllData() async {
    await _commit(HomeworkDb.blank(), triggerSync: false);
  }

  // --- Helpers ---

  Map<String, Map<String, List<HomeworkItem>>> _cloneDays(
    Map<String, Map<String, List<HomeworkItem>>> src,
  ) {
    return <String, Map<String, List<HomeworkItem>>>{
      for (final d in src.entries)
        d.key: <String, List<HomeworkItem>>{
          for (final s in d.value.entries)
            s.key: List<HomeworkItem>.from(s.value),
        },
    };
  }

  Map<String, List<String>> _recordRecentPage(
    Map<String, List<String>> src,
    String subjectId,
    String book,
    String detail,
  ) {
    final d = detail.trim();
    if (d.isEmpty) return src;
    final key = '$subjectId/$book';
    final next = Map<String, List<String>>.from(src);
    final existing = List<String>.from(next[key] ?? const <String>[])
      ..remove(d)
      ..insert(0, d);
    next[key] = existing.take(AppConstants.maxRecentPages).toList();
    return next;
  }
}
