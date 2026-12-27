import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:path/path.dart' as p;

import '../../data/update_handoff.dart';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/app_constants.dart';
import '../../core/theme/theme_pack.dart';
import '../../core/utils/date_utils.dart';
import '../../data/repositories/central_control_repository.dart';
import '../../data/repositories/signed_update_repository.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/entities/update_manifest.dart';
import 'central_platform_native.dart'
    if (dart.library.js_interop) 'central_platform_web.dart'
    as platform_impl;
import 'desktop_shell_controller.dart';
import 'homework_controller.dart';
import 'plugin_controller.dart';

class CentralControlRuntimeState {
  const CentralControlRuntimeState({
    this.sseConnected = false,
    this.updateStatus = '',
    this.updateProgress,
    this.updateReadyToInstall = false,
    this.readyUpdateVersion = '',
    this.readyUpdateFilePath = '',
    this.readyUpdateSha256 = '',
    this.readyUpdateIsRollback = false,
    this.updateRestarting = false,
    this.updateBannerDismissed = false,
    this.syncingState = false,
    this.lastError = '',
    this.pendingPopups = const <CentralCommand>[],
    this.dismissedAnnouncementIds = const <String>{},
    this.forcedUpdateRequired = false,
    this.forcedUpdateAsset,
    this.forcedUpdateAssetId = '',
    this.forcedUpdateTargetVersion = '',
    this.forcedUpdateNotes = '',
    this.forcedUpdateMessage = '',
    this.forcedUpdateIsPinned = false,
    this.forcedUpdateAllowSkip = false,
    this.forcedUpdateIsRollback = false,
    this.revokedNotice = '',
  });

  final bool sseConnected;
  final String updateStatus;
  final double? updateProgress;
  final bool updateReadyToInstall;
  final String readyUpdateVersion;
  final String readyUpdateFilePath;
  final String readyUpdateSha256;
  final bool readyUpdateIsRollback;
  final bool updateRestarting;
  final bool updateBannerDismissed;
  final bool syncingState;
  final String lastError;
  final List<CentralCommand> pendingPopups;
  final Set<String> dismissedAnnouncementIds;
  final bool forcedUpdateRequired;
  final UpdateReleaseAsset? forcedUpdateAsset;
  final String forcedUpdateAssetId;
  final String forcedUpdateTargetVersion;
  final String forcedUpdateNotes;
  final String forcedUpdateMessage;
  final bool forcedUpdateIsPinned;
  final bool forcedUpdateAllowSkip;
  final bool forcedUpdateIsRollback;
  final String revokedNotice;

  CentralCommand? get activePopup =>
      pendingPopups.isEmpty ? null : pendingPopups.first;

  CentralControlRuntimeState copyWith({
    bool? sseConnected,
    String? updateStatus,
    double? updateProgress,
    bool? updateReadyToInstall,
    String? readyUpdateVersion,
    String? readyUpdateFilePath,
    String? readyUpdateSha256,
    bool? readyUpdateIsRollback,
    bool clearReadyUpdate = false,
    bool? updateRestarting,
    bool? updateBannerDismissed,
    bool? syncingState,
    String? lastError,
    List<CentralCommand>? pendingPopups,
    Set<String>? dismissedAnnouncementIds,
    bool? forcedUpdateRequired,
    UpdateReleaseAsset? forcedUpdateAsset,
    String? forcedUpdateAssetId,
    bool clearForcedUpdateAsset = false,
    String? forcedUpdateTargetVersion,
    String? forcedUpdateNotes,
    String? forcedUpdateMessage,
    bool? forcedUpdateIsPinned,
    bool? forcedUpdateAllowSkip,
    bool? forcedUpdateIsRollback,
    String? revokedNotice,
  }) {
    return CentralControlRuntimeState(
      sseConnected: sseConnected ?? this.sseConnected,
      updateStatus: updateStatus ?? this.updateStatus,
      updateProgress: updateStatus == null
          ? this.updateProgress
          : updateProgress,
      updateReadyToInstall: clearReadyUpdate
          ? false
          : (updateReadyToInstall ?? this.updateReadyToInstall),
      readyUpdateVersion: clearReadyUpdate
          ? ''
          : (readyUpdateVersion ?? this.readyUpdateVersion),
      readyUpdateFilePath: clearReadyUpdate
          ? ''
          : (readyUpdateFilePath ?? this.readyUpdateFilePath),
      readyUpdateSha256: clearReadyUpdate
          ? ''
          : (readyUpdateSha256 ?? this.readyUpdateSha256),
      readyUpdateIsRollback: clearReadyUpdate
          ? false
          : (readyUpdateIsRollback ?? this.readyUpdateIsRollback),
      updateRestarting: updateRestarting ?? this.updateRestarting,
      updateBannerDismissed: clearReadyUpdate
          ? false
          : (updateBannerDismissed ?? this.updateBannerDismissed),
      syncingState: syncingState ?? this.syncingState,
      lastError: lastError ?? this.lastError,
      pendingPopups: pendingPopups ?? this.pendingPopups,
      dismissedAnnouncementIds:
          dismissedAnnouncementIds ?? this.dismissedAnnouncementIds,
      forcedUpdateRequired: forcedUpdateRequired ?? this.forcedUpdateRequired,
      forcedUpdateAsset: clearForcedUpdateAsset
          ? null
          : (forcedUpdateAsset ?? this.forcedUpdateAsset),
      forcedUpdateAssetId: clearForcedUpdateAsset
          ? ''
          : (forcedUpdateAssetId ?? this.forcedUpdateAssetId),
      forcedUpdateTargetVersion:
          forcedUpdateTargetVersion ?? this.forcedUpdateTargetVersion,
      forcedUpdateNotes: forcedUpdateNotes ?? this.forcedUpdateNotes,
      forcedUpdateMessage: forcedUpdateMessage ?? this.forcedUpdateMessage,
      forcedUpdateIsPinned: forcedUpdateIsPinned ?? this.forcedUpdateIsPinned,
      forcedUpdateAllowSkip:
          forcedUpdateAllowSkip ?? this.forcedUpdateAllowSkip,
      forcedUpdateIsRollback:
          forcedUpdateIsRollback ?? this.forcedUpdateIsRollback,
      revokedNotice: revokedNotice ?? this.revokedNotice,
    );
  }
}

final centralControlRepositoryProvider = Provider<CentralControlRepository>((
  ref,
) {
  final repo = CentralControlRepository();
  ref.onDispose(repo.close);
  return repo;
});

final centralControlControllerProvider =
    NotifierProvider<CentralControlController, CentralControlRuntimeState>(
      CentralControlController.new,
    );

class CentralControlController extends Notifier<CentralControlRuntimeState> {
  static const int _maxTrackedCommands = 200;

  Timer? _heartbeatTimer;
  Timer? _displayTimer;
  Timer? _progressTimer;
  bool _appearanceSending = false;
  bool _appearancePending = false;
  String _appearanceHash = '';
  Timer? _provisioningRetryTimer;
  Timer? _idleInstallTimer;
  http.Client? _sseClient;
  String _activeSessionKey = '';
  bool _provisioningChecked = false;
  int _provisioningAttempts = 0;
  DateTime? _forcedUpdateSnoozeUntil;
  bool _forceRestartRequested = false;
  final List<String> _handledCommandOrder = <String>[];
  final Set<String> _handledCommandIds = <String>{};
  final Random _jitterRng = Random();
  String _machineId = '';
  String _macAddress = '';

  CentralControlRepository get _repo =>
      ref.read(centralControlRepositoryProvider);

  @override
  CentralControlRuntimeState build() {
    ref.onDispose(() {
      _stopLoops();
      _provisioningRetryTimer?.cancel();
      _provisioningRetryTimer = null;
    });

    ref.listen(
      homeworkControllerProvider.select(
        (s) => (s.activeDate, s.mode, s.db.prefs, s.db.styles, s.db.cardBg),
      ),
      (_, _) => displayChanged(),
    );
    ref.listen<bool>(homeworkControllerProvider.select((s) => s.loaded), (
      prev,
      loaded,
    ) {
      if (loaded) {
        unawaited(_onLoadedOrConfigChanged());
      }
    });

    ref.listen<String>(
      homeworkControllerProvider.select(
        (s) =>
            '${s.db.control.enrolled}|${s.db.control.normalizedServerUrl}|${s.db.control.deviceToken}',
      ),
      (prev, next) {
        if (ref.read(homeworkControllerProvider).loaded) {
          unawaited(_onLoadedOrConfigChanged());
        }
      },
    );

    if (ref.read(homeworkControllerProvider).loaded) {
      unawaited(Future<void>.microtask(_onLoadedOrConfigChanged));
    }

    return const CentralControlRuntimeState();
  }

  String defaultDeviceName() => platform_impl.currentHostName();
  String currentPlatform() => platform_impl.currentPlatformName();
  String currentOsVersion() => platform_impl.currentOsVersion();

  Future<void> _ensureHardwareIdentity() async {
    if (_machineId.isNotEmpty || !ref.mounted) return;
    try {
      final dataDir = await ref
          .read(homeworkRepositoryProvider)
          .getDataDirectoryPath();
      if (!ref.mounted) return;
      _machineId = await platform_impl.readStableMachineId(dataDir);
      if (!ref.mounted) return;
      _macAddress = await platform_impl.readPrimaryMacAddress();
    } catch (_) {}
  }

