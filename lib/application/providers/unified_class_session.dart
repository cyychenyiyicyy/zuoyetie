import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/constants/subjects.dart';
import '../../core/theme/theme_pack.dart';
import '../../core/theme/zuoyetie_tokens.dart';
import '../../data/repositories/server_cloud_sync_repository.dart';
import '../../domain/entities/card_style.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/subject_profile.dart';
import 'homework_controller.dart';

class UnifiedClassItem {
  const UnifiedClassItem({
    required this.id,
    required this.slug,
    required this.name,
    this.grade = '',
    this.publicRead = true,
  });

  final String id;
  final String slug;
  final String name;
  final String grade;
  final bool publicRead;

  factory UnifiedClassItem.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return UnifiedClassItem(
      id: (m['id'] ?? '').toString(),
      slug: (m['slug'] ?? m['id'] ?? '').toString(),
      name: (m['name'] ?? '班级').toString(),
      grade: (m['grade'] ?? '').toString(),
      publicRead: m['publicRead'] != false,
    );
  }
}

class UnifiedSessionState {
  const UnifiedSessionState({
    this.serverUrl = '',
    this.orgName = '作业帖',
    this.orgSubtitle = '',
    this.classes = const <UnifiedClassItem>[],
    this.activeClassId = '',
    this.activeClassSlug = '',
    this.activeClassName = '',
    this.sessionToken = '',
    this.role = 'public', // 'public' | 'read' | 'edit'
    this.editable = false,
    this.needsAuth = false,
    this.legacyV1 = false,
    this.sseConnected = false,
    this.loading = false,
    this.error = '',
    this.revision = 0,
  });

  final String serverUrl;
  final String orgName;
  final String orgSubtitle;
  final List<UnifiedClassItem> classes;
  final String activeClassId;
  final String activeClassSlug;
  final String activeClassName;
  final String sessionToken;
  final String role;
  final bool editable;
  final bool needsAuth;
  final bool legacyV1;
  final bool sseConnected;
  final bool loading;
  final String error;
  final int revision;

  bool get isAuthenticated =>
      role == 'read' || role == 'edit' || sessionToken.isNotEmpty;

  UnifiedSessionState copyWith({
    String? serverUrl,
    String? orgName,
    String? orgSubtitle,
    List<UnifiedClassItem>? classes,
    String? activeClassId,
    String? activeClassSlug,
    String? activeClassName,
    String? sessionToken,
    String? role,
    bool? editable,
    bool? needsAuth,
    bool? legacyV1,
    bool? sseConnected,
    bool? loading,
    String? error,
    int? revision,
  }) {
    return UnifiedSessionState(
      serverUrl: serverUrl ?? this.serverUrl,
      orgName: orgName ?? this.orgName,
      orgSubtitle: orgSubtitle ?? this.orgSubtitle,
      classes: classes ?? this.classes,
      activeClassId: activeClassId ?? this.activeClassId,
      activeClassSlug: activeClassSlug ?? this.activeClassSlug,
      activeClassName: activeClassName ?? this.activeClassName,
      sessionToken: sessionToken ?? this.sessionToken,
      role: role ?? this.role,
      editable: editable ?? this.editable,
      needsAuth: needsAuth ?? this.needsAuth,
      legacyV1: legacyV1 ?? this.legacyV1,
      sseConnected: sseConnected ?? this.sseConnected,
      loading: loading ?? this.loading,
      error: error ?? this.error,
      revision: revision ?? this.revision,
    );
  }
}

/// Optional persistence callback so Android or Web can remember serverUrl,
/// activeClassId, and sessionToken across app restarts.
typedef SessionPersistCallback = Future<void> Function({
  required String serverUrl,
  required String classId,
  required String classSlug,
  required String token,
  required String role,
});

final unifiedSessionPersistProvider = Provider<SessionPersistCallback?>(
  (ref) => null,
);

/// Optional custom http.Client factory (e.g. BrowserClient(withCredentials: true) on Web).
final unifiedHttpClientFactoryProvider = Provider<http.Client Function()>(
  (ref) => http.Client.new,
);

/// Optional single-use JSON prefetch resolver (e.g. parallel API prefetch from web/index.html).
typedef InitialPrefetchResolver =
    Future<Map<String, dynamic>?> Function(String kind, String refKey);

final unifiedInitialPrefetchProvider = Provider<InitialPrefetchResolver?>(
  (ref) => null,
);

final unifiedClassSessionProvider =
    NotifierProvider<UnifiedClassSessionController, UnifiedSessionState>(
      UnifiedClassSessionController.new,
    );

class UnifiedClassSessionController extends Notifier<UnifiedSessionState> {
  http.Client? _client;
  http.Client? _sseClient;
  Timer? _pushTimer;
  Timer? _pollTimer;
  int _boardRequestSeq = 0;
  int _epoch = 0;
  bool _refreshQueued = false;
  Future<void> _persistQueue = Future.value();
  bool _current(int epoch) => ref.mounted && epoch == _epoch;

  void _resetSession() {
    ++_epoch;
    ++_boardRequestSeq;
    _stopLiveSync();
    _pushTimer?.cancel();
    _pendingPushDb = null;
    _pushing = _refreshQueued = false;
    _conflictRetries = 0;
    _baseline = const {};
    ref.read(themeLibraryProvider.notifier).setSessionTheme(null);
    ref.read(homeworkControllerProvider.notifier).beginRemoteBoard();
  }

