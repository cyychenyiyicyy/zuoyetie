import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'device_usage.dart';
import '../../core/theme/theme_pack.dart';
import '../../data/repositories/theme_pack_store.dart';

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
import '../../domain/entities/checkin_models.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
import '../../domain/entities/subject_profile.dart';
import '../../domain/entities/card_style.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/repositories/ai_service_repository.dart';
import '../../domain/repositories/cloud_sync_repository.dart';
import '../../domain/repositories/homework_repository.dart';
import '../../domain/repositories/update_repository.dart';

enum SyncIndicatorStatus { off, pending, syncing, ok, error }

enum BoardMode { board, checkin }

class UndoSnapshot {
  const UndoSnapshot({required this.label, required this.previousDb});

  final String label;
  final HomeworkDb previousDb;
}

class HomeworkState {
  const HomeworkState({
    required this.db,
    required this.activeDate,
    this.mode = BoardMode.board,
    this.loaded = false,
    this.hotSubjectId,
    this.syncStatus = SyncIndicatorStatus.off,
    this.syncStatusText = '未连接',
    this.dockNotice = '',
    this.pendingUndo,
  });

  final HomeworkDb db;
  final String activeDate;
  final BoardMode mode;
  final bool loaded;
  final String? hotSubjectId;
  final SyncIndicatorStatus syncStatus;
  final String syncStatusText;
  final String dockNotice;
  final UndoSnapshot? pendingUndo;

  Map<String, List<HomeworkItem>> get activeDayMap => db.dayMap(activeDate);

  int get activeTotalCount => db.totalCountForDate(activeDate);

  bool get isViewingToday => activeDate == ZuoyetieDateUtils.todayKey();

  bool get isCheckinMode => mode == BoardMode.checkin;