  Future<void> _onLoadedOrConfigChanged() async {
    if (kIsWeb || ref.read(externalSyncHookProvider) != null || !ref.mounted) {
      return;
    }
    await _ensureHardwareIdentity();
    if (!ref.mounted) return;
    final hwState = ref.read(homeworkControllerProvider);
    final cfg = hwState.db.control;
    if (!cfg.isManagedDevice) {
      _stopLoops();
      _activeSessionKey = '';
      // H2: NEVER silently re-enroll via zero-touch if user/admin explicitly unenrolled!
      if (!_provisioningChecked && !cfg.explicitlyUnenrolled) {
        _provisioningChecked = true;
        unawaited(_tryZeroTouchProvisioning());
      }
      if (!ref.mounted) return;
      state = state.copyWith(
        sseConnected: false,
        forcedUpdateRequired: false,
        clearForcedUpdateAsset: true,
        clearReadyUpdate: true,
        updateRestarting: false,
        pendingPopups: const <CentralCommand>[],
      );
      return;
    }

    _provisioningRetryTimer?.cancel();
    _provisioningRetryTimer = null;
    final key = '${cfg.normalizedServerUrl}|${cfg.deviceToken}';
    if (_activeSessionKey == key) return;
    _activeSessionKey = key;
    try {
      final previous = await _lastInstallStatus();
      if (ref.mounted && _activeSessionKey == key && previous.isNotEmpty) {
        reportUpdate(previous);
      }
    } on FileSystemException {
      // A missing status log must not block enrollment or the startup check.
    }
    if (!ref.mounted || _activeSessionKey != key) return;
    await refreshState();
    if (!ref.mounted) return;
    _startLoops(cfg, key);
  }

  /// H2: True zero-touch provisioning with MAC/IP auto-class assignment and
  /// jittered retry backoff when the central server boots after classroom PCs.
  Future<void> _tryZeroTouchProvisioning() async {
    if (!ref.mounted) return;
    final currentCfg = ref.read(homeworkControllerProvider).db.control;
    if (currentCfg.isActive || currentCfg.explicitlyUnenrolled) return;

    try {
      await _ensureHardwareIdentity();
      if (!ref.mounted) return;
      final dataDir = await ref
          .read(homeworkRepositoryProvider)
          .getDataDirectoryPath();
      if (!ref.mounted) return;
      final raw = await platform_impl.readEnrollmentProvisioningFile(dataDir);
      if (!ref.mounted || raw == null || raw.trim().isEmpty) return;
      final bundle = ParsedJoinBundle.tryParse(raw);
      if (bundle == null) return;

      if (bundle.autoProvision) {
        final res = await _repo.enrollAuto(
          inviteCode: bundle.inviteCode,
          serverUrl: bundle.serverUrl,
          deviceName: defaultDeviceName(),
          platform: currentPlatform(),
          osVersion: currentOsVersion(),
          appVersion: AppConstants.appVersion,
          machineId: _machineId,
          macAddress: _macAddress,
          hostname: defaultDeviceName(),
          pinnedSigningPublicKey: bundle.signingPublicKey,
        );
        if (!ref.mounted) return;
        if (res.status == 'approved' && res.config != null) {
          await _commitEnrollment(res.config!, res.pendingCommands);
          await platform_impl.deleteEnrollmentProvisioningFile(dataDir);
          return;
        }
        throw Exception('等待设备获批，稍后重试');
      } else if (bundle.inviteCode.isNotEmpty) {
        await enrollWithInvite(
          serverUrl: bundle.serverUrl,
          inviteCode: bundle.inviteCode,
          classId: bundle.classId.isEmpty ? null : bundle.classId,
          pinnedSigningPublicKey: bundle.signingPublicKey,
        );
        if (!ref.mounted) return;
        await platform_impl.deleteEnrollmentProvisioningFile(dataDir);
        return;
      }
    } catch (_) {
      // H2 / L1: Server may not be up yet at morning boot — retry with bounded backoff + jitter!
      if (!ref.mounted) return;
      if (_provisioningAttempts < 6) _provisioningAttempts++;
      final baseSec = (10 * (1 << (_provisioningAttempts - 1))).clamp(10, 90);
      final delaySec = baseSec + _jitterRng.nextInt(8);
      _provisioningRetryTimer?.cancel();
      _provisioningRetryTimer = Timer(
        Duration(seconds: delaySec),
        () => unawaited(_tryZeroTouchProvisioning()),
      );
    }
  }

  void _stopLoops() {
    _appearanceHash = '';
    _progressTimer?.cancel();
    _displayTimer?.cancel();
    _idleInstallTimer?.cancel();
    _idleInstallTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _sseClient?.close();
    _sseClient = null;
  }

  void _startLoops(CentralControlConfig cfg, String sessionKey) {
    _stopLoops();
    // L1: Jittered heartbeat interval so a school reboot doesn't stampede on the exact same second.
    final jitterSec = _jitterRng.nextInt(9);
    _heartbeatTimer = Timer.periodic(
      Duration(seconds: 42 + jitterSec),
      (_) => unawaited(_sendHeartbeat()),
    );
    unawaited(_sendHeartbeat());
    unawaited(_runSseLoop(sessionKey));
  }

  Future<void> _runSseLoop(String sessionKey) async {
    var backoffSec = 2;
    var hadConnectedBefore = false;
    while (ref.mounted && _activeSessionKey == sessionKey) {
      final cfg = ref.read(homeworkControllerProvider).db.control;
      if (!cfg.isActive) return;
      final client = http.Client();
      _sseClient = client;
      try {
        await for (final ev in _repo.openEventStream(cfg, client)) {
          if (!ref.mounted || _activeSessionKey != sessionKey) break;
          backoffSec = 2;
          if (!state.sseConnected) {
            state = state.copyWith(sseConnected: true, lastError: '');
            // M2: Catch up any policies/commands/updates missed while disconnected!
            if (hadConnectedBefore) {
              unawaited(refreshState());
            }
            hadConnectedBefore = true;
          }
          await _handleSseEvent(ev);
        }
      } on DeviceRevokedException {
        if (!ref.mounted || _activeSessionKey != sessionKey) return;
        await _handleRemoteRevoked('该设备已被管理员从集控中心解绑');
        return;
      } catch (_) {
        // Reconnect with bounded backoff + jitter
      } finally {
        client.close();
        if (identical(_sseClient, client)) _sseClient = null;
      }
      if (!ref.mounted || _activeSessionKey != sessionKey) return;
      if (state.sseConnected) {
        state = state.copyWith(sseConnected: false);
      }
      // L1: Random jitter (0..5s) prevents thundering herd after server restart.
      final waitMs = backoffSec * 1000 + _jitterRng.nextInt(5000);
      await Future<void>.delayed(Duration(milliseconds: waitMs));
      backoffSec = (backoffSec * 2).clamp(2, 30);
    }
  }

  Future<void> _handleSseEvent(CentralSseEvent ev) async {
    switch (ev.event) {
      case 'command': // Use the signed, device-scoped pending queue.
      case 'policy':
      case 'announcements':
      case 'plugins':
      case 'themes':
      case 'update':
        await refreshState();
        break;
      case 'homework':
        unawaited(ref.read(homeworkControllerProvider.notifier).syncNow());
        break;
      default:
        break;
    }
  }

  bool _refreshQueued = false;
  DateTime? _lastFullSync;

  bool _bootCheck = !startedByUpdater;
  bool _downloading = false;
  String _preparedSha = '';
  String _rejections = '';
  List<String> _rejectionList = const <String>[];
  Set<String> _rejectedPluginIds = const <String>{};
  String? _bootInstallStatus;
  DateTime? _retryAfter;
  final _sinceLaunch = Stopwatch()..start();

  void _addRejection(String note) {
    if (note.trim().isEmpty || _rejectionList.contains(note)) return;
    _rejectionList = <String>[..._rejectionList, note];
    _rejections = _rejectionList.join('；');
  }

  Future<File> _failedUpdateFile() async {
    final data = await ref
        .read(homeworkRepositoryProvider)
        .getDataDirectoryPath();
    return File(p.join(data, 'failed-update.json'));
  }

  Future<File> _pendingUpdateFile() async {
    final data = await ref
        .read(homeworkRepositoryProvider)
        .getDataDirectoryPath();
    return File(p.join(data, 'pending-update.json'));
  }