  int _sseEpoch = 0;
  int _conflictRetries = 0;
  bool _pushing = false;
  HomeworkDb? _pendingPushDb;
  Map<String, dynamic> _baseline = const <String, dynamic>{};

  http.Client get _http =>
      _client ??= ref.read(unifiedHttpClientFactoryProvider)();

  @override
  UnifiedSessionState build() {
    ref.onDispose(() {
      _pushTimer?.cancel();
      _pollTimer?.cancel();
      _sseClient?.close();
      _client?.close();
    });
    return const UnifiedSessionState();
  }

  static String normalizeBase(String raw) =>
      raw.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _authHeaders({bool json = false}) => <String, String>{
    if (state.sessionToken.isNotEmpty)
      'Authorization': 'Bearer ${state.sessionToken}',
    if (json) 'Content-Type': 'application/json',
    'Cache-Control': 'no-store',
  };

  /// Bootstraps connection to a Central Control v2 (or legacy v1) server.
  Future<void> connect({
    required String serverUrl,
    String preferredClass = '',
    String savedToken = '',
    String savedRole = 'public',
    String qrTicket = '',
  }) async {
    final base = normalizeBase(serverUrl);
    if (base.isEmpty) return;
    _resetSession();
    final epoch = _epoch;
    state = UnifiedSessionState(
      serverUrl: base,
      sessionToken: savedToken,
      role: 'public',
      editable: false,
      loading: true,
      error: '',
      needsAuth: false,
    );

    if (qrTicket.trim().isNotEmpty) {
      try {
        await redeemQrTicket(qrTicket.trim(), baseOverride: base);
        return;
      } catch (e) {
        if (!_current(epoch)) return;
        state = state.copyWith(
          loading: false,
          needsAuth: true,
          error: '二维码已失效，请重新扫码或输入通行码',
        );
        return;
      }
    }

    try {
      Map<String, dynamic>? raw;
      if (savedToken.isEmpty) {
        raw = await ref
            .read(unifiedInitialPrefetchProvider)
            ?.call('classes', '');
        if (!_current(epoch)) return;
      }
      if (raw == null) {
        final clsRes = await _http
            .get(
              Uri.parse('$base/api/v1/public/classes'),
              headers: _authHeaders(),
            )
            .timeout(const Duration(seconds: 12));
        if (!_current(epoch)) return;
        if (clsRes.statusCode == 200) {
          final decoded = jsonDecode(utf8.decode(clsRes.bodyBytes));
          if (decoded is Map<String, dynamic>) raw = decoded;
        }
      }
      if (raw != null) {
        final org = raw['org'] is Map
            ? Map<String, dynamic>.from(raw['org'] as Map)
            : const <String, dynamic>{};
        final list = (raw['classes'] as List? ?? const [])
            .map(UnifiedClassItem.fromJson)
            .where((c) => c.id.isNotEmpty)
            .toList();
        final sess = raw['session'] is Map
            ? Map<String, dynamic>.from(raw['session'] as Map)
            : null;
        final cookieClassId = (sess?['classId'] ?? '').toString();
        final cookieRole = (sess?['role'] ?? '').toString();

        var nextRole = state.role;
        const nextEditable = false;
        if (cookieRole == 'edit' || cookieRole == 'read') {
          nextRole = cookieRole;
        }

        String targetRef = preferredClass.trim();
        if (targetRef.isEmpty && cookieClassId.isNotEmpty) {
          targetRef = cookieClassId;
        }
        if (targetRef.isEmpty && list.isNotEmpty) {
          targetRef = list.first.id;
        }

        state = state.copyWith(
          orgName: (org['name'] ?? '作业帖').toString(),
          orgSubtitle: (org['subtitle'] ?? '').toString(),
          classes: list,
          role: nextRole,
          editable: nextEditable,
          legacyV1: false,
          loading: false,
        );

        if (targetRef.isNotEmpty) {
          await selectClass(targetRef);
        } else {
          state = state.copyWith(needsAuth: true, loading: false);
          _syncControllerReady();
        }
        return;
      }
    } catch (_) {
      // Fall through to legacy v1 check
    }

    // Legacy v1 fallback
    if (_current(epoch)) await _connectLegacyV1(base);
  }

  Future<void> _connectLegacyV1(String base) async {
    final epoch = _epoch;
    try {
      final res = await _http
          .get(Uri.parse('$base/v1/public'), headers: _authHeaders())
          .timeout(const Duration(seconds: 12));
      if (!_current(epoch)) return;
      if (res.statusCode == 200) {
        final raw = jsonDecode(utf8.decode(res.bodyBytes));
        if (raw is Map<String, dynamic>) {
          if (raw['days'] is! Map) throw const FormatException();
          final remote = HomeworkDb.fromJson(raw);
          _baseline = ServerCloudSyncRepository.payload(remote);
          final cur = ref.read(homeworkControllerProvider).db;
          ref
              .read(homeworkControllerProvider.notifier)
              .applyExternalSnapshot(
                db: cur.copyWith(
                  days: remote.days,
                  profiles: remote.profiles,
                  archived: remote.archived,
                  checkin: remote.checkin,
                ),
                syncStatus: SyncIndicatorStatus.ok,
                syncStatusText: '只读预览',
              );
          state = state.copyWith(
            legacyV1: true,
            revision: (raw['revision'] as int?) ?? 0,
            loading: false,
            needsAuth: false,
            error: '',
          );
          return;
        }
      }
      state = state.copyWith(
        legacyV1: true,
        loading: false,
        needsAuth: true,
        error: '需要输入授权码访问',
      );
      _syncControllerReady();
    } catch (_) {
      if (!_current(epoch)) return;
      state = state.copyWith(loading: false, error: '无法连接服务器，请检查网络或地址');
      _syncControllerReady();
    }
  }