  HomeworkState copyWith({
    HomeworkDb? db,
    String? activeDate,
    BoardMode? mode,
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
      mode: mode ?? this.mode,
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

final themeStoreProvider = Provider<ThemePackStore?>((ref) => null);
final initialThemesProvider = Provider<List<ThemePack>>((ref) => const []);
final themeLibraryProvider = NotifierProvider<ThemeLibrary, List<ThemePack>>(
  ThemeLibrary.new,
);

class ThemeLibrary extends Notifier<List<ThemePack>> {
  @override
  List<ThemePack> build() => [
    ...ThemePack.builtIns,
    ...ref.watch(initialThemesProvider),
  ];
  bool _busy = false;

  List<ThemePack>? _beforeSession;
  void setSessionTheme(ThemePack? pack) {
    if (_beforeSession != null) state = _beforeSession!;
    _beforeSession = null;
    if (pack == null || pack.builtIn) return;
    _beforeSession = state;
    state = [...state.where((t) => t.id != pack.id), pack];
  }

  Future<void> syncManagedPack(ThemePack pack) async {
    if (pack.builtIn) return;
    final store = ref.read(themeStoreProvider);
    final others = state
        .where((item) => !item.builtIn && item.id != pack.id)
        .toList();
    if (store != null) {
      await store.save(pack);
    }
    others.add(pack);
    others.sort((a, b) => a.id.compareTo(b.id));
    state = [...ThemePack.builtIns, ...others];
  }

  Future<void> removeManagedPackById(String id) async {
    final idx = state.indexWhere((item) => !item.builtIn && item.id == id);
    if (idx < 0) return;
    final target = state[idx];
    final store = ref.read(themeStoreProvider);
    if (store != null) {
      await store.remove(target);
    }
    final next = state.where((item) => item.id != id).toList();
    state = next;
  }

  Future<void> _update(ThemePack pack, {required bool remove}) async {
    if (_busy || pack.builtIn) throw StateError('主题库不可修改');
    final store = ref.read(themeStoreProvider);
    if (store == null) throw StateError('主题库不可用');
    final others = state
        .where((item) => !item.builtIn && item.id != pack.id)
        .toList();
    if (!remove && others.length >= ThemePackStore.limit) {
      throw const FormatException('最多安装 16 个主题包，请先移除一个');
    }
    _busy = true;
    try {
      if (remove) {
        await store.remove(pack);
      } else {
        await store.save(pack);
        others.add(pack);
      }
      others.sort((a, b) => a.id.compareTo(b.id));
      state = [...ThemePack.builtIns, ...others];
    } finally {
      _busy = false;
    }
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
    centralControlProvider: () =>
        ref.read(homeworkControllerProvider).db.control,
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

class ExternalBoardSyncHook {
  const ExternalBoardSyncHook({
    required this.isReadOnly,
    required this.onBoardEdited,
    this.onRequestAccess,
    this.savePreferences,
  });

  final Future<void> Function(UserPrefs)? savePreferences;
  final bool Function() isReadOnly;
  final void Function(HomeworkDb nextDb) onBoardEdited;
  final Future<void> Function(Object context)? onRequestAccess;
}

final externalSyncHookProvider = Provider<ExternalBoardSyncHook?>(
  (ref) => null,
);

final homeworkControllerProvider =
    NotifierProvider<HomeworkController, HomeworkState>(HomeworkController.new);

class HomeworkController extends Notifier<HomeworkState> {
  bool _remoteBoard = false;
  int _storageEpoch = 0;
  // Never serialize a class session (including private attendance and the
  // synthetic device config) over the user's offline database.
  void beginRemoteBoard() {
    _storageEpoch++;
    _remoteBoard = true;
    _checkinSaveTimer?.cancel();
    _aiOrderTimer?.cancel();
    _autoSyncTimer?.cancel();
    applyExternalSnapshot(
      db: HomeworkDb.blank().copyWith(prefs: state.db.prefs),
      clearUndo: true,
      syncStatus: SyncIndicatorStatus.pending,
      syncStatusText: '正在连接',
    );
  }

  Future<void> _saveBoard(HomeworkDb db) async {
    if (!_remoteBoard) {
      await _repo.save(db);
    } else {
      await ref.read(externalSyncHookProvider)?.savePreferences?.call(db.prefs);
    }
  }

  Timer? _autoSyncTimer;
  Timer? _checkinSaveTimer;
  Timer? _midnightTimer;
  Timer? _hotFlashTimer;
  Timer? _aiOrderTimer;
  String _lastKnownToday = ZuoyetieDateUtils.todayKey();
  String? _savedBoardDate;
  String? _savedCheckinDate;
  Timer? _pollTimer;
  bool _syncing = false;
  http.Client? _feed;
  String get _webRoot =>
      Uri.base.resolve('.').toString().replaceFirst(RegExp(r'/$'), '');
  bool get readOnly {
    final ext = ref.read(externalSyncHookProvider);
    if (ext != null) return ext.isReadOnly();
    return (kIsWeb && !state.db.sync.enabled) ||
        (state.db.control.isActive &&
            state.db.control.effectivePolicy.readOnlyMode);
  }

  /// Used by unified Web & Android Central Control v2 class sessions to apply
  /// remote board + policy + announcement snapshots without breaking local prefs.
  void applyExternalSnapshot({
    required HomeworkDb db,
    SyncIndicatorStatus? syncStatus,
    String? syncStatusText,
    bool clearUndo = false,
    String? activeDate,
    BoardMode? mode,
  }) {
    state = state.copyWith(
      activeDate: activeDate,
      mode: mode,
      db: db,
      loaded: true,
      syncStatus: syncStatus ?? state.syncStatus,
      syncStatusText: syncStatusText ?? state.syncStatusText,
      clearUndo: clearUndo,
    );
  }

  Future<void> setStartupWindow(
    StartupWindow mode, {
    bool bypassLock = false,
  }) async {
    if (!bypassLock &&
        state.db.control.isActive &&
        state.db.control.effectivePolicy.lockStartupWindow) {
      return;
    }
    await _commit(
      state.db.copyWith(prefs: state.db.prefs.copyWith(startupWindow: mode)),
      triggerSync: false,
    );
  }

  Future<void> setAutoStartPref(bool enabled) async {
    await _commit(
      state.db.copyWith(prefs: state.db.prefs.copyWith(autoStart: enabled)),
      triggerSync: false,
    );
  }

  Future<void> saveMiniBounds(double x, double y, double w, double h) async {
    await _commit(
      state.db.copyWith(
        prefs: state.db.prefs.copyWith(
          miniX: x,
          miniY: y,
          miniWidth: w,
          miniHeight: h,
        ),
      ),
      triggerSync: false,
    );
  }

  // Only the current browser tab knows the credential. Reloading returns to
  // spectator mode. Start from a fresh snapshot, never push a stale guest view.
  Future<String?> authorizeBrowser(String code) async {
    if (!kIsWeb) return '仅支持网页版';
    try {
      final response = await http
          .get(
            Uri.parse('$_webRoot/v1/homework'),
            headers: {'Authorization': 'Bearer $code'},
          )
          .timeout(const Duration(seconds: 10));
      if (!ref.mounted) return '页面已关闭';
      if (response.statusCode == 429) return '尝试次数过多，请稍后再试';
      if (response.statusCode != 200) return '授权码无效或服务暂时不可用';
      final raw =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final remote = HomeworkDb.fromJson(raw);
      final next = state.db.copyWith(
        days: remote.days,
        profiles: remote.profiles,
        archived: remote.archived,
        checkin: remote.checkin,
        sync: SyncConfig(
          on: 1,
          serverUrl: _webRoot,
          authCode: code,
          baseline: ServerCloudSyncRepository.payload(remote),
        ),
        ai: AiConfig(
          mode: 'cloud',
          cloudServerUrl: _webRoot,
          cloudAuthCode: code,
        ),
      );
      state = state.copyWith(
        db: next,
        clearUndo: true,
        syncStatus: SyncIndicatorStatus.ok,
        syncStatusText: '已授权',
      );
      _startSync();
      return null;
    } catch (_) {
      return '连接失败，请稍后再试';
    }
  }

  Future<bool> lockBrowser() async {
    if (!kIsWeb || _syncing) return false;
    if (_autoSyncTimer?.isActive == true ||
        state.syncStatus == SyncIndicatorStatus.error) {
      await syncNow();
    }
    if (!ref.mounted || state.syncStatus != SyncIndicatorStatus.ok) {
      return false;
    }
    state = state.copyWith(
      db: state.db.copyWith(sync: const SyncConfig(), ai: const AiConfig()),
      clearUndo: true,
    );
    _startSync();
    return true;
  }

  Future<void> _listenForChanges(String base, http.Client feed) async {
    bool active() => ref.mounted && identical(_feed, feed);
    var revision = -1;
    while (active()) {
      try {
        final signal = await feed
            .get(Uri.parse('$base/v1/changes?after=$revision'))
            .timeout(const Duration(seconds: 35));
        if (!active()) return;
        if (signal.statusCode == 404 || signal.statusCode == 401) {
          return;
        } // Legacy server uses polling.
        if (signal.statusCode != 200) throw const FormatException();
        final version = jsonDecode(signal.body)['revision'] as int;
        if (version == revision) continue;
        if (readOnly) {
          final response = await feed
              .get(Uri.parse('$base/v1/public'))
              .timeout(const Duration(seconds: 15));
          if (!active()) return;
          if (response.statusCode != 200) throw const FormatException();
          final data = jsonDecode(
            utf8.decode(response.bodyBytes),
          ) as Map<String, dynamic>;
          final db = HomeworkDb.fromJson(data);
          state = state.copyWith(
            db: state.db.copyWith(
              days: db.days,
              profiles: db.profiles,
              archived: db.archived,
              checkin: db.checkin,
            ),
            syncStatus: SyncIndicatorStatus.ok,
            syncStatusText: '实时查看',
            clearUndo: true,
          );
          revision = data['revision'] as int;
        } else {
          if (revision >= 0) await syncNow();
          revision = version;
        }
      } catch (_) {
        if (!active()) return;
        if (readOnly) {
          state = state.copyWith(
            syncStatus: SyncIndicatorStatus.error,
            syncStatusText: '正在重连',
          );
        }
        revision = -1;
        await Future<void>.delayed(const Duration(seconds: 4));
      }
    }
  }

  HomeworkRepository get _repo => ref.read(homeworkRepositoryProvider);
  CloudSyncRepository get _syncRepo => ref.read(cloudSyncRepositoryProvider);
  AiServiceRepository get _aiRepo => ref.read(aiServiceRepositoryProvider);

  @override
  HomeworkState build() {
    ref.onDispose(() {
      _feed?.close();
      _autoSyncTimer?.cancel();
      _checkinSaveTimer?.cancel();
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
    final epoch = _storageEpoch;
    final HomeworkDb db;
    try {
      db = await _repo.load();
      if (!ref.mounted || epoch != _storageEpoch) return;
    } catch (_) {
      ref.read(deviceUsageProvider).record(UsageEvent.loadFailed);
      rethrow;
    }

    final syncState = _computeInitialSyncStatus(db);
    final known = ref
        .read(themeLibraryProvider)
        .any((p) => p.id == db.prefs.theme);
    state = state.copyWith(
      db: known ? db : db.copyWith(prefs: db.prefs.copyWith(theme: 'light')),
      loaded: true,
      syncStatus: syncState.$1,
      syncStatusText: syncState.$2,
    );

    _startMidnightWatcher();
    _startSync();
    _scheduleAiOrderRefresh();
  }

  (SyncIndicatorStatus, String) _computeInitialSyncStatus(HomeworkDb db) {
    if (db.control.isActive) {
      return (SyncIndicatorStatus.pending, db.control.displayServiceTitle);
    }
    if (!db.sync.enabled || !db.sync.isConfigured) {
      return (SyncIndicatorStatus.off, db.sync.isConfigured ? '已暂停' : '未连接');
    }
    return (SyncIndicatorStatus.pending, '待同步');
  }

  Set<String> _populatedDates([HomeworkDb? targetDb]) {
    final d = targetDb ?? state.db;
    return <String>{
      for (final e in d.days.entries)
        if (e.value.values.any((list) => list.isNotEmpty)) e.key,
    };
  }

  void _startMidnightWatcher() {
    _midnightTimer?.cancel();
    _midnightTimer = Timer.periodic(AppConstants.midnightPollInterval, (_) {
      // M18: Adjust local clock using Central Control server clock offset when drift > 2m.
      final now = state.db.control.adjustedNow();
      final nowToday = ZuoyetieDateUtils.todayKey(now);
      if (nowToday != _lastKnownToday) {
        final oldToday = _lastKnownToday;
        final oldDefaultCheckin = ZuoyetieDateUtils.defaultCheckinDateKey(
          ZuoyetieDateUtils.parseKey(oldToday),
          _populatedDates(),
        );
        _lastKnownToday = nowToday;
        final newDefaultCheckin = ZuoyetieDateUtils.defaultCheckinDateKey(
          now,
          _populatedDates(),
        );
        // M9 + L2: Roll over both Board mode (today) and Check-in mode (recent homework day).
        if (!state.isCheckinMode && state.activeDate == oldToday) {
          _savedBoardDate = nowToday;
          state = state.copyWith(activeDate: nowToday);
        } else if (state.isCheckinMode &&
            (state.activeDate == oldDefaultCheckin ||
                state.activeDate == oldToday)) {
          _savedCheckinDate = newDefaultCheckin;
          state = state.copyWith(activeDate: newDefaultCheckin);
        }
        if (_savedCheckinDate == oldDefaultCheckin) {
          _savedCheckinDate = newDefaultCheckin;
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
    if (readOnly && triggerSync) return;
    final epoch = _storageEpoch;
    state = state.copyWith(
      db: nextDb,
      hotSubjectId: hotSubjectId,
      pendingUndo: undo,
      clearUndo: undo == null,
    );
    try {
      if (_remoteBoard && triggerSync) _triggerBoardSync(nextDb);
      await _saveBoard(nextDb);
      if (!ref.mounted || epoch != _storageEpoch) return;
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
      if (!_remoteBoard) _triggerBoardSync(nextDb);
      _scheduleAiOrderRefresh();
    }
  }

  void _triggerBoardSync(HomeworkDb nextDb) {
    final ext = ref.read(externalSyncHookProvider);
    if (ext != null) {
      ext.onBoardEdited(nextDb);
    } else if (nextDb.control.isManagedDevice || nextDb.prefs.autoSyncOnEdit) {
      _scheduleAutoSync();
    }
  }

  /// Updates user preferences atomically and persists them locally.
  Future<void> updatePrefs(
    UserPrefs Function(UserPrefs current) updater,
  ) async {
    final nextPrefs = updater(state.db.prefs);
    await _commit(state.db.copyWith(prefs: nextPrefs), triggerSync: false);
    if (nextPrefs.showAiOrder && nextPrefs.autoRefreshAiOrder) {
      _scheduleAiOrderRefresh();
    } else if (!nextPrefs.showAiOrder || !nextPrefs.autoRefreshAiOrder) {
      _aiOrderTimer?.cancel();
    }
  }

  /// Reloads the local disk repository into state (e.g. when Android switches
  /// from a remote class session back to offline local mode).
  Future<void> reloadLocalFromDisk() async {
    final epoch = ++_storageEpoch;
    _checkinSaveTimer?.cancel();
    final db = await _repo.load();
    if (!ref.mounted || epoch != _storageEpoch) return;
    _remoteBoard = false;
    _startMidnightWatcher();
    final syncState = _computeInitialSyncStatus(db);
    state = state.copyWith(
      db: db,
      loaded: true,
      syncStatus: syncState.$1,
      syncStatusText: syncState.$2,
      clearUndo: true,
    );
  }

  void setDate(String dateKey) {
    if (!ZuoyetieDateUtils.isValidDateKey(dateKey)) return;
    if (state.isCheckinMode) {
      _savedCheckinDate = dateKey;
    } else {
      _savedBoardDate = dateKey;
    }
    state = state.copyWith(activeDate: dateKey);
  }

  void setMode(BoardMode nextMode) {
    if (state.mode == nextMode) return;
    final now = state.db.control.adjustedNow();
    if (nextMode == BoardMode.checkin) {
      _savedBoardDate = state.activeDate;
      final targetDate =
          _savedCheckinDate ??
          ZuoyetieDateUtils.defaultCheckinDateKey(now, _populatedDates());
      state = state.copyWith(mode: BoardMode.checkin, activeDate: targetDate);
    } else {
      _savedCheckinDate = state.activeDate;
      final targetDate = _savedBoardDate ?? ZuoyetieDateUtils.todayKey(now);
      state = state.copyWith(mode: BoardMode.board, activeDate: targetDate);
    }
  }

  void goDefaultCheckinDate() {
    setDate(
      ZuoyetieDateUtils.defaultCheckinDateKey(
        state.db.control.adjustedNow(),
        _populatedDates(),
      ),
    );
  }

  /// Immediate in-memory update + debounced background write for ultra-smooth rapid seat tapping.
  void _commitCheckinFast(CheckinData nextCheckin) {
    if (readOnly) return;
    final nextDb = state.db.copyWith(checkin: nextCheckin);
    state = state.copyWith(db: nextDb);
    _checkinSaveTimer?.cancel();
    if (_remoteBoard) {
      _triggerBoardSync(nextDb);
      return;
    }
    final epoch = _storageEpoch;
    _checkinSaveTimer = Timer(const Duration(milliseconds: 280), () async {
      if (!ref.mounted) return;
      try {
        await _repo.save(state.db);
      } catch (_) {
        ref.read(deviceUsageProvider).record(UsageEvent.writeFailed);
      }
      if (ref.mounted && epoch == _storageEpoch) _triggerBoardSync(state.db);
    });
  }

  Future<void> updateSeatConfig(ClassSeatConfig config) async {
    final nextCheckin = state.db.checkin.copyWith(seatConfig: config);
    await _commit(state.db.copyWith(checkin: nextCheckin));
  }

  void toggleLeaveSeat(String dateKey, int seat) {
    _commitCheckinFast(state.db.checkin.toggleLeave(dateKey, seat));
  }

  void toggleMissingSeat(String dateKey, String itemId, int seat) {
    _commitCheckinFast(state.db.checkin.toggleMissing(dateKey, itemId, seat));
  }

  void clearMissingForItem(String dateKey, String itemId) {
    _commitCheckinFast(state.db.checkin.clearItemMissing(dateKey, itemId));
  }

  void registerCheckinItem(String dateKey, String itemId) {
    _commitCheckinFast(state.db.checkin.registerItem(dateKey, itemId));
  }

  void unregisterCheckinItem(String dateKey, String itemId) {
    _commitCheckinFast(state.db.checkin.unregisterItem(dateKey, itemId));
  }

  void clearLeaveForDay(String dateKey) {
    final rec = state.db.checkin.recordFor(dateKey);
    if (rec.leaveSeats.isEmpty) return;
    _commitCheckinFast(
      state.db.checkin.withDayRecord(
        dateKey,
        rec.copyWith(leaveSeats: const <int>[]),
      ),
    );
  }

  void shiftDate(int deltaDays) {
    setDate(ZuoyetieDateUtils.shiftKey(state.activeDate, deltaDays));
  }

  void goToday() {
    setDate(ZuoyetieDateUtils.todayKey());
  }

  Future<void> manageTheme(ThemePack pack, {bool remove = false}) async {
    if (state.db.control.isActive &&
        state.db.control.effectivePolicy.lockTheme) {
      throw const FormatException('界面主题已由集控锁定');
    }
    await ref.read(themeLibraryProvider.notifier)._update(pack, remove: remove);
    if (!remove) {
      await setTheme(pack.id);
    } else if (state.db.prefs.theme == pack.id) {
      await setTheme('light');
    }
  }

  Future<void> cycleTheme() async {
    if (state.db.control.isActive &&
        state.db.control.effectivePolicy.lockTheme) {
      return;
    }
    final packs = ref.read(themeLibraryProvider);
    final index = packs.indexWhere((p) => p.id == state.db.prefs.theme);
    await setTheme(packs[(index + 1) % packs.length].id);
  }

  Future<void> setTheme(String themeId, {bool bypassLock = false}) async {
    if (!bypassLock &&
        state.db.control.isActive &&
        state.db.control.effectivePolicy.lockTheme) {
      return;
    }
    if (!ref.read(themeLibraryProvider).any((p) => p.id == themeId)) {
      return;
    }
    await _commit(
      state.db.copyWith(prefs: state.db.prefs.copyWith(theme: themeId)),
      triggerSync: false,
    );
  }

  /// Called ONLY on slider release (`onChangeEnd`) or keyboard step, keeping drag 60fps.
  Future<void> setZoomScale(double scale, {bool bypassLock = false}) async {
    if (!bypassLock &&
        state.db.control.isActive &&
        state.db.control.effectivePolicy.lockScale) {
      return;
    }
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
    await clearDate(state.activeDate);
  }

  /// H3: Clears homework ONLY for the specified valid YYYY-MM-DD date key.
  Future<void> clearDate(String dateKey) async {
    if (!ZuoyetieDateUtils.isValidDateKey(dateKey)) return;
    final count = state.db.totalCountForDate(dateKey);
    if (count == 0) return;
    final prev = state.db;
    final nextDays = _cloneDays(prev.days)..remove(dateKey);
    await _commit(
      prev.copyWith(days: nextDays),
      undo: UndoSnapshot(label: '已清空 $dateKey 共 $count 条作业', previousDb: prev),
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
    if (state.db.control.isActive &&
        state.db.control.effectivePolicy.lockSubjects) {
      return;
    }
    await _commit(next);
  }

  Future<void> saveProfile(SubjectProfile p) async {
    if (state.db.control.isActive &&
        state.db.control.effectivePolicy.lockSubjects) {
      return;
    }
    final db = state.db;
    if (db.allSubjects.any((s) => s.id != p.id && s.name == p.name)) {
      throw ArgumentError('已存在同名科目');
    }
    await _commit(
      db.copyWith(profiles: {...db.profiles, p.id: p}, aiOrder: const {}),
    );
  }

  Future<void> archiveSubject(String id, bool remove) async {
    if (state.db.control.isActive &&
        state.db.control.effectivePolicy.lockSubjects) {
      return;
    }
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
    await saveStylesBatch(<String>[id], style, theme);
  }

  Future<void> saveStylesBatch(
    List<String> ids,
    CardStyle? style,
    String? theme,
  ) async {
    if (ids.isEmpty) return;
    if (state.db.control.isActive &&
        (state.db.control.effectivePolicy.lockCardStyles ||
            !state.db.control.effectivePolicy.allowCardStudio)) {
      return;
    }
    final db = state.db;
    final styles = {...db.styles};
    final bg = {...db.cardBg};
    for (final id in ids) {
      styles.remove(id);
      bg.remove(id);
      if (style != null) styles[id] = style;
      if (theme != null) bg[id] = CardBgConfig(on: 1, theme: theme);
    }
    await _commit(db.copyWith(styles: styles, cardBg: bg), triggerSync: false);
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

  Future<void> flushPendingWrites() {
    _checkinSaveTimer?.cancel();
    return _saveBoard(state.db);
  }

  Future<void> updateSyncConfig(SyncConfig config) async {
    if (state.db.control.isActive) return; // Managed by Central Control
    final nextDb = state.db.copyWith(sync: config);
    final status = _computeInitialSyncStatus(nextDb);
    state = state.copyWith(syncStatus: status.$1, syncStatusText: status.$2);
    await _commit(nextDb, triggerSync: false);
    _startSync();
  }

  Future<void> updateAiConfig(AiConfig config) async {
    if (state.db.control.isActive) return; // Managed by Central Control
    await _commit(state.db.copyWith(ai: config), triggerSync: false);
    _scheduleAiOrderRefresh();
  }

  Future<void> updateCentralControlConfig(
    CentralControlConfig config, {
    bool resetSyncBaseline = false,
    bool clearLocalHomeworkFirst = false,
  }) async {
    var nextDb = state.db.copyWith(
      control: config,
      days: clearLocalHomeworkFirst
          ? const <String, Map<String, List<HomeworkItem>>>{}
          : state.db.days,
      checkin: clearLocalHomeworkFirst ? const CheckinData() : state.db.checkin,
      sync: resetSyncBaseline
          ? state.db.sync.copyWith(baseline: const <String, dynamic>{})
          : state.db.sync,
    );
    if (config.isActive) {
      nextDb = _applyPolicyToDb(nextDb, config.effectivePolicy);
    } else if (nextDb.localCardStylesBackup != null) {
      // A2: Restore classroom's own card styles automatically upon unenrolling!
      nextDb = nextDb.copyWith(
        styles: nextDb.localCardStylesBackup!,
        clearLocalCardStylesBackup: true,
      );
    }
    final status = _computeInitialSyncStatus(nextDb);
    state = state.copyWith(syncStatus: status.$1, syncStatusText: status.$2);
    await _commit(nextDb, triggerSync: false);
    _startSync();
    _scheduleAiOrderRefresh();
  }

  HomeworkDb _applyPolicyToDb(HomeworkDb db, CentralPolicy policy) {
    var prefs = db.prefs;
    final before = state.db.control.effectivePolicy;
    final initial =
        !state.db.control.isActive ||
        state.db.control.deviceToken != db.control.deviceToken;
    final availableThemeIds = {
      ...ThemePack.builtInIds,
      ...ref.read(themeLibraryProvider).map((p) => p.id),
    };
    if ((initial || policy.lockTheme || policy.theme != before.theme) &&
        availableThemeIds.contains(policy.theme)) {
      prefs = prefs.copyWith(theme: policy.theme);
    }
    if (policy.scale != null &&
        (initial || policy.lockScale || policy.scale != before.scale)) {
      prefs = prefs.copyWith(scale: policy.scale!);
    }
    if (policy.startupWindow.isNotEmpty &&
        (initial ||
            policy.lockStartupWindow ||
            policy.startupWindow != before.startupWindow)) {
      final sw = StartupWindow.values.firstWhere(
        (v) => v.name == policy.startupWindow,
        orElse: () => prefs.startupWindow,
      );
      prefs = prefs.copyWith(startupWindow: sw);
    }
    if (policy.autoStart != null) {
      prefs = prefs.copyWith(autoStart: policy.autoStart!);
    }
    var checkin = db.checkin;
    if (policy.seatCount != null || policy.excludedSeats != null) {
      checkin = checkin.copyWith(
        seatConfig: checkin.seatConfig.copyWith(
          seatCount: policy.seatCount ?? checkin.seatConfig.seatCount,
          excludedSeats:
              policy.excludedSeats ?? checkin.seatConfig.excludedSeats,
        ),
      );
    }

    // M5: Apply managed subjects pushed from Central Control
    var profiles = db.profiles;
    final archived = {...db.archived};
    if (policy.managedSubjects != null && policy.managedSubjects!.isNotEmpty) {
      final merged = Map<String, SubjectProfile>.from(profiles);
      final previousIds =
          before.managedSubjects
              ?.map((e) => e['id'])
              .whereType<String>()
              .toSet() ??
          <String>{};
      final desired = policy.managedSubjects ?? const <Map<String, dynamic>>[];
      for (final id in previousIds.difference(
        desired.map((e) => e['id']).whereType<String>().toSet(),
      )) {
        if (db.days.values.any((day) => day.containsKey(id))) {
          archived.add(id); // Preserve the name and all historical work.
        } else {
          merged.remove(id);
          archived.remove(id);
        }
      }
      for (final raw in desired) {
        final parsed = SubjectProfile.parse(raw);
        if (parsed != null) {
          merged[parsed.id] = parsed;
          archived.remove(parsed.id);
        }
      }
      profiles = merged;
    }

    // M5: Apply managed quick words pushed from Central Control (or withdraw previously managed keys when cleared to null)
    var words = db.words;
    if (policy.managedWords == null && before.managedWords != null) {
      final merged = Map<String, List<String>>.from(words);
      for (final id in before.managedWords!.keys) {
        merged.remove(id);
      }
      words = merged;
    } else if (policy.managedWords != null &&
        (initial ||
            jsonEncode(policy.managedWords) !=
                jsonEncode(before.managedWords))) {
      final merged = Map<String, List<String>>.from(words);
      for (final id in before.managedWords?.keys ?? const <String>[]) {
        merged.remove(id);
      }
      for (final e in policy.managedWords!.entries) {
        if (e.value.isNotEmpty) {
          merged[e.key] = List<String>.from(e.value);
        }
      }
      words = merged;
    }

    // A2 / M13: Flexible holiday/school card style preset with automatic
    // backup of classroom's own styles and automatic restore when cleared!
    var styles = db.styles;
    var backup = db.localCardStylesBackup;
    var clearBackup = false;
    final presetId = policy.cardStylePreset.trim();
    final presetChanged =
        !state.db.control.isActive ||
        before.cardStylePreset != policy.cardStylePreset ||
        jsonEncode(before.cardStyleCustom) !=
            jsonEncode(policy.cardStyleCustom);
    if (presetId.isNotEmpty && presetChanged) {
      final CardStyle? targetStyle =
          presetId == 'custom' && policy.cardStyleCustom != null
          ? CardStyle.fromJson(policy.cardStyleCustom)
          : CardStyle.presetById(presetId);
      if (targetStyle != null) {
        backup ??= Map<String, CardStyle>.from(db.styles);
        final allSubjectIds = <String>{
          for (final s in kSubjects) s.id,
          ...profiles.keys,
        };
        styles = <String, CardStyle>{
          for (final sid in allSubjectIds) sid: targetStyle,
        };
      }
    } else if (presetId.isEmpty && backup != null) {
      styles = Map<String, CardStyle>.from(backup);
      clearBackup = true;
    }

    return db.copyWith(
      prefs: prefs,
      checkin: checkin,
      profiles: profiles,
      archived: archived,
      words: words,
      styles: styles,
      localCardStylesBackup: clearBackup ? null : backup,
      clearLocalCardStylesBackup: clearBackup,
    );
  }

  Future<void> updateUpdatePrefs(UpdatePrefs prefs) async {
    await _commit(state.db.copyWith(update: prefs), triggerSync: false);
  }

  Future<void> hideVoiceTip() => _commit(
    state.db.copyWith(prefs: state.db.prefs.copyWith(hideVoiceTip: true)),
    triggerSync: false,
  );

  Future<void> setShowAiOrder(bool enabled) async {
    await _commit(
      state.db.copyWith(
        prefs: state.db.prefs.copyWith(showAiOrder: enabled),
        clearAiHidden: true,
      ),
      triggerSync: false,
    );
    if (enabled) {
      _scheduleAiOrderRefresh();
    } else {
      _aiOrderTimer?.cancel();
    }
  }

  Future<void> hideAiOrderToday() => setShowAiOrder(false);

  Future<void> setNotePresets(List<String>? presets) async {
    if (presets == null) {
      await _commit(
        state.db.copyWith(
          prefs: state.db.prefs.copyWith(clearCustomNotePresets: true),
        ),
        triggerSync: false,
      );
      return;
    }
    final cleaned = UserPrefs.normalizeNotePresets(presets);
    await _commit(
      state.db.copyWith(
        prefs: state.db.prefs.copyWith(customNotePresets: cleaned),
      ),
      triggerSync: false,
    );
  }

  /// Safely merges or replaces date buckets pulled by a custom plugin sync provider.
  Future<int> applyPluginSyncedDays(
    Map<String, dynamic> rawDays, {
    bool replaceMatchedDates = true,
  }) async {
    if (readOnly) throw const FormatException('当前为只读模式');
    // A partial parse followed by date replacement would silently delete the
    // other subjects. Validate the entire response before the first write.
    final parsed = <String, Map<String, List<HomeworkItem>>>{};
    for (final entry in rawDays.entries) {
      final day = entry.value;
      if (!ZuoyetieDateUtils.isValidDateKey(entry.key) ||
          day is! Map ||
          day.isEmpty) {
        throw const FormatException('同步日期或作业格式无效');
      }
      final subjects = <String, List<HomeworkItem>>{};
      final seen = <String>{};
      for (final subject in day.entries) {
        final id = subject.key;
        final items = subject.value;
        if (id is! String ||
            state.db.subject(id) == null ||
            items is! List ||
            items.isEmpty) {
          throw const FormatException('同步数据含未知科目或空列表');
        }
        final list = <HomeworkItem>[];
        for (final raw in items) {
          final item = HomeworkItem.fromJson(raw);
          if (item == null ||
              !seen.add(item.id) ||
              raw['id'] is! String ||
              (raw['id'] as String).trim().isEmpty ||
              raw['book'] is! String) {
            throw const FormatException('同步作业内容无效或编号重复');
          }
          list.add(item);
        }
        subjects[id] = list;
      }
      parsed[entry.key] = subjects;
    }
    if (parsed.isEmpty) return 0;
    final nextDays = _cloneDays(state.db.days);
    var changedCount = 0;
    for (final dEntry in parsed.entries) {
      if (replaceMatchedDates) {
        nextDays[dEntry.key] = <String, List<HomeworkItem>>{
          for (final sEntry in dEntry.value.entries)
            sEntry.key: List<HomeworkItem>.from(sEntry.value),
        };
        for (final list in dEntry.value.values) {
          changedCount += list.length;
        }
      } else {
        final dayMap = nextDays.putIfAbsent(
          dEntry.key,
          () => <String, List<HomeworkItem>>{},
        );
        for (final sEntry in dEntry.value.entries) {
          final list = dayMap.putIfAbsent(sEntry.key, () => <HomeworkItem>[]);
          for (final item in sEntry.value) {
            final idx = list.indexWhere((e) => e.id == item.id);
            if (idx >= 0) {
              list[idx] = item;
            } else {
              list.add(item);
            }
            changedCount++;
          }
        }
      }
    }
    await _commit(state.db.copyWith(days: nextDays));
    if (ref.mounted) _scheduleAiOrderRefresh();
    return changedCount;
  }

  void _startSync() {
    _autoSyncTimer?.cancel();
    _pollTimer?.cancel();
    _feed?.close();
    _feed = null;
    if (ref.read(externalSyncHookProvider) != null) return;
    final control = state.db.control;
    if (kIsWeb ||
        (!control.isActive &&
            state.db.sync.enabled &&
            !state.db.sync.isWebDavMode &&
            state.db.sync.isConfigured)) {
      final client = _feed = http.Client();
      if (readOnly) state = state.copyWith(syncStatusText: '连接中');
      unawaited(
        _listenForChanges(kIsWeb ? _webRoot : state.db.sync.serverUrl, client),
      );
    }
    if (!state.db.isEffectiveSyncActive) return;
    final pollSec = control.isActive
        ? control.effectivePolicy.syncIntervalSec.clamp(5, 300)
        : 30;
    _pollTimer = Timer.periodic(
      Duration(seconds: pollSec),
      (_) => unawaited(syncNow()),
    );
    unawaited(syncNow());
  }

  void _scheduleAutoSync() {
    if (!state.db.isEffectiveSyncActive) return;
    state = state.copyWith(
      syncStatus: SyncIndicatorStatus.pending,
      syncStatusText: '待同步',
    );
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer(
      kIsWeb ? const Duration(milliseconds: 120) : AppConstants.autoSyncDelay,
      () => unawaited(syncNow()),
    );
  }

  Future<void> syncNow() async {
    if (_remoteBoard) return;
    final sent = state.db;
    if (!sent.isEffectiveSyncActive) return;
    if (_syncing) {
      _scheduleAutoSync();
      return;
    }
    _syncing = true;
    _autoSyncTimer?.cancel();
    state = state.copyWith(
      syncStatus: SyncIndicatorStatus.syncing,
      syncStatusText: sent.control.isActive ? '集控同步中' : '同步中',
    );
    try {
      final result = await _syncRepo.synchronize(sent);
      if (!ref.mounted ||
          (!identical(sent.sync, state.db.sync) &&
              !identical(sent.control, state.db.control))) {
        return;
      }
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
      final okLabel = current.control.isActive
          ? current.control.displayServiceTitle
          : (current.sync.isWebDavMode ? 'WebDAV 已同步' : '已同步');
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
          syncStatusText: okLabel,
        );
        await _repo.save(next);
      } else {
        state = state.copyWith(
          db: next,
          syncStatus: SyncIndicatorStatus.ok,
          syncStatusText: okLabel,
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
    if (!db.prefs.showAiOrder || !db.prefs.autoRefreshAiOrder) return;
    if (!db.isAiReady('llm')) return;
    final dayMap = db.dayMap(dk);
    final activeSubjects = dayMap.length;
    final total = db.totalCountForDate(dk);
    if (activeSubjects > 5 || total < 2) return;
    final sig = db.signatureForDate(dk);
    if (db.aiOrder[dk]?.sig == sig) return;

    _aiOrderTimer = Timer(AppConstants.aiOrderDebounce, () async {
      if (!ref.mounted) return;
      final freshDb = state.db;
      if (!freshDb.prefs.showAiOrder ||
          !freshDb.prefs.autoRefreshAiOrder ||
          !freshDb.isAiReady('llm')) {
        return;
      }
      final cached = await _aiRepo.generateDailyOrder(
        config: freshDb.ai,
        db: freshDb,
        dateKey: dk,
      );
      if (!ref.mounted ||
          cached == null ||
          !state.db.prefs.showAiOrder ||
          !state.db.prefs.autoRefreshAiOrder) {
        return;
      }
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

  /// M24: Imports historical homework JSON directly from a legacy Gitee sync
  /// repository (supports both public repos and private repos with access token).
  Future<int> importFromGiteeRepo({
    required String owner,
    required String repo,
    String branch = 'master',
    String filePath = 'data.json',
    String token = '',
    http.Client? client,
  }) async {
    final cleanOwner = owner.trim();
    final cleanRepo = repo.trim();
    final cleanPath = filePath.trim().replaceFirst(RegExp(r'^/+'), '');
    final cleanBranch = branch.trim().isEmpty ? 'master' : branch.trim();
    if (cleanOwner.isEmpty || cleanRepo.isEmpty || cleanPath.isEmpty) {
      throw ArgumentError('请完整填写 Gitee 用户名、仓库名和文件路径');
    }
    final encodedPath = cleanPath.split('/').map(Uri.encodeComponent).join('/');
    final uri =
        Uri.parse(
          'https://gitee.com/api/v5/repos/${Uri.encodeComponent(cleanOwner)}/${Uri.encodeComponent(cleanRepo)}/contents/$encodedPath',
        ).replace(
          queryParameters: <String, String>{
            'ref': cleanBranch,
            if (token.trim().isNotEmpty) 'access_token': token.trim(),
          },
        );
    final httpClient = client ?? http.Client();
    try {
      final res = await httpClient
          .get(uri)
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw Exception('拉取 Gitee 备份失败（HTTP ${res.statusCode}），请核对仓库信息与令牌');
      }
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map<String, dynamic> || body['content'] is! String) {
        throw Exception('Gitee 返回内容不含有效 JSON 文件');
      }
      final rawB64 = (body['content'] as String).replaceAll(RegExp(r'\s+'), '');
      final rawJson = utf8.decode(base64Decode(rawB64));
      final beforeDays = state.db.days.length;
      await importJsonData(rawJson);
      final afterDays = state.db.days.length;
      return (afterDays - beforeDays).clamp(0, 99999);
    } finally {
      if (client == null) httpClient.close();
    }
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
    if (!state.db.prefs.rememberRecentPages) return src;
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