  Future<Map<String, String>?> _readFailedUpdate() async {
    try {
      final f = await _failedUpdateFile();
      if (!await f.exists()) return null;
      final raw = jsonDecode(await f.readAsString());
      if (raw is! Map) return null;
      final ver = (raw['version'] ?? '').toString().trim();
      if (ver.isEmpty) return null;
      return <String, String>{
        'version': ver,
        'sha256': (raw['sha256'] ?? '').toString().trim().toLowerCase(),
        'reason': (raw['reason'] ?? '').toString().trim(),
      };
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeFailedUpdate(
    String version,
    String sha256,
    String reason,
  ) async {
    if (version.trim().isEmpty) return;
    try {
      final f = await _failedUpdateFile();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(
        jsonEncode(<String, dynamic>{
          'version': version.trim(),
          'sha256': sha256.trim().toLowerCase(),
          'reason': reason.trim(),
          'recordedAt': DateTime.now().millisecondsSinceEpoch,
        }),
        flush: true,
      );
      await tmp.rename(f.path);
    } catch (_) {}
  }

  Future<void> _clearFailedUpdate() async {
    try {
      final f = await _failedUpdateFile();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<String> _lastInstallStatus() async {
    if (_bootInstallStatus != null) return _bootInstallStatus!;
    final data = await ref
        .read(homeworkRepositoryProvider)
        .getDataDirectoryPath();
    final report = File(p.join(p.dirname(data), 'update-status'));
    var statusText = '';
    if (await report.exists()) {
      statusText = (await report.readAsString()).trim();
      try {
        await report.delete();
      } catch (_) {}
    }
    final recovered = (Platform.environment['ZUOYETIE_RECOVERED'] ?? '').trim();
    // Only permanently suppress a package after an actual post-swap rollback,
    // NOT on transient pre-swap failures (e.g. lock/network glitch).
    final isRollbackFailure =
        recovered.isNotEmpty ||
        statusText.startsWith('Rolled back ') ||
        statusText.startsWith('已回滚');
    final isSuccess =
        statusText.startsWith('Updated ') || statusText.startsWith('更新成功');
    if (isRollbackFailure) {
      var failedVer = recovered;
      var failedSha = '';
      try {
        final pending = await _pendingUpdateFile();
        if (await pending.exists()) {
          final raw = jsonDecode(await pending.readAsString());
          if (raw is Map) {
            if (failedVer.isEmpty) {
              failedVer = (raw['version'] ?? '').toString().trim();
            }
            failedSha = (raw['sha256'] ?? '').toString().trim();
          }
          await pending.delete();
        }
      } catch (_) {}
      if (failedVer.isNotEmpty) {
        await _writeFailedUpdate(failedVer, failedSha, statusText);
      }
    } else if (isSuccess) {
      await _clearFailedUpdate();
      try {
        final pending = await _pendingUpdateFile();
        if (await pending.exists()) await pending.delete();
      } catch (_) {}
    }
    _bootInstallStatus = statusText;
    return statusText;
  }

  void reportUpdate(String text, [double? progress]) {
    if (ref.mounted) {
      state = state.copyWith(updateStatus: text, updateProgress: progress);
      if (!kIsWeb && _progressTimer?.isActive != true) {
        _progressTimer = Timer(const Duration(seconds: 1), () {
          if (ref.mounted) unawaited(_sendHeartbeat(telemetryOnly: true));
        });
      }
    }
  }

  void displayChanged() {
    if (kIsWeb ||
        !ref.read(homeworkControllerProvider).db.control.isManagedDevice) {
      return;
    }
    _displayTimer?.cancel();
    _displayTimer = Timer(
      const Duration(milliseconds: 300),
      () => unawaited(_sendHeartbeat()),
    );
  }

  Future<void> _reportInstallPhase() async {
    _progressTimer?.cancel();
    await _sendHeartbeat(telemetryOnly: true)
        .timeout(const Duration(seconds: 2), onTimeout: () {})
        .catchError((Object _) {});
  }

  // Keep image bytes out of heartbeats, public snapshots and the general device list.
  Future<void> _syncAppearance() async {
    if (_appearanceSending) {
      _appearancePending = true;
      return;
    }
    _appearanceSending = true;
    try {
      do {
        _appearancePending = false;
        if (!ref.mounted) return;
        final db = ref.read(homeworkControllerProvider).db;
        final cfg = db.control;
        if (!cfg.isManagedDevice) return;
        final pack = ref
            .read(themeLibraryProvider)
            .where((p) => p.id == db.prefs.theme && !p.builtIn)
            .firstOrNull;
        final body = jsonEncode({
          ...db.previewAppearance(),
          if (pack != null) 'themePack': jsonDecode(utf8.decode(pack.encode())),
        });
        final digest = base64Encode(
          (await Sha256().hash(utf8.encode(body))).bytes,
        );
        if (!ref.mounted || digest == _appearanceHash) continue;
        await _repo.sendAppearance(cfg, body);
        if (ref.mounted &&
            ref.read(homeworkControllerProvider).db.control.deviceToken ==
                cfg.deviceToken) {
          _appearanceHash = digest;
        }
      } while (_appearancePending);
    } catch (_) {
      // Offline or pre-2.0.6 servers: retry on the regular heartbeat.
    } finally {
      _appearanceSending = false;
    }
  }

  Future<void> _sendHeartbeat({bool telemetryOnly = false}) async {
    final hwState = ref.read(homeworkControllerProvider);
    final cfg = hwState.db.control;
    if (!cfg.isManagedDevice) return;
    final view = PlatformDispatcher.instance.views.firstOrNull;
    await _ensureHardwareIdentity();
    if (!ref.mounted ||
        ref.read(homeworkControllerProvider).db.control.deviceToken !=
            cfg.deviceToken) {
      return;
    }
    final pluginState = ref.read(pluginControllerProvider);
    if (!telemetryOnly) unawaited(_syncAppearance());
    try {
      final res = await _repo.sendHeartbeat(
        cfg,
        <String, dynamic>{
          'appVersion': AppConstants.appVersion,
          'platform': currentPlatform(),
          'osVersion': currentOsVersion(),
          'hostname': defaultDeviceName(),
          'machineId': _machineId,
          'macAddress': _macAddress,
          'installType': installType,
          'updateProgress': state.updateProgress,
          'updateVersion': cfg.updateDirective.targetVersion,
          'updateStatus': [
            _rejections,
            state.updateStatus.isEmpty
                ? await _lastInstallStatus()
                : state.updateStatus,
          ].where((s) => s.isNotEmpty).join(' · '),
          'rejections': _rejectionList,
          'activeDate': hwState.activeDate,
          if (view != null && !view.physicalSize.isEmpty)
            'viewport': {
              'w': (view.physicalSize.width / view.devicePixelRatio).round(),
              'h': (view.physicalSize.height / view.devicePixelRatio).round(),
            },
          'theme': hwState.db.prefs.theme,
          'themeName': ref
              .read(themeLibraryProvider)
              .firstWhere(
                (t) => t.id == hwState.db.prefs.theme,
                orElse: () => ThemePack.builtIns.first,
              )
              .name,
          'mode': hwState.isCheckinMode ? 'checkin' : 'board',
          'scale': hwState.db.prefs.scale,
          'homeworkCount': hwState.activeTotalCount,
          'installedThemes': <Map<String, dynamic>>[
            for (final t in ref.read(themeLibraryProvider))
              if (!t.builtIn)
                <String, dynamic>{'id': t.id, 'version': t.version},
          ],
          'installedPlugins': <Map<String, dynamic>>[
            for (final p in pluginState.plugins)
              <String, dynamic>{
                'id': p.id,
                'version': p.version,
                'enabled': pluginState.isEnabled(p),
              },
          ],
        },
        machineId: _machineId,
        macAddress: _macAddress,
      );
      if (!ref.mounted || telemetryOnly) return;
      final serverPolVer = res['policyVersion'] is num
          ? (res['policyVersion'] as num).toInt()
          : 0;
      final pendingIds = res['pendingCommandIds'] is List<dynamic>
          ? (res['pendingCommandIds'] as List<dynamic>)
                .map((e) => e.toString())
                .toList()
          : const <String>[];
      final hasUnhandledCmd = pendingIds.any((id) => id.isNotEmpty);
      // M1: Compare `!=` instead of `>` because switching classes or rolling back
      // policy history can move `policyVersion` in any direction!
      // A dropped plugin event doesn't change policyVersion.
      if (_lastFullSync == null ||
          DateTime.now().difference(_lastFullSync!) >=
              const Duration(minutes: 2) ||
          serverPolVer != cfg.policyVersion ||
          hasUnhandledCmd ||
          _bootCheck ||
          !state.sseConnected ||
          (cfg.updateDirective.isForced &&
              cfg.updateDirective.timing != 'confirm')) {
        await refreshState();
      }
    } on DeviceRevokedException {
      await _handleRemoteRevoked('该设备已被管理员从集控中心吊销');
    } catch (_) {
      // Keep running silently offline
    }
  }

  Future<void> refreshState() async {
    final hwCtrl = ref.read(homeworkControllerProvider.notifier);
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive) return;
    if (state.syncingState) {
      _refreshQueued = true;
      return;
    }
    state = state.copyWith(syncingState: true, lastError: '');
    try {
      await _ensureHardwareIdentity();
      final snap = await _repo.fetchDeviceState(
        cfg,
        machineId: _machineId,
        macAddress: _macAddress,
      );
      if (!ref.mounted) return;
      final latest = ref.read(homeworkControllerProvider).db.control;
      if (latest.deviceToken != cfg.deviceToken ||
          latest.lastSyncedAt != cfg.lastSyncedAt) {
        state = state.copyWith(syncingState: false);
        return;
      }
      _rejectionList = List<String>.from(snap.rejections);
      _rejections = _rejectionList.join('；');
      _rejectedPluginIds = Set<String>.from(snap.rejectedPluginIds);
      await hwCtrl.updateCentralControlConfig(snap.config);
      await _applyOsAutoStartPolicy(snap.config);
      await _evaluateForcedUpdate(
        snap.config,
        onlineReachable: true,
        updateRejected: snap.rejections.any((r) => r.contains('更新指令签名无效')),
      );
      _bootCheck = false;
      await _syncManagedThemes(snap.config);
      await _syncManagedPlugins(snap.config);
      _lastFullSync = DateTime.now();
      await _processCommands(snap.pendingCommands);
      if (ref.mounted) {
        state = state.copyWith(syncingState: false, lastError: '');
      }
    } on DeviceRevokedException {
      await _handleRemoteRevoked('该设备的集控凭证已失效或被管理员吊销');
    } on ClockSkewException catch (e) {
      _rejectionList = <String>[e.message];
      _rejections = e.message;
      if (ref.mounted) {
        state = state.copyWith(
          syncingState: false,
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
          lastError: e.message,
        );
      }
    } catch (e) {
      if (ref.mounted) {
        // F1: Never leave a forced-update lock active when offline!
        state = state.copyWith(
          syncingState: false,
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
          lastError: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (_refreshQueued && ref.mounted) {
        _refreshQueued = false;
        unawaited(refreshState());
      }
    }
  }

  /// H21: Applies Central Control foreground OS autostart policy ONLY when explicitly set (`true`/`false`).
  Future<void> _applyOsAutoStartPolicy(CentralControlConfig cfg) async {
    if (!cfg.isActive) return;
    final desired = cfg.effectivePolicy.autoStart;
    if (desired == null) return;
    try {
      final shellCtrl = ref.read(desktopShellControllerProvider.notifier);
      final shellState = ref.read(desktopShellControllerProvider);
      if (desired != shellState.autoStartEnabled) {
        await shellCtrl.setOsAutoStart(desired);
      }
    } catch (_) {}
  }

  /// F1 + F3: Evaluates forced/pinned/rollback updates with strict safety guarantees:
  /// - Never locks screen when offline, when no asset matches THIS exact OS platform,
  ///   when signature verification fails, when snoozed, or when skipped (`allowSkip`).
  /// - Immediately clears forced state when server turns off or revokes policy!
  Future<void> _evaluateForcedUpdate(
    CentralControlConfig cfg, {
    required bool onlineReachable,
    bool updateRejected = false,
  }) async {
    final dir = cfg.updateDirective;
    final rel = dir.release;
    if (!cfg.isActive ||
        !dir.isForced ||
        (rel == null && dir.mode != 'rollback') ||
        !onlineReachable ||
        cfg.serverSigningPublicKey.isEmpty) {
      // Only clear failed-update suppression when a valid signed directive turns updates off;
      // never clear suppression because of a temporary signature/network rejection!
      if (!updateRejected &&
          onlineReachable &&
          cfg.serverSigningPublicKey.isNotEmpty &&
          dir.mode == 'off') {
        await _clearFailedUpdate();
      }
      if (state.updateProgress != null) reportUpdate('已撤回更新');
      _idleInstallTimer?.cancel();
      _idleInstallTimer = null;
      if (state.forcedUpdateRequired ||
          state.updateReadyToInstall ||
          state.updateRestarting) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
          clearReadyUpdate: true,
          updateRestarting: false,
        );
      }
      return;
    }

    // F3: Verify server Ed25519 signature over update directive when public key is pinned!
    if (cfg.serverSigningPublicKey.isNotEmpty) {
      final verified = await CentralControlRepository.verifyEd25519Signature(
        publicKeyBase64: cfg.serverSigningPublicKey,
        payload: dir.canonicalSignPayload(),
        signatureBase64: dir.signature,
      );
      if (!verified) {
        if (state.forcedUpdateRequired) {
          state = state.copyWith(
            forcedUpdateRequired: false,
            clearForcedUpdateAsset: true,
          );
        }
        return;
      }
    }

    final targetVer = dir.targetVersion.isNotEmpty
        ? dir.targetVersion
        : rel?.version ?? '';
    if (targetVer.isEmpty) return;

    // F1: Honor allowSkip & snooze escape hatches!
    if (dir.timing == 'confirm' &&
        dir.allowSkip &&
        cfg.skippedUpdateVersion == targetVer) {
      if (state.forcedUpdateRequired) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
        );
      }
      return;
    }
    if (dir.timing == 'confirm' &&
        _forcedUpdateSnoozeUntil != null &&
        DateTime.now().isBefore(_forcedUpdateSnoozeUntil!)) {
      return;
    }

    final cmp = SignedUpdateRepository.compareVersions(
      targetVer,
      AppConstants.appVersion,
    );
    final isRollback = dir.mode == 'rollback';
    final needsUpdate = (dir.mode == 'pinned' || isRollback)
        ? cmp != 0
        : (dir.mode == 'latest' && cmp > 0);
    if (!needsUpdate) {
      _idleInstallTimer?.cancel();
      _idleInstallTimer = null;
      if (state.forcedUpdateRequired ||
          state.updateReadyToInstall ||
          state.updateRestarting) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
          clearReadyUpdate: true,
          updateRestarting: false,
        );
      }
      return;
    }