  void _syncControllerReady() {
    final hw = ref.read(homeworkControllerProvider);
    if (!hw.loaded) {
      ref
          .read(homeworkControllerProvider.notifier)
          .applyExternalSnapshot(
            db: hw.db,
            syncStatus: SyncIndicatorStatus.off,
            syncStatusText: state.needsAuth ? '待解锁' : '离线',
          );
    }
  }

  /// Redeems a single-use `#qr=zt_qr_...` passwordless mobile handoff ticket.
  Future<void> redeemQrTicket(String ticket, {String? baseOverride}) async {
    final epoch = _epoch;
    final base = normalizeBase(baseOverride ?? state.serverUrl);
    if (base.isEmpty || ticket.isEmpty) return;
    final res = await _http
        .post(
          Uri.parse('$base/api/v1/public/mobile-qr/redeem'),
          headers: const <String, String>{'Content-Type': 'application/json'},
          body: jsonEncode(<String, String>{'ticket': ticket}),
        )
        .timeout(const Duration(seconds: 12));
    if (!_current(epoch)) return;
    final body = _decodeMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception((body['error'] ?? '二维码已失效，请重新扫码').toString());
    }
    final tok = (body['token'] ?? '').toString();
    final role = (body['role'] ?? 'read').toString();
    final clsId = (body['classId'] ?? '').toString();
    final clsSlug = (body['classSlug'] ?? clsId).toString();
    final clsName = (body['className'] ?? '班级').toString();

    if (tok.isEmpty || clsId.isEmpty) throw const FormatException();
    final nextClasses = List<UnifiedClassItem>.from(state.classes);
    if (clsId.isNotEmpty && !nextClasses.any((c) => c.id == clsId)) {
      nextClasses.insert(
        0,
        UnifiedClassItem(
          id: clsId,
          slug: clsSlug,
          name: clsName,
          publicRead: false,
        ),
      );
    }

