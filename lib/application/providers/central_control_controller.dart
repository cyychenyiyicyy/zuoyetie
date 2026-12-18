import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/app_constants.dart';
import '../../data/repositories/central_control_repository.dart';
import '../../data/repositories/signed_update_repository.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/entities/update_manifest.dart';
import 'central_platform_native.dart'
    if (dart.library.js_interop) 'central_platform_web.dart' as platform_impl;
import 'homework_controller.dart';
import 'plugin_controller.dart';

class CentralControlRuntimeState {
  const CentralControlRuntimeState({
    this.sseConnected = false,
    this.syncingState = false,
    this.lastError = '',
    this.pendingPopups = const <CentralCommand>[],
    this.dismissedAnnouncementIds = const <String>{},
    this.forcedUpdateRequired = false,
    this.forcedUpdateAsset,
    this.forcedUpdateTargetVersion = '',
    this.forcedUpdateNotes = '',
    this.forcedUpdateMessage = '',
    this.forcedUpdateIsPinned = false,
    this.revokedNotice = '',
  });

  final bool sseConnected;
  final bool syncingState;
  final String lastError;
  final List<CentralCommand> pendingPopups;
  final Set<String> dismissedAnnouncementIds;
  final bool forcedUpdateRequired;
  final UpdateReleaseAsset? forcedUpdateAsset;
  final String forcedUpdateTargetVersion;
  final String forcedUpdateNotes;
  final String forcedUpdateMessage;
  final bool forcedUpdateIsPinned;
  final String revokedNotice;

  CentralCommand? get activePopup =>
      pendingPopups.isEmpty ? null : pendingPopups.first;

  CentralControlRuntimeState copyWith({
    bool? sseConnected,
    bool? syncingState,
    String? lastError,
    List<CentralCommand>? pendingPopups,
    Set<String>? dismissedAnnouncementIds,
    bool? forcedUpdateRequired,
    UpdateReleaseAsset? forcedUpdateAsset,
    bool clearForcedUpdateAsset = false,
    String? forcedUpdateTargetVersion,
    String? forcedUpdateNotes,
    String? forcedUpdateMessage,
    bool? forcedUpdateIsPinned,
    String? revokedNotice,
  }) {
    return CentralControlRuntimeState(
      sseConnected: sseConnected ?? this.sseConnected,
      syncingState: syncingState ?? this.syncingState,
      lastError: lastError ?? this.lastError,
      pendingPopups: pendingPopups ?? this.pendingPopups,
      dismissedAnnouncementIds:
          dismissedAnnouncementIds ?? this.dismissedAnnouncementIds,
      forcedUpdateRequired: forcedUpdateRequired ?? this.forcedUpdateRequired,
      forcedUpdateAsset: clearForcedUpdateAsset
          ? null
          : (forcedUpdateAsset ?? this.forcedUpdateAsset),
      forcedUpdateTargetVersion:
          forcedUpdateTargetVersion ?? this.forcedUpdateTargetVersion,
      forcedUpdateNotes: forcedUpdateNotes ?? this.forcedUpdateNotes,
      forcedUpdateMessage: forcedUpdateMessage ?? this.forcedUpdateMessage,
      forcedUpdateIsPinned: forcedUpdateIsPinned ?? this.forcedUpdateIsPinned,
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
  Timer? _heartbeatTimer;
  http.Client? _sseClient;
  String _activeSessionKey = '';
  bool _provisioningChecked = false;
  final Set<String> _handledCommandIds = <String>{};
  final Map<String, String> _installedPluginShas = <String, String>{};

  CentralControlRepository get _repo =>
      ref.read(centralControlRepositoryProvider);

  @override
  CentralControlRuntimeState build() {
    ref.onDispose(() {
      _stopLoops();
    });

    ref.listen<bool>(
      homeworkControllerProvider.select((s) => s.loaded),
      (prev, loaded) {
        if (loaded) {
          unawaited(_onLoadedOrConfigChanged());
        }
      },
    );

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

  Future<void> _onLoadedOrConfigChanged() async {
    if (kIsWeb) return;
    final hwState = ref.read(homeworkControllerProvider);
    final cfg = hwState.db.control;
    if (!cfg.isActive) {
      _stopLoops();
      _activeSessionKey = '';
      if (!_provisioningChecked) {
        _provisioningChecked = true;
        unawaited(_tryZeroTouchProvisioning());
      }
      state = state.copyWith(
        sseConnected: false,
        forcedUpdateRequired: false,
        clearForcedUpdateAsset: true,
        pendingPopups: const <CentralCommand>[],
      );
      return;
    }

    final key = '${cfg.normalizedServerUrl}|${cfg.deviceToken}';
    if (_activeSessionKey == key) return;
    _activeSessionKey = key;
    _evaluateForcedUpdate(cfg);
    await refreshState();
    _startLoops(cfg, key);
  }

  Future<void> _tryZeroTouchProvisioning() async {
    try {
      final dataDir = await ref
          .read(homeworkRepositoryProvider)
          .getDataDirectoryPath();
      final raw = await platform_impl.readEnrollmentProvisioningFile(dataDir);
      if (raw == null || raw.trim().isEmpty) return;
      final bundle = ParsedJoinBundle.tryParse(raw);
      if (bundle == null) return;
      await enrollWithInvite(
        serverUrl: bundle.serverUrl,
        inviteCode: bundle.inviteCode,
        classId: bundle.classId.isEmpty ? null : bundle.classId,
      );
      await platform_impl.deleteEnrollmentProvisioningFile(dataDir);
    } catch (_) {
      // Zero-touch file is optional; never block startup
    }
  }

  void _stopLoops() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _sseClient?.close();
    _sseClient = null;
  }

  void _startLoops(CentralControlConfig cfg, String sessionKey) {
    _stopLoops();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) => unawaited(_sendHeartbeat()),
    );
    unawaited(_sendHeartbeat());
    unawaited(_runSseLoop(sessionKey));
  }