    // F1: STRICT platform match — NEVER fall back to another OS's installer,
    // and NEVER lock screen if no matching installer exists for this OS!
    final plat = currentPlatform();
    final picked = rel?.usableAssets
        .where(
          (a) =>
              a.platform == plat &&
              a.sha256.isNotEmpty &&
              a.name.toLowerCase().endsWith(
                plat == 'windows' ? '.zip' : '.tar.gz',
              ),
        )
        .firstOrNull;
    final usePrevious = isRollback && await hasPreviousVersion(targetVer);
    // Suppress both silent and confirm retries when this exact (version, sha256) already rolled back.
    if (picked != null || usePrevious) {
      await _lastInstallStatus();
      final failed = await _readFailedUpdate();
      if (failed != null) {
        final targetSha = (picked?.sha256 ?? '').toLowerCase();
        final sameBad =
            failed['version'] == targetVer &&
            (failed['sha256']!.isEmpty ||
                targetSha.isEmpty ||
                failed['sha256'] == targetSha);
        if (sameBad) {
          reportUpdate('v$targetVer 曾回滚失败，已抑制自动重试（等待管理员撤回或更换安装包）');
          if (state.forcedUpdateRequired) {
            state = state.copyWith(
              forcedUpdateRequired: false,
              clearForcedUpdateAsset: true,
            );
          }
          return;
        }
        await _clearFailedUpdate();
      }
    }
    if (dir.timing != 'confirm' && (picked != null || usePrevious)) {
      if (state.forcedUpdateRequired) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
        );
      }
      if (!_downloading &&
          (_retryAfter == null || DateTime.now().isAfter(_retryAfter!))) {
        unawaited(
          _silentUpdate(cfg, picked, targetVer, usePrevious, _bootCheck),
        );
      }
      return;
    }
    if (picked == null) {
      reportUpdate('未提供可用的 $plat 用户版安装包，请管理员缓存对应版本');
      if (state.forcedUpdateRequired) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
        );
      }
      return;
    }

    final serverUrl = picked.serverDownloadUrl.isNotEmpty
        ? '${cfg.normalizedServerUrl}${picked.serverDownloadUrl}'
        : '';
    final resolvedAsset = UpdateReleaseAsset(
      name: picked.name,
      downloadUrl: picked.upstreamUrl,
      size: picked.size,
      sha256Url: picked.sha256Url,
      expectedSha256: picked.sha256,
      serverDownloadUrl: serverUrl,
    );

    if (!ref.mounted) return;
    state = state.copyWith(
      forcedUpdateRequired: true,
      forcedUpdateAsset: resolvedAsset,
      forcedUpdateAssetId: picked.id,
      forcedUpdateTargetVersion: targetVer,
      forcedUpdateNotes: rel?.notes ?? '',
      forcedUpdateMessage: dir.message.isNotEmpty
          ? dir.message
          : (isRollback
                ? '${cfg.orgName} 管理员指定回退至 v$targetVer，请按提示更新。'
                : '${cfg.orgName} 已推送更新版本 v$targetVer，请尽快升级。'),
      forcedUpdateIsPinned: dir.mode == 'pinned',
      forcedUpdateAllowSkip: dir.allowSkip,
      forcedUpdateIsRollback: isRollback,
    );
  }

  void dismissUpdateBanner() {
    if (ref.mounted && state.updateReadyToInstall) {
      state = state.copyWith(updateBannerDismissed: true);
    }
  }

  void _scheduleIdleInstallCheck(
    CentralControlConfig cfg,
    CentralReleaseAsset? asset,
    String version,
    bool local,
  ) {
    _idleInstallTimer?.cancel();
    final dir = cfg.updateDirective;
    final atStartup = !startedByUpdater && _sinceLaunch.elapsed.inMinutes < 30;
    final shouldPoll =
        dir.timing == 'idle' ||
        dir.timing == 'window' ||
        (dir.timing == 'startup' && atStartup);
    if (!shouldPoll) return;
    final remaining = boardIdleRemaining();
    final wait = remaining > Duration.zero
        ? remaining + const Duration(seconds: 2)
        : const Duration(seconds: 30);
    _idleInstallTimer = Timer(wait, () {
      _idleInstallTimer = null;
      if (!ref.mounted || _downloading || state.updateRestarting) return;
      final latestCfg = ref.read(homeworkControllerProvider).db.control;
      if (!latestCfg.isActive ||
          latestCfg.deviceToken != cfg.deviceToken ||
          latestCfg.updateDirective.signature != dir.signature) {
        return;
      }
      unawaited(_silentUpdate(latestCfg, asset, version, local, false));
    });
  }

  String _formatWaitingStatus(
    CentralUpdateDirective dir,
    String version, {
    required bool atStartup,
    required bool inAllowedTiming,
  }) {
    if (dir.timing == 'startup' && !atStartup) {
      return 'v$version 已下载就绪 · 等待下次启动（可立即重启更新）';
    }
    if (dir.timing == 'window' && !inAllowedTiming) {
      return 'v$version 已下载就绪 · 等待维护时段 ${dir.windowStart}-${dir.windowEnd}（可立即重启）';
    }
    if (!dir.bypassesIdleWait && boardInUse) {
      final secs = boardIdleRemaining().inSeconds.clamp(
        1,
        kBoardIdleRestartDelay.inSeconds,
      );
      final waitLabel = secs >= 60 ? '约 ${(secs / 60).ceil()} 分钟' : '约 $secs 秒';
      return 'v$version 已下载就绪 · 无人操作$waitLabel后自动重启（可立即重启）';
    }
    return 'v$version 已下载就绪 · 可点击立即重启更新';
  }

  Future<void> _silentUpdate(
    CentralControlConfig cfg,
    CentralReleaseAsset? asset,
    String version,
    bool local,
    bool boot, {
    bool forceNow = false,
  }) async {
    _downloading = true;
    final dir = cfg.updateDirective;
    bool current() =>
        ref.mounted &&
        ref.read(homeworkControllerProvider).db.control.deviceToken ==
            cfg.deviceToken &&
        ref
                .read(homeworkControllerProvider)
                .db
                .control
                .updateDirective
                .signature ==
            dir.signature;
    try {
      if (!forceNow &&
          (Platform.environment['ZUOYETIE_RECOVERED'] == version ||
              (startedByUpdater && _sinceLaunch.elapsed.inSeconds < 10))) {
        return;
      }
      final data = await ref
          .read(homeworkRepositoryProvider)
          .getDataDirectoryPath();
      final cache = p.join(data, 'updates');
      String file = '';
      if (!local && asset != null) {
        file = p.join(cache, p.basename(asset.name));
        final existing = File(file);
        if (_preparedSha != asset.sha256 &&
            await existing.exists() &&
            await existing.length() == asset.size) {
          final hash = await fileSha256(existing);
          if (hash.bytes
                  .map((b) => b.toRadixString(16).padLeft(2, '0'))
                  .join() ==
              asset.sha256) {
            _preparedSha = asset.sha256;
          }
        }
        if (_preparedSha != asset.sha256 || !await existing.exists()) {
          reportUpdate('正在连接集控 · v$version', -1);
          final result = await ref
              .read(updateRepositoryProvider)
              .downloadReleaseAsset(
                asset: UpdateReleaseAsset(
                  name: asset.name,
                  downloadUrl: asset.upstreamUrl,
                  size: asset.size,
                  expectedSha256: asset.sha256,
                  serverDownloadUrl: asset.serverDownloadUrl.isNotEmpty
                      ? '${cfg.normalizedServerUrl}${asset.serverDownloadUrl}'
                      : '',
                ),
                destinationDir: cache,
                authBearerToken: cfg.deviceToken,
                assetId: asset.id,
                preferServerDownload: dir.preferServerDownload,
                serverSigningPublicKey: cfg.serverSigningPublicKey,
                isCancelled: () => !current(),
                onProgress: (progress) {
                  if (!current()) return;
                  final value = progress.fraction;
                  reportUpdate(
                    '后台下载 v$version · ${value == null ? "${progress.receivedBytes ~/ 1024} KB" : "${(value * 100).floor()}%"}',
                    value ?? -1,
                  );
                },
              );
          file = result.filePath;
          _preparedSha = result.sha256Hex;
        }
      }
      if (!current()) return;
      final forceRequested = forceNow || _forceRestartRequested;
      _forceRestartRequested = false;
      final atStartup =
          !startedByUpdater && _sinceLaunch.elapsed.inMinutes < 30;
      bool canAutoInstall() {
        if (forceRequested) return true;
        final allowed = dir.canInstall(cfg.adjustedNow(), atStartup: atStartup);
        if (!allowed) return false;
        return dir.bypassesIdleWait || !boardInUse;
      }

      final isNewReadyVersion =
          !state.updateReadyToInstall || state.readyUpdateVersion != version;
      if (!canAutoInstall()) {
        final inAllowedTiming = dir.canInstall(
          cfg.adjustedNow(),
          atStartup: atStartup,
        );
        final waitText = _formatWaitingStatus(
          dir,
          version,
          atStartup: atStartup,
          inAllowedTiming: inAllowedTiming,
        );
        if (ref.mounted) {
          state = state.copyWith(
            updateStatus: waitText,
            updateProgress: null,
            updateReadyToInstall: true,
            readyUpdateVersion: version,
            readyUpdateFilePath: file,
            readyUpdateSha256: (asset?.sha256 ?? '').toLowerCase(),
            readyUpdateIsRollback: local,
            updateRestarting: false,
            updateBannerDismissed: isNewReadyVersion
                ? false
                : state.updateBannerDismissed,
          );
        }
        unawaited(_reportInstallPhase());
        _scheduleIdleInstallCheck(cfg, asset, version, local);
        return;
      }
      _idleInstallTimer?.cancel();
      _idleInstallTimer = null;
      // Recheck after download to honor revocations, class changes and time windows.
      final fresh = await _repo.fetchDeviceState(
        cfg,
        machineId: _machineId,
        macAddress: _macAddress,
      );
      if (!current() ||
          !canAutoInstall() ||
          fresh.config.updateDirective.signature != dir.signature) {
        reportUpdate('更新计划已变更，暂缓安装');
        return;
      }
      if (ref.mounted) {
        state = state.copyWith(
          updateStatus: '校验运行库 · 即将重启至 v$version',
          updateProgress: -1,
          updateReadyToInstall: true,
          readyUpdateVersion: version,
          readyUpdateFilePath: file,
          readyUpdateSha256: (asset?.sha256 ?? '').toLowerCase(),
          readyUpdateIsRollback: local,
          updateRestarting: true,
          updateBannerDismissed: false,
        );
      }
      await ref.read(homeworkControllerProvider.notifier).flushPendingWrites();
      try {
        final pending = await _pendingUpdateFile();
        await pending.writeAsString(
          jsonEncode(<String, dynamic>{
            'version': version,
            'sha256': (asset?.sha256 ?? '').toLowerCase(),
          }),
          flush: true,
        );
      } catch (_) {}
      await _reportInstallPhase();
      await prepareInstaller(
        file,
        sha256: asset?.sha256 ?? '',
        version: version,
        rollback: local,
      );
      if (ref.mounted) {
        reportUpdate('安装程序已就绪 · 等待重启');
        await _reportInstallPhase();
      }
      await ref.read(desktopShellControllerProvider.notifier).quitForInstall();
    } catch (e) {
      _preparedSha = '';
      _retryAfter = DateTime.now().add(const Duration(minutes: 10));
      if (current()) {
        state = state.copyWith(
          updateStatus: '更新失败 v$version · $e',
          updateProgress: null,
          updateRestarting: false,
        );
      }
    } finally {
      _downloading = false;
    }
  }

  /// Immediately verifies, downloads if needed, and restarts into the active
  /// Central Control target update without waiting for idle or maintenance window.
  Future<({bool ok, String message})> restartToApplyUpdateNow({
    Future<void> Function(String version)? onBeforeQuit,
  }) async {
    if (kIsWeb) {
      return (ok: false, message: '网页端不支持本地重启更新');
    }
    if (state.updateRestarting) {
      return (ok: true, message: '正在准备重启应用更新');
    }
    if (_downloading) {
      _forceRestartRequested = true;
      if (ref.mounted) {
        state = state.copyWith(
          updateBannerDismissed: false,
          updateStatus: '收到立即重启请求 · 下载完成后将立刻重启安装',
          updateProgress: state.updateProgress ?? -1,
        );
      }
      return (ok: true, message: '正在下载更新，完成后将立即重启安装');
    }

    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isManagedDevice) {
      return (ok: false, message: '当前设备未加入集控中心');
    }

    _retryAfter = null;
    _forcedUpdateSnoozeUntil = null;
    _idleInstallTimer?.cancel();
    _idleInstallTimer = null;
    _downloading = true;

    if (ref.mounted) {
      state = state.copyWith(
        updateRestarting: true,
        updateBannerDismissed: false,
        updateStatus: '正在校验更新并准备立即重启...',
        updateProgress: -1,
      );
    }

    try {
      await _ensureHardwareIdentity();
      final snap = await _repo.fetchDeviceState(
        cfg,
        machineId: _machineId,
        macAddress: _macAddress,
      );
      if (!ref.mounted) {
        return (ok: false, message: '设备状态已卸载');
      }
      final latestCfg = snap.config;
      await ref
          .read(homeworkControllerProvider.notifier)
          .updateCentralControlConfig(latestCfg);
      final dir = latestCfg.updateDirective;
      final rel = dir.release;
      if (!latestCfg.isActive ||
          !dir.isForced ||
          (rel == null && dir.mode != 'rollback') ||
          latestCfg.serverSigningPublicKey.isEmpty) {
        state = state.copyWith(
          updateRestarting: false,
          clearReadyUpdate: true,
          updateStatus: '集控当前未下发有效更新',
          updateProgress: null,
        );
        return (ok: false, message: '集控当前未下发有效更新');
      }
      final sigOk = await CentralControlRepository.verifyEd25519Signature(
        publicKeyBase64: latestCfg.serverSigningPublicKey,
        payload: dir.canonicalSignPayload(),
        signatureBase64: dir.signature,
      );
      if (!sigOk) {
        state = state.copyWith(
          updateRestarting: false,
          updateStatus: '更新指令签名校验失败，已拒绝重启',
          updateProgress: null,
        );
        return (ok: false, message: '更新指令签名校验失败');
      }
      final targetVer = dir.targetVersion.isNotEmpty
          ? dir.targetVersion
          : rel?.version ?? '';
      if (targetVer.isEmpty) {
        state = state.copyWith(
          updateRestarting: false,
          clearReadyUpdate: true,
          updateStatus: '未指定目标版本',
          updateProgress: null,
        );
        return (ok: false, message: '未指定目标版本');
      }
      final cmp = SignedUpdateRepository.compareVersions(
        targetVer,
        AppConstants.appVersion,
      );
      final isRollback = dir.mode == 'rollback';
      final needsUpdate = (dir.mode == 'pinned' || isRollback)
          ? cmp != 0
          : (dir.mode == 'latest' && cmp > 0);
      if (!needsUpdate) {
        state = state.copyWith(
          updateRestarting: false,
          clearReadyUpdate: true,
          updateStatus: '当前已是目标版本 v${AppConstants.appVersion}',
          updateProgress: null,
        );
        return (
          ok: false,
          message: '当前已是目标版本 v${AppConstants.appVersion}，无需重启',
        );
      }

      final plat = currentPlatform();
      final picked = rel?.usableAssets
          .where(
            (a) =>
                a.platform == plat &&
                a.sha256.isNotEmpty &&
                a.name.toLowerCase().endsWith(
                  plat == 'windows' ? '.zip' : '.tar.gz',
                ),
          )
          .firstOrNull;
      final usePrevious = isRollback && await hasPreviousVersion(targetVer);
      if (picked == null && !usePrevious) {
        state = state.copyWith(
          updateRestarting: false,
          updateStatus: '未提供可用的 $plat 安装包，请管理员先缓存对应版本',
          updateProgress: null,
        );
        return (ok: false, message: '未提供可用的 $plat 安装包');
      }

      final data = await ref
          .read(homeworkRepositoryProvider)
          .getDataDirectoryPath();
      final cache = p.join(data, 'updates');
      var file = '';
      if (!usePrevious && picked != null) {
        file = p.join(cache, p.basename(picked.name));
        final existing = File(file);
        var shaOk = false;
        if (await existing.exists() && await existing.length() == picked.size) {
          final hash = await fileSha256(existing);
          final actual = hash.bytes
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join();
          if (actual.toLowerCase() == picked.sha256.toLowerCase()) {
            _preparedSha = actual;
            shaOk = true;
          }
        }
        if (!shaOk) {
          final result = await ref
              .read(updateRepositoryProvider)
              .downloadReleaseAsset(
                asset: UpdateReleaseAsset(
                  name: picked.name,
                  downloadUrl: picked.upstreamUrl,
                  size: picked.size,
                  expectedSha256: picked.sha256,
                  serverDownloadUrl: picked.serverDownloadUrl.isNotEmpty
                      ? '${latestCfg.normalizedServerUrl}${picked.serverDownloadUrl}'
                      : '',
                ),
                destinationDir: cache,
                authBearerToken: latestCfg.deviceToken,
                assetId: picked.id,
                preferServerDownload: dir.preferServerDownload,
                serverSigningPublicKey: latestCfg.serverSigningPublicKey,
                onProgress: (progress) {
                  if (!ref.mounted) return;
                  final value = progress.fraction;
                  reportUpdate(
                    '正在下载 v$targetVer · ${value == null ? "${progress.receivedBytes ~/ 1024} KB" : "${(value * 100).floor()}%"}',
                    value ?? -1,
                  );
                },
              );
          file = result.filePath;
          _preparedSha = result.sha256Hex;
        }
      }

      if (!ref.mounted) {
        return (ok: false, message: '设备状态已卸载');
      }
      state = state.copyWith(
        updateStatus: '校验运行库 · 正在立即重启至 v$targetVer',
        updateProgress: -1,
        updateReadyToInstall: true,
        readyUpdateVersion: targetVer,
        readyUpdateFilePath: file,
        readyUpdateSha256: (picked?.sha256 ?? '').toLowerCase(),
        readyUpdateIsRollback: usePrevious,
        updateRestarting: true,
      );
      await ref.read(homeworkControllerProvider.notifier).flushPendingWrites();
      try {
        final pending = await _pendingUpdateFile();
        await pending.writeAsString(
          jsonEncode(<String, dynamic>{
            'version': targetVer,
            'sha256': (picked?.sha256 ?? '').toLowerCase(),
          }),
          flush: true,
        );
      } catch (_) {}
      await _reportInstallPhase();
      await prepareInstaller(
        file,
        sha256: picked?.sha256 ?? '',
        version: targetVer,
        rollback: usePrevious,
      );
      if (onBeforeQuit != null) {
        await onBeforeQuit(targetVer);
      }
      if (ref.mounted) {
        reportUpdate('安装程序已就绪 · 等待重启');
        await _reportInstallPhase();
      }
      await ref.read(desktopShellControllerProvider.notifier).quitForInstall();
      return (ok: true, message: '已开始立即重启更新至 v$targetVer');
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (ref.mounted) {
        state = state.copyWith(
          updateRestarting: false,
          updateStatus: '立即重启更新失败 · $msg',
          updateProgress: null,
        );
      }
      return (ok: false, message: '立即重启更新失败：$msg');
    } finally {
      _downloading = false;
    }
  }

  /// F1: Safe classroom escape hatch — dismisses update prompt for 30 minutes.
  void snoozeForcedUpdate({Duration duration = const Duration(minutes: 30)}) {
    _forcedUpdateSnoozeUntil = DateTime.now().add(duration);
    state = state.copyWith(
      forcedUpdateRequired: false,
      clearForcedUpdateAsset: true,
    );
  }

  /// F1: Persists skipped version when server directive sets `allowSkip: true`.
  Future<void> skipForcedUpdateVersion(String version) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive || version.trim().isEmpty) return;
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(
          cfg.copyWith(skippedUpdateVersion: version.trim()),
        );
    state = state.copyWith(
      forcedUpdateRequired: false,
      clearForcedUpdateAsset: true,
    );
  }

  /// Resolves the best update asset for manual checks in About -> AppUpdateCard,
  /// defaulting to the Central Control server's cached installer when connected.
  Future<UpdateCheckResult?> buildManagedUpdateCheckResult() async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive) return null;
    final dir = cfg.updateDirective;
    final rel = dir.release;
    if (dir.mode == 'off' ||
        cfg.effectivePolicy.lockSettings ||
        rel == null ||
        state.syncingState ||
        state.lastError.isNotEmpty ||
        cfg.serverSigningPublicKey.isEmpty ||
        !await CentralControlRepository.verifyEd25519Signature(
          publicKeyBase64: cfg.serverSigningPublicKey,
          payload: dir.canonicalSignPayload(),
          signatureBase64: dir.signature,
        )) {
      return null;
    }

    final plat = currentPlatform();
    final assets = <UpdateReleaseAsset>[
      for (final a in rel.usableAssets)
        if (a.platform == plat &&
            a.sha256.isNotEmpty &&
            a.name.toLowerCase().endsWith(
              plat == 'windows' ? '.zip' : '.tar.gz',
            ))
          UpdateReleaseAsset(
            name: a.name,
            downloadUrl: a.upstreamUrl,
            size: a.size,
            sha256Url: a.sha256Url,
            expectedSha256: a.sha256,
            serverDownloadUrl: a.serverDownloadUrl.isNotEmpty
                ? '${cfg.normalizedServerUrl}${a.serverDownloadUrl}'
                : '',
          ),
    ];

    final targetVer = dir.targetVersion.isNotEmpty
        ? dir.targetVersion
        : rel.version;
    final cmp = SignedUpdateRepository.compareVersions(
      targetVer,
      AppConstants.appVersion,
    );
    final hasUpdate = (dir.mode == 'pinned' || dir.mode == 'rollback')
        ? cmp != 0
        : cmp > 0;
    if (assets.isEmpty) return null;
    final cachedOnServer = assets.any((a) => a.serverDownloadUrl.isNotEmpty);
    return UpdateCheckResult(
      hasUpdate: hasUpdate,
      signatureVerified: assets.any(
        (a) => a.expectedSha256.isNotEmpty || a.sha256Url.isNotEmpty,
      ),
      currentVersion: AppConstants.appVersion,
      latestVersion: targetVer,
      isPreRelease: rel.isPreRelease,
      tagName: rel.tagName,
      releaseUrl: rel.htmlUrl,
      releaseNotes: rel.notes,
      publishedAt: rel.publishedAt,
      recommendedAsset: assets.isNotEmpty ? assets.first : null,
      platformAssets: assets,
      message: hasUpdate
          ? '集控推送版本 v$targetVer${cachedOnServer ? '（集控服务器已缓存，高速直下）' : ''}'
          : '已与集控版本 v${AppConstants.appVersion} 同步',
    );
  }

  Future<void> _syncManagedThemes(CentralControlConfig cfg) async {
    final themeLib = ref.read(themeLibraryProvider.notifier);
    final persistedShas = Map<String, String>.from(
      cfg.installedManagedThemeShas,
    );
    final activeIds = <String>{for (final d in cfg.managedThemes) d.id};
    var shasChanged = false;
    String? themeToActivate;

    final removedIds = persistedShas.keys
        .where((id) => !activeIds.contains(id))
        .toList();
    for (final id in removedIds) {
      await themeLib.removeManagedPackById(id);
      persistedShas.remove(id);
      shasChanged = true;
    }

    for (final directive in cfg.managedThemes) {
      if (cfg.serverSigningPublicKey.isEmpty || directive.sha256.isEmpty) {
        continue;
      }
      final alreadyInstalled = ref
          .read(themeLibraryProvider)
          .any((t) => !t.builtIn && t.id == directive.id);
      final shaMatched =
          alreadyInstalled && persistedShas[directive.id] == directive.sha256;

      if (!shaMatched) {
        try {
          final sigOk = await CentralControlRepository.verifyEd25519Signature(
            publicKeyBase64: cfg.serverSigningPublicKey,
            payload: directive.canonicalSignPayload(),
            signatureBase64: directive.signature,
          );
          if (!sigOk) {
            _addRejection('主题包 ${directive.id} 签名校验失败');
            continue;
          }
          final bytes = await _repo.downloadThemePackBytes(
            cfg,
            directive.downloadUrl,
          );
          final digest = await Sha256().hash(bytes);
          final actualHex = digest.bytes
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join();
          if (actualHex.toLowerCase() != directive.sha256.toLowerCase()) {
            _addRejection('主题包 ${directive.id} 摘要校验失败');
            continue;
          }
          final pack = await ThemePack.decode(bytes);
          if (pack.id != directive.id) {
            _addRejection('主题包 ${directive.id} 标识不匹配');
            continue;
          }
          await themeLib.syncManagedPack(pack);
          persistedShas[directive.id] = directive.sha256;
          shasChanged = true;
        } catch (e) {
          _addRejection('主题包 ${directive.id} 安装失败：$e');
          continue;
        }
      }

      if (directive.mode == 'lock' || directive.mode == 'apply') {
        themeToActivate ??= directive.id;
      }
    }

    if (ref.mounted && removedIds.isNotEmpty) {
      final activeTheme = ref.read(homeworkControllerProvider).db.prefs.theme;
      final stillExists = ref
          .read(themeLibraryProvider)
          .any((p) => p.id == activeTheme);
      if (!stillExists) {
        await ref
            .read(homeworkControllerProvider.notifier)
            .setTheme('light', bypassLock: true);
      }
    }

    if (shasChanged && ref.mounted) {
      final latestCfg = ref.read(homeworkControllerProvider).db.control;
      await ref
          .read(homeworkControllerProvider.notifier)
          .updateCentralControlConfig(
            latestCfg.copyWith(installedManagedThemeShas: persistedShas),
          );
    }

    final desiredPolicyTheme = cfg.effectivePolicy.theme;
    final targetTheme = desiredPolicyTheme.isNotEmpty
        ? desiredPolicyTheme
        : themeToActivate;
    if (targetTheme != null &&
        targetTheme.isNotEmpty &&
        ref.mounted &&
        ref.read(themeLibraryProvider).any((t) => t.id == targetTheme) &&
        ref.read(homeworkControllerProvider).db.prefs.theme != targetTheme) {
      await ref
          .read(homeworkControllerProvider.notifier)
          .setTheme(targetTheme, bypassLock: true);
    }
  }

  /// M3 + F3 + Section 6:
  /// - Persists installed plugin SHA-256 map in DB so reboot NEVER re-downloads unchanged plugins;
  /// - Auto-uninstalls previously managed plugins that were unassigned by admin;
  /// - Verifies Ed25519 signature + bundle SHA-256 before installing;
  /// - Strips/blocks unapproved Node runtime scripts unless admin & policy allow Node.
  Future<void> _syncManagedPlugins(CentralControlConfig cfg) async {
    if (kIsWeb) return;
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    final pluginRepo = ref.read(pluginRepositoryProvider);
    final persistedShas = Map<String, String>.from(
      cfg.installedManagedPluginShas,
    );
    final activeDirectiveIds = <String>{
      for (final d in cfg.managedPlugins)
        if (d.mode != 'blocked') d.id,
    };

    var changed = false;
    var shasChanged = false;

    // M3: Remove managed plugins that were previously installed by Central Control
    // and have now been unassigned from this classroom/device — EXCEPT plugins
    // currently rejected due to a bad server signature/digest (disable only, never wipe!).
    final removedIds = persistedShas.keys
        .where(
          (id) =>
              !activeDirectiveIds.contains(id) &&
              !_rejectedPluginIds.contains(id),
        )
        .toList();
    for (final id in removedIds) {
      await pluginCtrl.setPluginEnabled(id, false);
      await pluginCtrl.removePlugin(id);
      persistedShas.remove(id);
      shasChanged = true;
    }
    for (final id in _rejectedPluginIds) {
      await pluginCtrl.setPluginEnabled(id, false);
    }

    final failedPluginIds = <String>{..._rejectedPluginIds};

    for (final directive in cfg.managedPlugins) {
      if (cfg.serverSigningPublicKey.isEmpty || directive.sha256.isEmpty) {
        failedPluginIds.add(directive.id);
        await pluginCtrl.setPluginEnabled(directive.id, false);
        continue;
      }
      if (directive.mode == 'blocked') {
        await pluginCtrl.setPluginEnabled(directive.id, false);
        await pluginCtrl.removePlugin(directive.id);
        if (persistedShas.remove(directive.id) != null) shasChanged = true;
        continue;
      }

      final currentPlugins = ref.read(pluginControllerProvider).plugins;
      final alreadyInstalled = currentPlugins.any(
        (p) => p.id == directive.id && p.version == directive.version,
      );
      final shaMatched =
          directive.sha256.isNotEmpty &&
          persistedShas[directive.id] == directive.sha256;
      final integrityOk =
          alreadyInstalled &&
          shaMatched &&
          await pluginRepo.verifyManagedPluginIntegrity(
            directive.id,
            directive.sha256,
          );

      if (!integrityOk) {
        try {
          // F3: Verify server Ed25519 signature on plugin directive before downloading!
          if (cfg.serverSigningPublicKey.isNotEmpty) {
            final sigOk = await CentralControlRepository.verifyEd25519Signature(
              publicKeyBase64: cfg.serverSigningPublicKey,
              payload: directive.canonicalSignPayload(),
              signatureBase64: directive.signature,
            );
            if (!sigOk) {
              failedPluginIds.add(directive.id);
              await pluginCtrl.setPluginEnabled(directive.id, false);
              _addRejection('插件 ${directive.id} 签名校验失败已禁用');
              continue;
            }
          }
          final bundle = await _repo.downloadPluginBundle(
            cfg,
            directive.downloadUrl,
          );
          // F3: Verify downloaded bundle SHA-256 against signed directive SHA-256!
          if (directive.sha256.isNotEmpty) {
            final coreBundleJson = jsonEncode(<String, dynamic>{
              'id': bundle['id'],
              'version': bundle['version'],
              'hasNodeRuntime': bundle['hasNodeRuntime'],
              'manifest': bundle['manifest'],
              'files': bundle['files'],
            });
            final digest = await Sha256().hash(utf8.encode(coreBundleJson));
            final actualHex = digest.bytes
                .map((b) => b.toRadixString(16).padLeft(2, '0'))
                .join();
            if (actualHex.toLowerCase() != directive.sha256.toLowerCase()) {
              failedPluginIds.add(directive.id);
              await pluginCtrl.setPluginEnabled(directive.id, false);
              _addRejection('插件 ${directive.id} 包摘要校验失败已禁用');
              continue;
            }
          }
          final installed = await pluginRepo.installFromBundle(
            bundle,
            bundleSha256: directive.sha256,
          );
          if (installed != null) {
            persistedShas[directive.id] = directive.sha256;
            changed = true;
            shasChanged = true;
          } else {
            failedPluginIds.add(directive.id);
            await pluginCtrl.setPluginEnabled(directive.id, false);
            _addRejection('插件 ${directive.id} 安装失败已禁用');
          }
        } catch (_) {
          failedPluginIds.add(directive.id);
          await pluginCtrl.setPluginEnabled(directive.id, false);
          _addRejection(
            alreadyInstalled
                ? '插件 ${directive.id} 本地完整性校验失败且重装失败，已保持禁用'
                : '插件 ${directive.id} 下载或校验失败已禁用',
          );
          // Best-effort remote install; retry on next refresh
        }
      }
    }

    if (changed) {
      await pluginCtrl.reload();
    }

    if (shasChanged && ref.mounted) {
      final latestCfg = ref.read(homeworkControllerProvider).db.control;
      if (latestCfg.isActive) {
        await ref
            .read(homeworkControllerProvider.notifier)
            .updateCentralControlConfig(
              latestCfg.copyWith(installedManagedPluginShas: persistedShas),
            );
      }
    }

    // Apply required/optional enablement & managed setting presets
    // NEVER re-enable any plugin that failed signature/SHA/integrity checks!
    for (final directive in cfg.managedPlugins) {
      if (directive.mode == 'blocked' ||
          failedPluginIds.contains(directive.id)) {
        continue;
      }
      if (directive.mode == 'required') {
        await pluginCtrl.setPluginEnabled(directive.id, true);
      }
      if (directive.presetSettings.isNotEmpty &&
          (directive.lockSettings ||
              cfg.installedManagedPluginShas[directive.id] !=
                  directive.sha256)) {
        for (final e in directive.presetSettings.entries) {
          await pluginCtrl.updatePluginSetting(directive.id, e.key, e.value);
        }
      }
    }
  }

  void _recordHandledCommandId(String id) {
    if (_handledCommandIds.add(id)) {
      _handledCommandOrder.add(id);
      // L4: Bounded command dedupe ring buffer so memory never grows unbounded.
      while (_handledCommandOrder.length > _maxTrackedCommands) {
        final oldest = _handledCommandOrder.removeAt(0);
        _handledCommandIds.remove(oldest);
      }
    }
  }

  Future<void> _processCommands(List<CentralCommand> commands) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive) return;

    final nextPopups = List<CentralCommand>.from(state.pendingPopups);
    var popupsChanged = false;
    final nowMs = cfg.adjustedNow().millisecondsSinceEpoch;

    for (final cmd in commands) {
      if (cfg.serverSigningPublicKey.isEmpty) continue;
      if (cmd.id.isEmpty ||
          (_handledCommandIds.contains(cmd.id) && cmd.type != 'clear_day')) {
        continue;
      }
      if (cmd.expiresAt > 0 && cmd.expiresAt < nowMs) {
        _recordHandledCommandId(cmd.id);
        continue;
      }

      // F3: Verify server Ed25519 signature on incoming command when pinned!
      if (cfg.serverSigningPublicKey.isNotEmpty) {
        final ok = await CentralControlRepository.verifyEd25519Signature(
          publicKeyBase64: cfg.serverSigningPublicKey,
          payload: cmd.canonicalSignPayload(),
          signatureBase64: cmd.signature,
        );
        if (!ok) {
          _recordHandledCommandId(cmd.id);
          unawaited(
            _safeAck(cfg, cmd.id, ok: false, message: '指令签名校验失败，已拒绝执行'),
          );
          continue;
        }
      }

      _recordHandledCommandId(cmd.id);

      switch (cmd.type) {
        case 'popup':
          if (!nextPopups.any((p) => p.id == cmd.id)) {
            nextPopups.add(cmd);
            popupsChanged = true;
          }
          break;
        case 'sync_now':
          unawaited(ref.read(homeworkControllerProvider.notifier).syncNow());
          unawaited(_safeAck(cfg, cmd.id, message: '已执行同步'));
          break;
        case 'set_theme':
          final theme = (cmd.payload['theme'] ?? '').toString().trim();
          if (theme.isNotEmpty) {
            await ref
                .read(homeworkControllerProvider.notifier)
                .setTheme(theme, bypassLock: true);
          }
          unawaited(_safeAck(cfg, cmd.id, message: '已切换主题 $theme'));
          break;
        case 'clear_day':
          // H3: Require explicit YYYY-MM-DD date in payload; NEVER blindly wipe active view!
          final targetDate = (cmd.payload['date'] ?? '').toString().trim();
          if (ZuoyetieDateUtils.isValidDateKey(targetDate)) {
            final root = await ref
                .read(homeworkRepositoryProvider)
                .getDataDirectoryPath();
            final receipts = File(p.join(root, 'clear-receipts.json'));
            Map<String, dynamic> seen = <String, dynamic>{};
            try {
              if (await receipts.exists()) {
                final decoded = jsonDecode(await receipts.readAsString());
                if (decoded is Map<String, dynamic>) seen = decoded;
              }
            } catch (_) {
              seen = <String, dynamic>{};
            }
            if (seen.containsKey(cmd.id)) {
              unawaited(_safeAck(cfg, cmd.id, message: '已处理，未重复清空'));
              break;
            }
            await ref
                .read(homeworkControllerProvider.notifier)
                .clearDate(targetDate);
            seen.removeWhere((_, expires) => expires is int && expires < nowMs);
            seen[cmd.id] = cmd.expiresAt > 0
                ? cmd.expiresAt
                : nowMs + const Duration(days: 7).inMilliseconds;
            try {
              final temp = File('${receipts.path}.tmp');
              await temp.writeAsString(jsonEncode(seen), flush: true);
              await temp.rename(receipts.path);
            } catch (_) {}
            unawaited(_safeAck(cfg, cmd.id, message: '已清空 $targetDate 看板'));
          } else {
            unawaited(
              _safeAck(cfg, cmd.id, ok: false, message: '清屏指令缺少有效日期参数，已忽略'),
            );
          }
          break;
        case 'reload_plugins':
          await _syncManagedPlugins(cfg);
          await ref.read(pluginControllerProvider.notifier).reload();
          unawaited(_safeAck(cfg, cmd.id, message: '已重载插件'));
          break;
        case 'check_update':
          _retryAfter = null;
          await _evaluateForcedUpdate(cfg, onlineReachable: true);
          unawaited(_safeAck(cfg, cmd.id, message: '已检查更新'));
          break;
        case 'restart_update':
          _retryAfter = null;
          _forcedUpdateSnoozeUntil = null;
          if (_downloading) {
            _forceRestartRequested = true;
            unawaited(_safeAck(cfg, cmd.id, message: '正在下载更新，完成后将立即重启安装'));
            break;
          }
          final restartRes = await restartToApplyUpdateNow(
            onBeforeQuit: (ver) =>
                _safeAck(cfg, cmd.id, message: '已开始立即重启更新至 v$ver'),
          );
          if (!restartRes.ok) {
            unawaited(
              _safeAck(cfg, cmd.id, ok: false, message: restartRes.message),
            );
          }
          break;
        case 'unenroll':
          await _handleRemoteRevoked(
            (cmd.payload['reason'] ?? '管理员已解除该设备的集控绑定').toString(),
          );
          return;
        default:
          unawaited(_safeAck(cfg, cmd.id));
          break;
      }
    }

    if (popupsChanged && ref.mounted) {
      state = state.copyWith(pendingPopups: nextPopups);
    }
  }

  Future<void> _safeAck(
    CentralControlConfig cfg,
    String commandId, {
    bool ok = true,
    String message = '',
  }) async {
    try {
      await _repo.ackCommand(cfg, commandId, ok: ok, message: message);
    } catch (_) {}
  }

  Future<void> acknowledgePopup(String commandId) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    final remaining = state.pendingPopups
        .where((p) => p.id != commandId)
        .toList();
    state = state.copyWith(pendingPopups: remaining);
    if (cfg.isActive) {
      await _safeAck(cfg, commandId, message: '教室已确认阅读');
    }
  }

  void dismissAnnouncement(String id) {
    state = state.copyWith(
      dismissedAnnouncementIds: <String>{...state.dismissedAnnouncementIds, id},
    );
  }

  void clearRevokedNotice() {
    if (state.revokedNotice.isNotEmpty) {
      state = state.copyWith(revokedNotice: '');
    }
  }

  Future<void> _handleRemoteRevoked(String reason) async {
    _stopLoops();
    _activeSessionKey = '';
    // M15: Keep local homework intact while resetting sync baseline and marking
    // explicitlyUnenrolled so zero-touch doesn't re-enroll an intentionally unbound board!
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(
          const CentralControlConfig(explicitlyUnenrolled: true),
          resetSyncBaseline: true,
        );
    if (ref.mounted) {
      state = state.copyWith(
        sseConnected: false,
        syncingState: false,
        forcedUpdateRequired: false,
        clearForcedUpdateAsset: true,
        clearReadyUpdate: true,
        updateRestarting: false,
        updateStatus: '',
        updateProgress: null,
        pendingPopups: const <CentralCommand>[],
        revokedNotice: reason,
      );
    }
  }

  // --- Enrollment Actions called by UI ---

  Future<CentralBootstrapInfo> probeServer(String serverUrl) {
    return _repo.fetchBootstrap(serverUrl);
  }

  Future<CentralBootstrapInfo> discoverWithInvite({
    required String serverUrl,
    required String inviteCode,
  }) {
    return _repo.discoverWithInvite(
      serverUrl: serverUrl,
      inviteCode: inviteCode,
    );
  }

  Future<PairingSessionInfo> startPairing({
    required String serverUrl,
    String? deviceName,
    String? preferredClassId,
  }) async {
    await _ensureHardwareIdentity();
    return _repo.requestPairingCode(
      serverUrl: serverUrl,
      deviceName: (deviceName ?? '').trim().isNotEmpty
          ? deviceName!.trim()
          : defaultDeviceName(),
      platform: currentPlatform(),
      osVersion: currentOsVersion(),
      appVersion: AppConstants.appVersion,
      machineId: _machineId,
      macAddress: _macAddress,
      preferredClassId: preferredClassId,
    );
  }

  Future<EnrollmentResult> pollPairingStatus({
    required String serverUrl,
    required String pairingId,
    String pinnedSigningPublicKey = '',
    bool clearLocalHomeworkFirst = false,
    bool autoCommit = true,
  }) async {
    final res = await _repo.pollPairing(
      serverUrl: serverUrl,
      pairingId: pairingId,
      pinnedSigningPublicKey: pinnedSigningPublicKey,
    );
    if (autoCommit && res.status == 'approved' && res.config != null) {
      await _commitEnrollment(
        res.config!,
        res.pendingCommands,
        clearLocalHomeworkFirst: clearLocalHomeworkFirst,
      );
    }
    return res;
  }

  Future<EnrollmentResult> enrollWithInvite({
    required String serverUrl,
    required String inviteCode,
    String? classId,
    String? deviceName,
    String pinnedSigningPublicKey = '',
    bool clearLocalHomeworkFirst = false,
  }) async {
    await _ensureHardwareIdentity();
    final res = await _repo.enrollWithInvite(
      serverUrl: serverUrl,
      inviteCode: inviteCode,
      classId: classId,
      deviceName: (deviceName ?? '').trim().isNotEmpty
          ? deviceName!.trim()
          : defaultDeviceName(),
      platform: currentPlatform(),
      osVersion: currentOsVersion(),
      appVersion: AppConstants.appVersion,
      machineId: _machineId,
      macAddress: _macAddress,
      hostname: defaultDeviceName(),
      pinnedSigningPublicKey: pinnedSigningPublicKey,
    );
    if (res.status == 'approved' && res.config != null) {
      await _commitEnrollment(
        res.config!,
        res.pendingCommands,
        clearLocalHomeworkFirst: clearLocalHomeworkFirst,
      );
    }
    return res;
  }

  Future<EnrollmentResult> enrollWithClass({
    required String serverUrl,
    String classId = '',
    String enrollCode = '',
    String? deviceName,
    String pinnedSigningPublicKey = '',
    bool clearLocalHomeworkFirst = false,
  }) async {
    await _ensureHardwareIdentity();
    final res = await _repo.enrollWithClass(
      serverUrl: serverUrl,
      classId: classId,
      enrollCode: enrollCode,
      deviceName: (deviceName ?? '').trim().isNotEmpty
          ? deviceName!.trim()
          : defaultDeviceName(),
      platform: currentPlatform(),
      osVersion: currentOsVersion(),
      appVersion: AppConstants.appVersion,
      machineId: _machineId,
      macAddress: _macAddress,
      hostname: defaultDeviceName(),
      pinnedSigningPublicKey: pinnedSigningPublicKey,
    );
    if (res.status == 'approved' && res.config != null) {
      await _commitEnrollment(
        res.config!,
        res.pendingCommands,
        clearLocalHomeworkFirst: clearLocalHomeworkFirst,
      );
    }
    return res;
  }

  Future<void> commitApprovedEnrollment(
    EnrollmentResult res, {
    bool clearLocalHomeworkFirst = false,
  }) async {
    if (res.config == null) return;
    await _commitEnrollment(
      res.config!,
      res.pendingCommands,
      clearLocalHomeworkFirst: clearLocalHomeworkFirst,
    );
  }

  Future<void> _commitEnrollment(
    CentralControlConfig config,
    List<CentralCommand> pendingCommands, {
    bool clearLocalHomeworkFirst = false,
  }) async {
    _handledCommandIds.clear();
    _handledCommandOrder.clear();
    _forcedUpdateSnoozeUntil = null;
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(
          config.copyWith(explicitlyUnenrolled: false),
          resetSyncBaseline: true,
          clearLocalHomeworkFirst: clearLocalHomeworkFirst,
        );
    await _applyOsAutoStartPolicy(config);
    await _evaluateForcedUpdate(config, onlineReachable: true);
    await _syncManagedPlugins(config);
    await _processCommands(pendingCommands);
  }

  /// H24: Supports online unenroll AND offline emergency unenroll when the server
  /// is unreachable (verifying against cached `localExitPinHash` when locked).
  Future<void> unenroll({String unlockCode = ''}) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (cfg.isActive) {
      try {
        await _repo.unenroll(cfg, unlockCode: unlockCode);
      } on UnenrollDeniedException {
        rethrow;
      } catch (_) {
        // Server unreachable -> check local offline emergency exit rules (H24)
        if (cfg.effectivePolicy.lockUnenroll) {
          final pinHash = cfg.effectivePolicy.localExitPinHash;
          if (pinHash.isEmpty) {
            throw Exception('集控服务器当前无法连接，且本机未配置离线应急退出 PIN，请联系管理员恢复服务后再解绑');
          }
          final matched = await CentralControlRepository.verifyPbkdf2Pin(
            unlockCode,
            pinHash,
          );
          if (!matched) {
            throw Exception('服务器离线，输入的离线应急退出 PIN 不正确');
          }
        }
      }
    }
    _stopLoops();
    _activeSessionKey = '';
    // H2 + M15: Preserve all local homework, clear sync baseline, and set
    // explicitlyUnenrolled so zero-touch won't silently re-enroll on next reboot.
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(
          const CentralControlConfig(explicitlyUnenrolled: true),
          resetSyncBaseline: true,
        );
    state = state.copyWith(
      sseConnected: false,
      forcedUpdateRequired: false,
      clearForcedUpdateAsset: true,
      clearReadyUpdate: true,
      updateRestarting: false,
      updateStatus: '',
      updateProgress: null,
      pendingPopups: const <CentralCommand>[],
    );
  }
}