    state = state.copyWith(
      serverUrl: base,
      classes: nextClasses,
      activeClassId: clsId,
      activeClassSlug: clsSlug,
      activeClassName: clsName,
      sessionToken: tok,
      role: role,
      editable: body['editable'] == true || role == 'edit',
      needsAuth: false,
      error: '',
    );
    await selectClass(clsId);
  }

  /// Unlocks either the current class or any class matching readCode / editCode.
  Future<String?> unlockWithCode(String rawCode) async {
    final epoch = _epoch;
    final code = rawCode.trim();
    if (code.isEmpty) return '请输入班级访问码或编辑码';
    final base = state.serverUrl;
    if (base.isEmpty) return '请先配置服务器地址';

    // Support pasting full QR URL directly on mobile/Android!
    final qrMatch = RegExp(r'(?:[#?&]qr=)(zt_qr_[A-Za-z0-9_-]+)')
        .firstMatch(code);
    if (qrMatch != null) {
      try {
        await redeemQrTicket(qrMatch.group(1)!);
        return null;
      } catch (e) {
        return e.toString().replaceFirst('Exception: ', '');
      }
    }

    if (state.legacyV1) {
      try {
        final res = await _http
            .get(
              Uri.parse('$base/v1/homework'),
              headers: <String, String>{'Authorization': 'Bearer $code'},
            )
            .timeout(const Duration(seconds: 12));
        if (!_current(epoch)) return '连接已切换';
        if (res.statusCode != 200) return '授权码无效';
        final raw = _decodeMap(res.bodyBytes);
        if (raw['days'] is! Map || raw['revision'] is! int) return '看板数据无效';
        final remote = HomeworkDb.fromJson(raw);
        _baseline = ServerCloudSyncRepository.payload(remote);
        state = state.copyWith(
          sessionToken: code,
          revision: raw['revision'] as int,
          role: 'edit',
          editable: true,
          needsAuth: false,
          error: '',
        );
        final cur = ref.read(homeworkControllerProvider).db;
        ref
            .read(homeworkControllerProvider.notifier)
            .applyExternalSnapshot(
              db: cur.copyWith(
                days: remote.days,
                profiles: remote.profiles,
                archived: remote.archived,
                checkin: remote.checkin,
              ),
              syncStatus: SyncIndicatorStatus.ok,
              syncStatusText: '已授权编辑',
            );
        await _persistSession();
        return null;
      } catch (_) {
        return '连接失败，请稍后重试';
      }
    }

    try {
      final url = state.activeClassId.isNotEmpty
          ? '$base/api/v1/public/classes/${Uri.encodeComponent(state.activeClassId)}/unlock'
          : '$base/api/v1/public/unlock-by-code';
      var res = await _http
          .post(
            Uri.parse(url),
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(<String, String>{'code': code}),
          )
          .timeout(const Duration(seconds: 12));
      if (!_current(epoch)) return '连接已切换';
      // If active class didn't match, try global unlock-by-code so entering another class's code jumps straight there!
      if ((res.statusCode == 401 || res.statusCode == 404) &&
          state.activeClassId.isNotEmpty) {
        res = await _http
            .post(
              Uri.parse('$base/api/v1/public/unlock-by-code'),
              headers: const <String, String>{
                'Content-Type': 'application/json',
              },
              body: jsonEncode(<String, String>{'code': code}),
            )
            .timeout(const Duration(seconds: 12));
      }
      if (!_current(epoch)) return '连接已切换';
      final body = _decodeMap(res.bodyBytes);
      if (res.statusCode != 200) {
        return (body['error'] ?? '通行码不正确，请检查后重试').toString();
      }
      final tok = (body['token'] ?? '').toString();
      final role = (body['role'] ?? 'read').toString();
      final clsId = (body['classId'] ?? state.activeClassId).toString();
      final clsSlug = (body['classSlug'] ?? clsId).toString();
      final clsName = (body['className'] ?? state.activeClassName).toString();

      if (tok.isEmpty || clsId.isEmpty) return '班级授权信息无效';
      final nextClasses = List<UnifiedClassItem>.from(state.classes);
      if (clsId.isNotEmpty && !nextClasses.any((c) => c.id == clsId)) {
        nextClasses.insert(
          0,
          UnifiedClassItem(
            id: clsId,
            slug: clsSlug,
            name: clsName,
            publicRead: false,
          ),
        );
      }

      state = state.copyWith(
        classes: nextClasses,
        activeClassId: clsId,
        activeClassSlug: clsSlug,
        activeClassName: clsName,
        sessionToken: tok,
        role: role,
        editable: body['editable'] == true || role == 'edit',
        needsAuth: false,
        error: '',
      );
      await selectClass(clsId);
      return null;
    } catch (_) {
      return '网络异常，请稍后再试';
    }
  }

  Future<void> logout() async {
    final base = state.serverUrl;
    final headers = _authHeaders();
    _resetSession();
    final epoch = _epoch;
    state = state.copyWith(
      role: 'public',
      editable: false,
      sessionToken: '',
      loading: true,
    );
    if (base.isNotEmpty && !state.legacyV1) {
      try {
        await _http
            .post(Uri.parse('$base/api/v1/public/logout'), headers: headers)
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
    if (!_current(epoch)) return;
    state = state.copyWith(
      loading: false,
      sessionToken: '',
      role: 'public',
      editable: false,
    );
    await _persistSession();
    if (!_current(epoch)) return;
    if (state.legacyV1) {
      await _connectLegacyV1(base);
      return;
    }
    if (state.activeClassId.isNotEmpty && !state.legacyV1) {
      await selectClass(state.activeClassId);
    }
  }

  /// Fully disconnects from the remote server, clears persisted credentials,
  /// and restores local offline storage (used by Android "切回本地").
  Future<void> disconnectToLocalMode() async {
    final base = state.serverUrl;
    final legacy = state.legacyV1;
    final headers = _authHeaders();
    _resetSession();
    final epoch = _epoch;
    state = state.copyWith(editable: false, loading: true);

    if (base.isNotEmpty && !legacy) {
      try {
        await _http
            .post(Uri.parse('$base/api/v1/public/logout'), headers: headers)
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }

    if (!_current(epoch)) return;
    await ref.read(homeworkControllerProvider.notifier).reloadLocalFromDisk();
    if (!_current(epoch)) return;
    state = const UnifiedSessionState();
    await _persistSession();
  }

  /// Selects a class by ID or slug, fetches its board/policy/themePack, and starts live SSE.
  Future<void> selectClass(String classIdOrSlug) async {
    final base = state.serverUrl;
    if (base.isEmpty || classIdOrSlug.trim().isEmpty) return;
    _resetSession();
    final reqSeq = ++_boardRequestSeq;

    final matched = state.classes
        .where((c) => c.id == classIdOrSlug || c.slug == classIdOrSlug)
        .firstOrNull;
    state = state.copyWith(
      activeClassId: matched?.id ?? classIdOrSlug,
      activeClassSlug: matched?.slug ?? classIdOrSlug,
      activeClassName: matched?.name ?? '',
      editable: false,
      revision: 0,
      needsAuth: false,
      loading: true,
      error: '',
    );

    final loaded = await _fetchActiveBoard(reqSeq: reqSeq);
    if (ref.mounted && reqSeq == _boardRequestSeq && !state.needsAuth) {
      _startLiveSync();
      if (loaded) await _persistSession();
    }
  }

  Future<void> refreshNow() async {
    if (state.activeClassId.isEmpty || state.loading || state.legacyV1) return;
    if (_pushing) {
      _refreshQueued = true;
      return;
    }
    await _fetchActiveBoard(reqSeq: ++_boardRequestSeq);
  }

  Future<bool> _fetchActiveBoard({required int reqSeq}) async {
    final base = state.serverUrl;
    final refKey = state.activeClassId.isNotEmpty
        ? state.activeClassId
        : state.activeClassSlug;
    if (base.isEmpty || refKey.isEmpty) return false;

    try {
      if (state.sessionToken.isEmpty) {
        final prefetched = await ref
            .read(unifiedInitialPrefetchProvider)
            ?.call('board', refKey);
        if (!ref.mounted || reqSeq != _boardRequestSeq) return false;
        if (prefetched != null) {
          return await _applyBoard(prefetched, reqSeq, base, refKey);
        }
      }
      final res = await _http
          .get(
            Uri.parse(
              '$base/api/v1/public/classes/${Uri.encodeComponent(refKey)}/board',
            ),
            headers: _authHeaders(),
          )
          .timeout(const Duration(seconds: 15));
      if (!ref.mounted || reqSeq != _boardRequestSeq) return false;

      if (res.statusCode == 403 ||
          res.statusCode == 401 ||
          res.statusCode == 404) {
        final unavailable = res.statusCode == 404;
        _resetSession();
        state = state.copyWith(
          sessionToken: '',
          needsAuth: !unavailable,
          editable: false,
          role: 'public',
          loading: false,
          error: unavailable ? '该班级已不可用，请重新选择班级' : '该班级未公开，请输入班级只读码或编辑码解锁',
        );
        final cur = ref.read(homeworkControllerProvider).db;
        ref
            .read(homeworkControllerProvider.notifier)
            .applyExternalSnapshot(
              db: cur.copyWith(days: const {}),
              syncStatus: SyncIndicatorStatus.off,
              syncStatusText: unavailable ? '班级不可用' : '需要解锁',
              clearUndo: true,
            );
        return false;
      }
      if (res.statusCode != 200) {
        state = state.copyWith(
          loading: false,
          error: '读取班级看板失败（HTTP ${res.statusCode}）',
        );
        return false;
      }

      final body = _decodeMap(res.bodyBytes);
      return await _applyBoard(body, reqSeq, base, refKey);
    } catch (_) {
      if (!ref.mounted || reqSeq != _boardRequestSeq) return false;
      state = state.copyWith(loading: false, error: '刷新看板失败，将在后台自动重试');
      _syncControllerReady();
      return false;
    }
  }

  /// The administrator's embedded desktop renders snapshots only. No token,
  /// polling or push channel is created, even for an editable classroom.
  Future<bool> projectDesktop(Map<String, dynamic> body, String base) async {
    if (state.sessionToken.isNotEmpty || _pushing || state.editable) {
      return false;
    }
    final org = body['org'] as Map?;
    state = UnifiedSessionState(
      serverUrl: base,
      orgName: org?['name']?.toString() ?? '作业帖',
      orgSubtitle: org?['subtitle']?.toString() ?? '',
    );
    return _applyBoard(
      {...body, 'role': 'public', 'editable': false},
      ++_boardRequestSeq,
      base,
      '',
      projecting: true,
    );
  }

  Future<bool> _applyBoard(
    Map<String, dynamic> body,
    int reqSeq,
    String base,
    String refKey, {
    bool projecting = false,
  }) async {
    if (body['board'] is! Map ||
        body['board']['days'] is! Map ||
        body['board']['revision'] is! int ||
        body['class'] is! Map) {
      throw const FormatException('看板数据无效');
    }
    final clsMap = body['class'] is Map
        ? Map<String, dynamic>.from(body['class'] as Map)
        : const <String, dynamic>{};
    final boardMap = body['board'] is Map
        ? Map<String, dynamic>.from(body['board'] as Map)
        : const <String, dynamic>{};
    final policyMap = body['policy'] is Map
        ? Map<String, dynamic>.from(body['policy'] as Map)
        : const <String, dynamic>{};
    final rawAnns = body['announcements'];
    final anns = rawAnns is List
        ? rawAnns
              .map(CentralAnnouncement.fromJson)
              .where((a) => a.text.isNotEmpty)
              .toList()
        : const <CentralAnnouncement>[];

    // Install custom .zytheme ThemePack pushed by Central Control right into ThemeLibrary!
    String? appliedPackId;
    if (body['themePack'] is Map) {
      try {
        final packBytes = Uint8List.fromList(
          utf8.encode(jsonEncode(body['themePack'])),
        );
        final pack = await ThemePack.decode(packBytes);
        if (!ref.mounted || reqSeq != _boardRequestSeq) return false;
        ref.read(themeLibraryProvider.notifier).setSessionTheme(pack);
        appliedPackId = pack.id;
      } catch (_) {
        if (!ref.mounted || reqSeq != _boardRequestSeq) return false;
      }
    } else {
      ref.read(themeLibraryProvider.notifier).setSessionTheme(null);
    }

    final remoteDb = HomeworkDb.fromJson(boardMap);
    final prevBaselineDb = HomeworkDb.fromJson(_baseline);
    _baseline = ServerCloudSyncRepository.payload(remoteDb);
    final policy = CentralPolicy.fromJson(policyMap);
    final curDb = ref.read(homeworkControllerProvider).db;

    // Preserve in-flight local edits when a background poll/SSE arrives mid-push.
    final hasLocalEdits =
        body['editable'] == true &&
        !policy.readOnlyMode &&
        (_pushing || _pendingPushDb != null);
    final mergedBoard = hasLocalEdits
        ? ServerCloudSyncRepository.mergeRemoteDays(
            _pendingPushDb ?? curDb,
            remoteDb,
            previous: prevBaselineDb,
          ).$1
        : remoteDb;

    var prefs = projecting ? remoteDb.prefs : curDb.prefs;
    final desiredTheme = policy.theme.isNotEmpty
        ? policy.theme
        : (appliedPackId ?? '');
    final previousPolicy = curDb.control.effectivePolicy;
    if ((projecting ||
            policy.lockTheme ||
            previousPolicy.theme != policy.theme) &&
        desiredTheme.isNotEmpty &&
        ref.read(themeLibraryProvider).any((t) => t.id == desiredTheme)) {
      prefs = prefs.copyWith(theme: desiredTheme);
    }
    if (policy.scale != null &&
        (projecting ||
            policy.lockScale ||
            previousPolicy.scale != policy.scale)) {
      prefs = prefs.copyWith(scale: policy.scale!);
    }

    var checkin = mergedBoard.checkin;
    if (policy.seatCount != null || policy.excludedSeats != null) {
      checkin = checkin.copyWith(
        seatConfig: checkin.seatConfig.copyWith(
          seatCount: policy.seatCount ?? checkin.seatConfig.seatCount,
          excludedSeats:
              policy.excludedSeats ?? checkin.seatConfig.excludedSeats,
        ),
      );
    }

    var profiles = mergedBoard.profiles;
    final archived = {...mergedBoard.archived};
    if (policy.managedSubjects != null && policy.managedSubjects!.isNotEmpty) {
      final mergedProfiles = Map<String, SubjectProfile>.from(profiles);
      for (final raw in policy.managedSubjects!) {
        final parsed = SubjectProfile.parse(raw);
        if (parsed != null) {
          mergedProfiles[parsed.id] = parsed;
          archived.remove(parsed.id);
        }
      }
      profiles = mergedProfiles;
    }

    var words = <String, List<String>>{};
    if (policy.managedWords != null && policy.managedWords!.isNotEmpty) {
      final mergedWords = Map<String, List<String>>.from(words);
      for (final e in policy.managedWords!.entries) {
        if (e.value.isNotEmpty) {
          mergedWords[e.key] = List<String>.from(e.value);
        }
      }
      words = mergedWords;
    }

    var styles = projecting ? remoteDb.styles : curDb.styles;
    final presetId = policy.cardStylePreset.trim();
    if (presetId.isNotEmpty) {
      final CardStyle? targetStyle =
          presetId == 'custom' && policy.cardStyleCustom != null
          ? CardStyle.fromJson(policy.cardStyleCustom)
          : CardStyle.presetById(presetId);
      if (targetStyle != null) {
        final allIds = <String>{
          for (final s in kSubjects) s.id,
          ...profiles.keys,
        };
        styles = <String, CardStyle>{for (final id in allIds) id: targetStyle};
      }
    } else if (!projecting &&
        curDb.control.effectivePolicy.cardStylePreset.isNotEmpty) {
      styles = const <String, CardStyle>{};
    }

    final clsId = (clsMap['id'] ?? refKey).toString();
    final clsSlug = (clsMap['slug'] ?? clsId).toString();
    final clsName = (clsMap['name'] ?? state.activeClassName).toString();
    final role = (body['role'] ?? 'public').toString();
    final editable = body['editable'] == true && !policy.readOnlyMode;

    final syntheticControl = CentralControlConfig(
      enrolled: true,
      serverUrl: base,
      deviceToken: 'web-view',
      orgName: state.orgName,
      orgSubtitle: state.orgSubtitle,
      classId: clsId,
      className: clsName,
      effectivePolicy: policy,
      announcements: anns,
    );

    final nextDb = curDb.copyWith(
      aiOrder: const {},
      days: mergedBoard.days,
      profiles: profiles,
      archived: archived,
      words: words,
      checkin: checkin,
      prefs: prefs,
      styles: styles,
      cardBg: projecting ? remoteDb.cardBg : curDb.cardBg,
      control: syntheticControl,
    );

    if (!editable) {
      _pendingPushDb = null;
      _pushTimer?.cancel();
    } else if (hasLocalEdits) {
      _pendingPushDb = nextDb;
    }
    state = state.copyWith(
      activeClassId: clsId,
      activeClassSlug: clsSlug,
      activeClassName: clsName,
      role: role,
      editable: editable,
      needsAuth: false,
      loading: false,
      error: '',
      revision: (boardMap['revision'] as num?)?.toInt() ?? state.revision,
    );

    ref
        .read(homeworkControllerProvider.notifier)
        .applyExternalSnapshot(
          db: nextDb,
          activeDate: projecting ? body['activeDate'] as String? : null,
          mode: projecting
              ? (body['mode'] == 'checkin'
                    ? BoardMode.checkin
                    : BoardMode.board)
              : null,
          clearUndo: !editable,
          syncStatus: SyncIndicatorStatus.ok,
          syncStatusText: editable ? '$clsName · 可编辑' : '$clsName · 实时同步',
        );
    return true;
  }

  /// Called by HomeworkController._commit whenever the user edits homework/checkin.
  void schedulePushBoard(HomeworkDb nextDb, {Duration? delay}) {
    if (!state.editable) return;
    _pendingPushDb = nextDb;
    _pushTimer?.cancel();
    _pushTimer = Timer(
      delay ?? const Duration(milliseconds: 180),
      () => unawaited(_flushPush()),
    );
  }

  Future<void> _flushPush() async {
    if (_pushing || _pendingPushDb == null || !state.editable) return;
    final epoch = _epoch;
    ++_boardRequestSeq; // invalidate any GET started before this write
    final sentDb = _pendingPushDb!;
    _pendingPushDb = null;
    _pushing = true;
    final hwCtrl = ref.read(homeworkControllerProvider.notifier);
    hwCtrl.applyExternalSnapshot(
      db: ref.read(homeworkControllerProvider).db,
      syncStatus: SyncIndicatorStatus.syncing,
      syncStatusText: '正在同步…',
    );
    var retryBackoffMs = 180;
    try {
      final base = state.serverUrl;
      final payload = <String, dynamic>{
        ...ServerCloudSyncRepository.payload(sentDb),
        'revision': state.revision,
      };
      final url = state.legacyV1
          ? '$base/v1/homework'
          : '$base/api/v1/public/classes/${Uri.encodeComponent(state.activeClassId)}/board';
      final res = await _http
          .put(
            Uri.parse(url),
            headers: _authHeaders(json: true),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));
      if (!_current(epoch)) return;
      if (res.statusCode == 200) {
        final body = _decodeMap(res.bodyBytes);
        final rev = body['revision'];
        if (rev is! int || rev <= state.revision) throw const FormatException();
        _baseline = ServerCloudSyncRepository.payload(sentDb);
        _conflictRetries = 0;
        state = state.copyWith(revision: rev);
        hwCtrl.applyExternalSnapshot(
          db: ref.read(homeworkControllerProvider).db,
          syncStatus: SyncIndicatorStatus.ok,
          syncStatusText: '${state.activeClassName} · 已同步',
        );
      } else if (res.statusCode == 409) {
        // Pull fresh server board and merge local changes cleanly (capped retries)
        final fetched = await _fetchActiveBoard(reqSeq: ++_boardRequestSeq);
        if (!_current(epoch)) return;
        if (fetched && state.editable && _conflictRetries < 3) {
          // The freshly rebased snapshot includes edits made while the PUT was in flight.
          _conflictRetries++;
          retryBackoffMs = 350 * _conflictRetries;
          // _fetchActiveBoard already rebased the newest local edits against the pre-conflict baseline.
        } else {
          _conflictRetries = 0;
          _pendingPushDb = null;
          hwCtrl.applyExternalSnapshot(
            db: ref.read(homeworkControllerProvider).db,
            syncStatus: SyncIndicatorStatus.error,
            syncStatusText: '同步冲突，请重试',
          );
        }
      } else if (res.statusCode == 401 ||
          res.statusCode == 403 ||
          res.statusCode == 404) {
        // Drop private state immediately, even if the follow-up read is offline.
        // A newly read-only policy may still allow a fresh authenticated GET.
        _resetSession();
        state = state.copyWith(
          editable: false,
          role: 'public',
          revision: 0,
          error: '编辑权限已失效，请重新验证',
        );
        if (!state.legacyV1) {
          await selectClass(state.activeClassId);
        }
      } else if (res.statusCode >= 500 || res.statusCode == 429) {
        throw http.ClientException('服务暂不可用');
      } else {
        hwCtrl.applyExternalSnapshot(
          db: ref.read(homeworkControllerProvider).db,
          syncStatus: SyncIndicatorStatus.error,
          syncStatusText: '同步失败',
        );
      }
    } catch (_) {
      if (_current(epoch)) {
        _pendingPushDb ??= sentDb;
        retryBackoffMs = 3000;
        hwCtrl.applyExternalSnapshot(
          db: ref.read(homeworkControllerProvider).db,
          syncStatus: SyncIndicatorStatus.error,
          syncStatusText: '离线待重试',
        );
      }
    } finally {
      if (_current(epoch)) {
        _pushing = false;
        if (_pendingPushDb != null) {
          schedulePushBoard(
            _pendingPushDb!,
            delay: Duration(milliseconds: retryBackoffMs),
          );
        }
        if (_refreshQueued && _pendingPushDb == null) {
          _refreshQueued = false;
          unawaited(refreshNow());
        }
      }
    }
  }

  void _stopLiveSync() {
    _sseEpoch++;
    _pollTimer?.cancel();
    _pollTimer = null;
    _sseClient?.close();
    _sseClient = null;
    if (state.sseConnected) {
      state = state.copyWith(sseConnected: false);
    }
  }

  void _startLiveSync() {
    _stopLiveSync();
    if (state.legacyV1 || state.activeClassId.isEmpty) return;
    final epoch = ++_sseEpoch;
    _pollTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(refreshNow()),
    );
    unawaited(_runSseLoop(epoch));
  }

  Future<void> _runSseLoop(int epoch) async {
    var backoff = 2;
    while (ref.mounted && epoch == _sseEpoch) {
      final base = state.serverUrl;
      final clsId = state.activeClassId;
      if (base.isEmpty || clsId.isEmpty) return;
      final streamClient = ref.read(unifiedHttpClientFactoryProvider)();
      _sseClient = streamClient;
      try {
        final uri = Uri.parse(
          '$base/api/v1/public/classes/${Uri.encodeComponent(clsId)}/events',
        );
        final req = http.Request('GET', uri)
          ..headers.addAll(<String, String>{
            ..._authHeaders(),
            'Accept': 'text/event-stream',
          });
        final resp = await streamClient
            .send(req)
            .timeout(const Duration(seconds: 20));
        if (resp.statusCode != 200) {
          throw Exception('SSE HTTP ${resp.statusCode}');
        }
        backoff = 2;
        if (ref.mounted && epoch == _sseEpoch && !state.sseConnected) {
          state = state.copyWith(sseConnected: true);
        }
        var currentEvent = '';
        await for (final line
            in resp.stream
                .transform(utf8.decoder)
                .transform(const LineSplitter())
                .timeout(const Duration(seconds: 70))) {
          if (!ref.mounted || epoch != _sseEpoch) break;
          if (line.startsWith('event:')) {
            currentEvent = line.substring(6).trim();
          } else if (line.isEmpty && currentEvent.isNotEmpty) {
            if (currentEvent == 'homework' ||
                currentEvent == 'announcements' ||
                currentEvent == 'policy' ||
                currentEvent == 'themes') {
              unawaited(refreshNow());
            }
            currentEvent = '';
          }
        }
      } catch (_) {
        // Reconnect with bounded backoff
      } finally {
        streamClient.close();
        if (identical(_sseClient, streamClient)) _sseClient = null;
      }
      if (!ref.mounted || epoch != _sseEpoch) return;
      if (state.sseConnected) state = state.copyWith(sseConnected: false);
      await Future<void>.delayed(Duration(seconds: backoff));
      backoff = (backoff * 2).clamp(2, 30);
    }
  }

  Future<void> _persistSession() async {
    final cb = ref.read(unifiedSessionPersistProvider);
    if (cb == null) return;
    final saved = state;
    _persistQueue = _persistQueue
        .then(
          (_) => cb(
            serverUrl: saved.serverUrl,
            classId: saved.activeClassId,
            classSlug: saved.activeClassSlug,
            token: saved.sessionToken,
            role: saved.role,
          ),
        )
        .catchError((Object _) {});
    await _persistQueue;
  }

  static Map<String, dynamic> _decodeMap(Uint8List bytes) {
    try {
      final parsed = jsonDecode(utf8.decode(bytes));
      return parsed is Map<String, dynamic> ? parsed : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}

/// Shared unified top title bar rendered identically across Desktop Web,
/// Mobile Web, and Android Companion App inside MainBoardScreen's titleBar slot.
class UnifiedClassTopBar extends ConsumerWidget {
  const UnifiedClassTopBar({
    super.key,
    this.onOpenServerSettings,
    this.showServerButton = false,
  });

  final VoidCallback? onOpenServerSettings;
  final bool showServerButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ZuoyetieTokens.of(context);
    final sess = ref.watch(unifiedClassSessionProvider);
    final ctrl = ref.read(unifiedClassSessionProvider.notifier);
    final policy = ref.watch(
      homeworkControllerProvider.select((s) => s.db.control.effectivePolicy),
    );
    final compact = MediaQuery.sizeOf(context).width < 600;

    final heading = sess.activeClassName.isEmpty
        ? sess.orgName
        : sess.activeClassName;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: t.outlineVariant.withValues(alpha: 0.45)),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 24),
        child: Row(
          children: [
            if (!compact) ...[
              Image.asset('assets/icons/icon64.png', width: 24, height: 24),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.26,
                ),
                child: Text(
                  sess.orgName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: t.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                height: 18,
                child: VerticalDivider(color: t.outlineVariant),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<String>(
                  enabled: sess.classes.length > 1 && !sess.loading,
                  tooltip: '选择班级',
                  onSelected: ctrl.selectClass,
                  itemBuilder: (_) => [
                    for (final c in sess.classes)
                      CheckedPopupMenuItem(
                        value: c.id,
                        checked: c.id == sess.activeClassId,
                        child: Text(c.name),
                      ),
                  ],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          heading,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: compact ? 17 : 15,
                            fontWeight: FontWeight.w600,
                            color: t.onSurface,
                          ),
                        ),
                      ),
                      if (sess.classes.length > 1)
                        const Icon(Icons.expand_more_rounded, size: 20),
                    ],
                  ),
                ),
              ),
            ),
            if (!compact && policy.customTitleBadge.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.24,
                ),
                child: Text(
                  policy.customTitleBadge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.onSurfaceVariant, fontSize: 13),
                ),
              ),
            if (!compact) const SizedBox(width: 22),
            if (sess.loading)
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (sess.error.isNotEmpty && !sess.needsAuth)
              IconButton(
                tooltip: sess.error,
                onPressed: () => sess.activeClassId.isEmpty
                    ? ctrl.connect(serverUrl: sess.serverUrl)
                    : ctrl.refreshNow(),
                icon: Icon(Icons.refresh_rounded, color: t.error),
              )
            else if (!compact)
              Text(
                sess.sseConnected ? '实时更新' : '定时刷新',
                style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
              ),
            if (showServerButton && onOpenServerSettings != null)
              IconButton(
                tooltip: '切换服务器',
                icon: const Icon(Icons.dns_outlined, size: 21),
                onPressed: onOpenServerSettings,
              ),
            TextButton(
              onPressed: () => showUnifiedUnlockDialog(context),
              child: Text(
                sess.editable
                    ? '编辑权限'
                    : sess.isAuthenticated
                    ? '只读权限'
                    : '输入通行码',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showUnifiedUnlockDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const _UnifiedUnlockDialog(),
  );
}