  Future<void> _runSseLoop(String sessionKey) async {
    var backoffSec = 2;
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
          }
          await _handleSseEvent(ev);
        }
      } on DeviceRevokedException {
        if (!ref.mounted || _activeSessionKey != sessionKey) return;
        await _handleRemoteRevoked('该设备已被管理员从集控中心解绑');
        return;
      } catch (_) {
        // Reconnect with bounded backoff
      } finally {
        client.close();
        if (identical(_sseClient, client)) _sseClient = null;
      }
      if (!ref.mounted || _activeSessionKey != sessionKey) return;
      if (state.sseConnected) {
        state = state.copyWith(sseConnected: false);
      }
      await Future<void>.delayed(Duration(seconds: backoffSec));
      backoffSec = (backoffSec * 2).clamp(2, 30);
    }
  }

  Future<void> _handleSseEvent(CentralSseEvent ev) async {
    switch (ev.event) {
      case 'command':
        final cmd = CentralCommand.fromJson(ev.data);
        if (cmd.id.isNotEmpty) {
          await _processCommands(<CentralCommand>[cmd]);
        }
        break;
      case 'policy':
      case 'announcements':
      case 'plugins':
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

  Future<void> _sendHeartbeat() async {
    final hwState = ref.read(homeworkControllerProvider);
    final cfg = hwState.db.control;
    if (!cfg.isActive) return;
    final pluginState = ref.read(pluginControllerProvider);
    try {
      final res = await _repo.sendHeartbeat(cfg, <String, dynamic>{
        'appVersion': AppConstants.appVersion,
        'platform': currentPlatform(),
        'osVersion': currentOsVersion(),
        'hostname': defaultDeviceName(),
        'activeDate': hwState.activeDate,
        'theme': hwState.db.prefs.theme,
        'scale': hwState.db.prefs.scale,
        'homeworkCount': hwState.activeTotalCount,
        'installedPlugins': <Map<String, dynamic>>[
          for (final p in pluginState.plugins)
            <String, dynamic>{
              'id': p.id,
              'version': p.version,
              'enabled': pluginState.isEnabled(p),
            },
        ],
      });
      if (!ref.mounted) return;
      final serverPolVer =
          res['policyVersion'] is num ? (res['policyVersion'] as num).toInt() : 0;
      final pendingIds = res['pendingCommandIds'] is List<dynamic>
          ? (res['pendingCommandIds'] as List<dynamic>)
                .map((e) => e.toString())
                .toList()
          : const <String>[];
      final hasUnhandledCmd =
          pendingIds.any((id) => !_handledCommandIds.contains(id));
      if (serverPolVer > cfg.policyVersion || hasUnhandledCmd) {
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
    if (!cfg.isActive || state.syncingState) return;
    state = state.copyWith(syncingState: true, lastError: '');
    try {
      final snap = await _repo.fetchDeviceState(cfg);
      if (!ref.mounted) return;
      await hwCtrl.updateCentralControlConfig(snap.config);
      _evaluateForcedUpdate(snap.config);
      await _syncManagedPlugins(snap.config);
      await _processCommands(snap.pendingCommands);
      if (ref.mounted) {
        state = state.copyWith(syncingState: false, lastError: '');
      }
    } on DeviceRevokedException {
      await _handleRemoteRevoked('该设备的集控凭证已失效或被管理员吊销');
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          syncingState: false,
          lastError: e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  void _evaluateForcedUpdate(CentralControlConfig cfg) {
    final dir = cfg.updateDirective;
    final rel = dir.release;
    if (!cfg.isActive || !dir.isForced || rel == null) {
      if (state.forcedUpdateRequired) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
        );
      }
      return;
    }

    final targetVer =
        dir.targetVersion.isNotEmpty ? dir.targetVersion : rel.version;
    if (targetVer.isEmpty) return;

    final cmp = SignedUpdateRepository.compareVersions(
      targetVer,
      AppConstants.appVersion,
    );
    final needsUpdate =
        dir.mode == 'pinned' ? cmp != 0 : (dir.mode == 'latest' && cmp > 0);
    if (!needsUpdate) {
      if (state.forcedUpdateRequired) {
        state = state.copyWith(
          forcedUpdateRequired: false,
          clearForcedUpdateAsset: true,
        );
      }
      return;
    }

    final plat = currentPlatform();
    CentralReleaseAsset? picked;
    for (final a in rel.assets) {
      if (a.platform.isEmpty || a.platform == plat) {
        picked = a;
        break;
      }
    }
    picked ??= rel.assets.isNotEmpty ? rel.assets.first : null;

    UpdateReleaseAsset? resolvedAsset;
    if (picked != null) {
      final serverUrl = picked.cached && picked.serverDownloadUrl.isNotEmpty
          ? '${cfg.normalizedServerUrl}${picked.serverDownloadUrl}'
          : '';
      resolvedAsset = UpdateReleaseAsset(
        name: picked.name,
        downloadUrl: picked.upstreamUrl,
        size: picked.size,
        sha256Url: picked.sha256Url,
        expectedSha256: picked.sha256,
        serverDownloadUrl: serverUrl,
      );
    }

    state = state.copyWith(
      forcedUpdateRequired: true,
      forcedUpdateAsset: resolvedAsset,
      forcedUpdateTargetVersion: targetVer,
      forcedUpdateNotes: rel.notes,
      forcedUpdateMessage: dir.message.isNotEmpty
          ? dir.message
          : '${cfg.orgName} 已开启强制更新，请升级至 v$targetVer 后继续使用。',
      forcedUpdateIsPinned: dir.mode == 'pinned',
    );
  }

  /// Resolves the best update asset for manual checks in About -> AppUpdateCard,
  /// defaulting to the Central Control server's cached installer when connected.
  UpdateCheckResult? buildManagedUpdateCheckResult() {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive) return null;
    final dir = cfg.updateDirective;
    final rel = dir.release;
    if (rel == null) return null;

    final plat = currentPlatform();
    final assets = <UpdateReleaseAsset>[
      for (final a in rel.assets)
        if (a.platform.isEmpty || a.platform == plat)
          UpdateReleaseAsset(
            name: a.name,
            downloadUrl: a.upstreamUrl,
            size: a.size,
            sha256Url: a.sha256Url,
            expectedSha256: a.sha256,
            serverDownloadUrl: a.cached && a.serverDownloadUrl.isNotEmpty
                ? '${cfg.normalizedServerUrl}${a.serverDownloadUrl}'
                : '',
          ),
    ];

    final targetVer =
        dir.targetVersion.isNotEmpty ? dir.targetVersion : rel.version;
    final cmp = SignedUpdateRepository.compareVersions(
      targetVer,
      AppConstants.appVersion,
    );
    final hasUpdate = dir.mode == 'pinned' ? cmp != 0 : cmp > 0;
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

  Future<void> _syncManagedPlugins(CentralControlConfig cfg) async {
    if (kIsWeb || cfg.managedPlugins.isEmpty) return;
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    final pluginRepo = ref.read(pluginRepositoryProvider);
    var changed = false;

    for (final directive in cfg.managedPlugins) {
      if (directive.mode == 'blocked') {
        await pluginCtrl.setPluginEnabled(directive.id, false);
        await pluginCtrl.removePlugin(directive.id);
        _installedPluginShas.remove(directive.id);
        continue;
      }

      final currentPlugins = ref.read(pluginControllerProvider).plugins;
      final alreadyInstalled = currentPlugins.any(
        (p) => p.id == directive.id && p.version == directive.version,
      );
      final shaMatched = _installedPluginShas[directive.id] == directive.sha256;

      if (!alreadyInstalled || !shaMatched) {
        try {
          final bundle = await _repo.downloadPluginBundle(
            cfg,
            directive.downloadUrl,
          );
          final installed = await pluginRepo.installFromBundle(bundle);
          if (installed != null) {
            _installedPluginShas[directive.id] = directive.sha256;
            changed = true;
          }
        } catch (_) {
          // Best-effort remote install; retry on next refresh
        }
      }
    }

    if (changed) {
      await pluginCtrl.reload();
    }

    // Apply required/optional enablement & managed setting presets
    for (final directive in cfg.managedPlugins) {
      if (directive.mode == 'required') {
        await pluginCtrl.setPluginEnabled(directive.id, true);
      }
      if (directive.presetSettings.isNotEmpty) {
        for (final e in directive.presetSettings.entries) {
          await pluginCtrl.updatePluginSetting(directive.id, e.key, e.value);
        }
      }
    }
  }

  Future<void> _processCommands(List<CentralCommand> commands) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive) return;

    final nextPopups = List<CentralCommand>.from(state.pendingPopups);
    var popupsChanged = false;

    for (final cmd in commands) {
      if (cmd.id.isEmpty || _handledCommandIds.contains(cmd.id)) continue;
      _handledCommandIds.add(cmd.id);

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
          await ref.read(homeworkControllerProvider.notifier).clearCurrentDay();
          unawaited(_safeAck(cfg, cmd.id, message: '已清空当日看板'));
          break;
        case 'reload_plugins':
          await _syncManagedPlugins(cfg);
          await ref.read(pluginControllerProvider.notifier).reload();
          unawaited(_safeAck(cfg, cmd.id, message: '已重载插件'));
          break;
        case 'check_update':
          await refreshState();
          unawaited(_safeAck(cfg, cmd.id, message: '已检查更新'));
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
    final remaining =
        state.pendingPopups.where((p) => p.id != commandId).toList();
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
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(const CentralControlConfig());
    if (ref.mounted) {
      state = state.copyWith(
        sseConnected: false,
        syncingState: false,
        forcedUpdateRequired: false,
        clearForcedUpdateAsset: true,
        pendingPopups: const <CentralCommand>[],
        revokedNotice: reason,
      );
    }
  }

  // --- Enrollment Actions called by UI ---

  Future<CentralBootstrapInfo> probeServer(String serverUrl) {
    return _repo.fetchBootstrap(serverUrl);
  }

  Future<PairingSessionInfo> startPairing({
    required String serverUrl,
    String? deviceName,
    String? preferredClassId,
  }) {
    return _repo.requestPairingCode(
      serverUrl: serverUrl,
      deviceName: (deviceName ?? '').trim().isNotEmpty
          ? deviceName!.trim()
          : defaultDeviceName(),
      platform: currentPlatform(),
      osVersion: currentOsVersion(),
      appVersion: AppConstants.appVersion,
      preferredClassId: preferredClassId,
    );
  }

  Future<EnrollmentResult> pollPairingStatus({
    required String serverUrl,
    required String pairingId,
  }) async {
    final res = await _repo.pollPairing(
      serverUrl: serverUrl,
      pairingId: pairingId,
    );
    if (res.status == 'approved' && res.config != null) {
      await _commitEnrollment(res.config!, res.pendingCommands);
    }
    return res;
  }

  Future<EnrollmentResult> enrollWithInvite({
    required String serverUrl,
    required String inviteCode,
    String? classId,
    String? deviceName,
  }) async {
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
    );
    if (res.status == 'approved' && res.config != null) {
      await _commitEnrollment(res.config!, res.pendingCommands);
    }
    return res;
  }

  Future<EnrollmentResult> enrollWithClass({
    required String serverUrl,
    required String classId,
    String joinCode = '',
    String? deviceName,
  }) async {
    final res = await _repo.enrollWithClass(
      serverUrl: serverUrl,
      classId: classId,
      joinCode: joinCode,
      deviceName: (deviceName ?? '').trim().isNotEmpty
          ? deviceName!.trim()
          : defaultDeviceName(),
      platform: currentPlatform(),
      osVersion: currentOsVersion(),
      appVersion: AppConstants.appVersion,
    );
    if (res.status == 'approved' && res.config != null) {
      await _commitEnrollment(res.config!, res.pendingCommands);
    }
    return res;
  }

  Future<void> _commitEnrollment(
    CentralControlConfig config,
    List<CentralCommand> pendingCommands,
  ) async {
    _handledCommandIds.clear();
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(config, resetSyncBaseline: true);
    _evaluateForcedUpdate(config);
    await _syncManagedPlugins(config);
    await _processCommands(pendingCommands);
  }

  Future<void> unenroll({String unlockCode = ''}) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (cfg.isActive) {
      await _repo.unenroll(cfg, unlockCode: unlockCode);
    }
    _stopLoops();
    _activeSessionKey = '';
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateCentralControlConfig(const CentralControlConfig());
    state = state.copyWith(
      sseConnected: false,
      forcedUpdateRequired: false,
      clearForcedUpdateAsset: true,
      pendingPopups: const <CentralCommand>[],
    );
  }
}