class _UnifiedUnlockDialog extends ConsumerStatefulWidget {
  const _UnifiedUnlockDialog();

  @override
  ConsumerState<_UnifiedUnlockDialog> createState() =>
      _UnifiedUnlockDialogState();
}

class _UnifiedUnlockDialogState extends ConsumerState<_UnifiedUnlockDialog> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await ref
        .read(unifiedClassSessionProvider.notifier)
        .unlockWithCode(_codeCtrl.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sess = ref.watch(unifiedClassSessionProvider);
    return AlertDialog(
      scrollable: true,
      title: Text(
        sess.isAuthenticated ? '班级权限' : '输入通行码',
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (sess.isAuthenticated) ...<Widget>[
              Text(
                '当前班级：${sess.activeClassName.isEmpty ? "默认班级" : sess.activeClassName}\n'
                '当前身份：${sess.editable ? "老师编辑权限" : "家长完整只读权限"}',
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _codeCtrl,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '通行码或扫码链接',
                hintText: '只读码或编辑码',
                errorText: _error,
              ),
              onSubmitted: (_) => unawaited(_submit()),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        if (sess.isAuthenticated)
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    await ref
                        .read(unifiedClassSessionProvider.notifier)
                        .logout();
                    if (context.mounted) Navigator.of(context).pop();
                  },
            child: const Text('退出授权'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? '验证中…' : '确认解锁'),
        ),
      ],
    );
  }
}
