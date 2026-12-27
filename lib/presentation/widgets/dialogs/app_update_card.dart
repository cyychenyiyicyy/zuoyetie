import 'dart:io';

import '../../../data/update_handoff.dart';
import '../../../application/providers/desktop_shell_controller.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../application/providers/central_control_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../data/repositories/signed_update_repository.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/update_manifest.dart';
import '../../common/zuoyetie_snackbar.dart';

/// Built-in GitHub Releases updater panel supporting:
/// - Preview (Pre-release) opt-in toggle
/// - Domestic acceleration mirror toggle + custom mirror prefix with auto fallback
/// - In-app streaming download with live progress, speed, cancel, SHA-256 check,
///   and one-click installer launch / reveal in file manager.
class AppUpdateCard extends ConsumerStatefulWidget {
  const AppUpdateCard({super.key});

  @override
  ConsumerState<AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends ConsumerState<AppUpdateCard> {
  final TextEditingController _mirrorCtrl = TextEditingController();
  bool _checking = false;
  bool _downloading = false;
  bool _cancelRequested = false;
  UpdateCheckResult? _result;
  UpdateReleaseAsset? _selectedAsset;
  UpdateDownloadProgress? _progress;
  UpdateDownloadResult? _downloaded;
  String _downloadError = '';

  @override
  void initState() {
    super.initState();
    _mirrorCtrl.text = ref
        .read(homeworkControllerProvider)
        .db
        .update
        .customMirror;
  }

  @override
  void dispose() {
    _mirrorCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveMirror(UpdatePrefs current) async {
    final val = _mirrorCtrl.text.trim();
    if (val.isNotEmpty &&
        !(val.startsWith('http://') || val.startsWith('https://'))) {
      showZuoyetieSnackBar(
        context,
        '自定义加速前缀请以 http:// 或 https:// 开头',
        isError: true,
      );
      return;
    }
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateUpdatePrefs(current.copyWith(customMirror: val));
    if (mounted) {
      showZuoyetieSnackBar(
        context,
        val.isEmpty ? '已恢复使用内置加速节点' : '已保存自定义加速节点',
        icon: Icons.check_circle_outline_rounded,
      );
    }
  }

  Future<void> _checkUpdates(UpdatePrefs prefs) async {
    if (_checking || _downloading || _installing) return;
    setState(() {
      _checking = true;
      _downloadError = '';
      _downloaded = null;
      _progress = null;
    });
    final control = ref.read(homeworkControllerProvider).db.control;
    UpdateCheckResult? managedRes;
    if (control.isActive) {
      await ref.read(centralControlControllerProvider.notifier).refreshState();
      if (!mounted) return;
      managedRes = await ref
          .read(centralControlControllerProvider.notifier)
          .buildManagedUpdateCheckResult();
    }
    if (!mounted) return;
    if (control.isActive && managedRes == null) {
      final latestControl = ref.read(homeworkControllerProvider).db.control;
      final reason = latestControl.effectivePolicy.lockSettings
          ? '管理员已锁定设置，无法在关于页手动更新。'
          : latestControl.updateDirective.mode == 'off'
          ? '集控管理员已关闭版本更新。'
          : '集控暂未提供通过签名验证的用户版更新，请检查网络或联系管理员。';
      setState(() {
        _checking = false;
        _result = null;
        _selectedAsset = null;
        _downloadError = reason;
      });
      showZuoyetieSnackBar(context, _downloadError, isError: true);
      return;
    }
    final res =
        managedRes ??
        await ref
            .read(updateRepositoryProvider)
            .checkForUpdates(
              includePreRelease: false,
              useMirror: prefs.useMirror,
              customMirror: prefs.customMirror,
              source: prefs.source,
            );
    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = res;
      _selectedAsset = res.recommendedAsset;
    });
  }

  Future<String> _resolveDownloadDir() async {
    try {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) {
        return p.join(downloads.path, 'Zuoyetie-Updates');
      }
    } catch (_) {
      // Fallback to data directory
    }
    final dataDir = await ref
        .read(homeworkRepositoryProvider)
        .getDataDirectoryPath();
    return p.join(dataDir, 'updates', 'manual');
  }

  Future<void> _startDownload(UpdatePrefs prefs) async {
    final asset = _selectedAsset ?? _result?.recommendedAsset;
    if (asset == null || _downloading || _installing) return;

    final control = ref.read(homeworkControllerProvider).db.control;
    setState(() {
      _downloading = true;
      _cancelRequested = false;
      _downloadError = '';
      _downloaded = null;
      _progress = UpdateDownloadProgress(
        receivedBytes: 0,
        totalBytes: asset.size,
        bytesPerSecond: 0,
        sourceLabel: control.isActive && asset.serverDownloadUrl.isNotEmpty
            ? '正在连接集控服务器高速通道...'
            : (asset.sourceLabel == 'Gitee'
                ? '正在连接 Gitee 国内源...'
                : (prefs.useMirror ? '正在连接加速节点...' : '正在连接 GitHub...')),
      );
    });

    try {
      final destDir = await _resolveDownloadDir();
      final result = await ref
          .read(updateRepositoryProvider)
          .downloadReleaseAsset(
            asset: asset,
            destinationDir: destDir,
            useMirror: prefs.useMirror,
            customMirror: prefs.customMirror,
            assetId:
                control.updateDirective.release?.assets
                    .where(
                      (a) =>
                          a.name == asset.name &&
                          a.sha256.toLowerCase() ==
                              asset.expectedSha256.toLowerCase(),
                    )
                    .firstOrNull
                    ?.id ??
                '',
            authBearerToken: control.isActive ? control.deviceToken : '',
            preferServerDownload: control.isActive
                ? control.updateDirective.preferServerDownload
                : false,
            serverSigningPublicKey: control.isActive
                ? control.serverSigningPublicKey
                : '',
            isCancelled: () => _cancelRequested,
            onProgress: (p) {
              if (mounted) {
                setState(() => _progress = p);
              }
            },
          );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloaded = result;
      });
      if (_result?.hasUpdate == true && !_cancelRequested) {
        await _launchInstaller(result.filePath);
        return;
      }
      showZuoyetieSnackBar(
        context,
        result.sha256Verified
            ? '安装包下载完成并通过 SHA-256 校验'
            : '安装包已下载：${p.basename(result.filePath)}',
        icon: Icons.download_done_rounded,
      );
    } on UpdateCancelledException {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _downloadError = '已取消下载';
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      ref
          .read(centralControlControllerProvider.notifier)
          .reportUpdate('手动下载失败 · $msg');
      setState(() {
        _downloading = false;
        _downloadError = msg;
      });
      showZuoyetieSnackBar(context, '下载失败：$msg', isError: true);
    }
  }

  bool _installing = false;
  Future<void> _launchInstaller(String filePath) async {
    if (_installing) return;
    final shell = ref.read(desktopShellControllerProvider.notifier);
    setState(() => _installing = true);
    try {
      final cfg = ref.read(homeworkControllerProvider).db.control;
      if (cfg.isActive) {
        final manager = ref.read(centralControlControllerProvider.notifier);
        await manager.refreshState();
        final fresh = await manager.buildManagedUpdateCheckResult();
        if (fresh == null ||
            fresh.latestVersion != _result!.latestVersion ||
            !fresh.platformAssets.any(
              (a) =>
                  a.expectedSha256.toLowerCase() ==
                  _downloaded!.sha256Hex.toLowerCase(),
            )) {
          throw Exception('集控更新已撤回或变更');
        }
      }
      await ref.read(homeworkControllerProvider.notifier).flushPendingWrites();
      await prepareInstaller(
        filePath,
        sha256: _downloaded!.sha256Hex,
        version: _result!.latestVersion,
      );
      await shell.quitForInstall();
    } catch (e) {
      if (mounted) {
        ref
            .read(centralControlControllerProvider.notifier)
            .reportUpdate('手动安装失败 · $e');
        setState(() => _installing = false);
        showZuoyetieSnackBar(context, '更新失败，已保留当前版本。$e', isError: true);
      }
    }
  }

  Future<void> _openContainingFolder(String filePath) async {
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', <String>[
          '/select,',
          filePath,
        ], mode: ProcessStartMode.detached);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[
          p.dirname(filePath),
        ], mode: ProcessStartMode.detached);
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(context, '无法打开目录：$e', isError: true);
      }
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _formatSpeed(double bps) {
    if (bps <= 0) return '';
    if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(0)} KB/s';
    return '${(bps / (1024 * 1024)).toStringAsFixed(2)} MB/s';
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final prefs = hwState.db.update;
    final updateState = ref.watch(centralControlControllerProvider);
    final control = hwState.db.control;
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);
    final res = _result;
    final activeAsset = _selectedAsset ?? res?.recommendedAsset;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (control.isActive &&
              (updateState.updateStatus.isNotEmpty ||
                  updateState.updateReadyToInstall))
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: updateState.updateReadyToInstall
                    ? t.primaryContainer.withValues(alpha: 0.45)
                    : t.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: updateState.updateReadyToInstall
                      ? t.primary.withValues(alpha: 0.35)
                      : t.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      updateState.updateStatus.isNotEmpty
                          ? updateState.updateStatus
                          : 'v${updateState.readyUpdateVersion} 已下载就绪，可立即重启更新',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: t.onSurface,
                        fontWeight: updateState.updateReadyToInstall
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (updateState.updateReadyToInstall) ...<Widget>[
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      key: const ValueKey('about-restart-update-btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: updateState.updateRestarting
                          ? null
                          : () async {
                              final res = await ref
                                  .read(
                                    centralControlControllerProvider.notifier,
                                  )
                                  .restartToApplyUpdateNow();
                              if (!res.ok && context.mounted) {
                                showZuoyetieSnackBar(
                                  context,
                                  res.message,
                                  isError: true,
                                );
                              }
                            },
                      icon: updateState.updateRestarting
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.restart_alt_rounded, size: 16),
                      label: Text(
                        updateState.updateRestarting ? '正在重启...' : '立即重启更新',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (res == null && _downloadError.isNotEmpty)
            Text(_downloadError, style: TextStyle(color: t.error)),
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  '应用更新（应用内下载与加速）',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: t.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'v${AppConstants.appVersion}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: t.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const ValueKey('check-update-btn'),
                onPressed:
                    _checking ||
                        _downloading ||
                        _installing ||
                        (control.isActive &&
                            control.effectivePolicy.lockSettings)
                    ? null
                    : () => _checkUpdates(prefs),
                icon: _checking
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.system_update_alt_rounded, size: 17),
                label: Text(_checking ? '检查中...' : '检查更新'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (control.isActive)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: t.primaryContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.bolt_rounded,
                    size: 17,
                    color: t.onPrimaryContainer,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '集控更新通道（${control.orgName}）· 默认优先从集控服务器高速下载安装包',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: t.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (!control.isActive) ...<Widget>[
                  Text(
                    '更新源渠道',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: t.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final opt in const <(String, String)>[
                        ('auto', '自动（Gitee 优先）'),
                        ('gitee', 'Gitee 国内源'),
                        ('github', 'GitHub 官方源'),
                      ])
                        ChoiceChip(
                          key: ValueKey<String>('update-source-${opt.$1}'),
                          label: Text(
                            opt.$2,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          selected: prefs.source == opt.$1,
                          onSelected: _downloading || _checking
                              ? null
                              : (selected) {
                                  if (selected && prefs.source != opt.$1) {
                                    ctrl.updateUpdatePrefs(
                                      prefs.copyWith(source: opt.$1),
                                    );
                                  }
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                SwitchListTile(
                  key: const ValueKey('update-mirror-switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('开启 GitHub 加速下载'),
                  subtitle: const Text(
                    '使用或回退到 GitHub 下载时优先走内置加速节点，所有渠道均强制校验 SHA-256 与 Ed25519 签名',
                  ),
                  value: prefs.useMirror,
                  onChanged: _downloading
                      ? null
                      : (v) => ctrl.updateUpdatePrefs(
                          prefs.copyWith(useMirror: v),
                        ),
                ),
                if (prefs.useMirror) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          key: const ValueKey('update-custom-mirror'),
                          controller: _mirrorCtrl,
                          enabled: !_downloading,
                          decoration: const InputDecoration(
                            labelText: '自定义加速节点前缀（可选，留空自动轮询内置节点）',
                            hintText: '例如：https://gh-proxy.com/',
                            isDense: true,
                          ),
                          onSubmitted: (_) => _saveMirror(prefs),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _downloading
                            ? null
                            : () => _saveMirror(prefs),
                        child: const Text('保存节点'),
                      ),
                    ],
                  ),
                ],
                if (res != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: t.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: res.hasUpdate
                            ? t.primary.withValues(alpha: 0.45)
                            : t.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              res.hasUpdate
                                  ? Icons.new_releases_rounded
                                  : Icons.verified_rounded,
                              size: 19,
                              color: res.hasUpdate
                                  ? t.primary
                                  : const Color(0xFF2E9E5B),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                res.message,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            if (res.sourceLabel.isNotEmpty) ...<Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: t.secondaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  res.sourceLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: t.onSecondaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (res.tagName.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: res.isPreRelease
                                      ? t.tertiaryContainer
                                      : t.primaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  res.isPreRelease ? '预览版' : '正式版',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: res.isPreRelease
                                        ? t.onTertiaryContainer
                                        : t.onPrimaryContainer,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (res.releaseNotes.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 110),
                            child: SingleChildScrollView(
                              child: Text(
                                res.releaseNotes,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: t.onSurfaceVariant,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (res.platformAssets.length > 1) ...<Widget>[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: <Widget>[
                              for (final asset in res.platformAssets)
                                ChoiceChip(
                                  label: Text(
                                    asset.size > 0
                                        ? '${asset.name} (${_formatBytes(asset.size)})'
                                        : asset.name,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  selected: activeAsset?.name == asset.name,
                                  onSelected: _downloading
                                      ? null
                                      : (_) => setState(
                                          () => _selectedAsset = asset,
                                        ),
                                ),
                            ],
                          ),
                        ],
                        if (_installing) ...[
                          const SizedBox(height: 12),
                          const LinearProgressIndicator(),
                          const SizedBox(height: 8),
                          const Text('正在校验并解压新版，完成后将自动返回看板。启动失败将恢复旧版。'),
                        ],
                        if (_downloading && _progress != null) ...<Widget>[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: _progress!.fraction,
                              minHeight: 7,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '${_formatBytes(_progress!.receivedBytes)}'
                                  '${_progress!.totalBytes > 0 ? ' / ${_formatBytes(_progress!.totalBytes)}' : ''}'
                                  '${_progress!.bytesPerSecond > 0 ? '  ·  ${_formatSpeed(_progress!.bytesPerSecond)}' : ''}'
                                  '  ·  ${_progress!.fraction == 1 ? "正在校验 SHA-256" : _progress!.sourceLabel}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    setState(() => _cancelRequested = true),
                                child: const Text('取消下载'),
                              ),
                            ],
                          ),
                        ],
                        if (_downloadError.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 8),
                          Text(
                            _downloadError,
                            style: TextStyle(fontSize: 12, color: t.error),
                          ),
                        ],
                        if (_downloaded != null) ...<Widget>[
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Icon(
                                _downloaded!.sha256Verified
                                    ? Icons.verified_user_rounded
                                    : Icons.download_done_rounded,
                                size: 17,
                                color: const Color(0xFF2E9E5B),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${_downloaded!.sha256Verified ? 'SHA-256 校验通过' : '下载完成'}（${_downloaded!.sourceLabel}）：${p.basename(_downloaded!.filePath)}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF2E9E5B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              FilledButton.icon(
                                onPressed: () =>
                                    _launchInstaller(_downloaded!.filePath),
                                icon: const Icon(
                                  Icons.install_desktop_rounded,
                                  size: 17,
                                ),
                                label: Text(_installing ? '正在检查运行库…' : '退出并安装'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _openContainingFolder(
                                  _downloaded!.filePath,
                                ),
                                icon: const Icon(
                                  Icons.folder_open_rounded,
                                  size: 17,
                                ),
                                label: const Text('打开所在目录'),
                              ),
                            ],
                          ),
                        ] else if (!_downloading &&
                            activeAsset != null) ...<Widget>[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              if (res.hasUpdate)
                                FilledButton.icon(
                                  key: const ValueKey('download-update-btn'),
                                  onPressed: () => _startDownload(prefs),
                                  icon: const Icon(
                                    Icons.download_rounded,
                                    size: 17,
                                  ),
                                  label: Text(
                                    activeAsset.size > 0
                                        ? '立即更新并自动重启 (${_formatBytes(activeAsset.size)})'
                                        : '立即更新并自动重启',
                                  ),
                                )
                              else
                                OutlinedButton.icon(
                                  key: const ValueKey('download-update-btn'),
                                  onPressed: () => _startDownload(prefs),
                                  icon: const Icon(
                                    Icons.download_rounded,
                                    size: 17,
                                  ),
                                  label: Text(
                                    activeAsset.size > 0
                                        ? '重新下载安装包 (${_formatBytes(activeAsset.size)})'
                                        : '重新下载安装包',
                                  ),
                                ),
                              if (res.releaseUrl.isNotEmpty)
                                TextButton.icon(
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: res.releaseUrl),
                                    );
                                    if (context.mounted) {
                                      showZuoyetieSnackBar(
                                        context,
                                        '已复制发布页链接',
                                        icon: Icons.link_rounded,
                                      );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.link_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('复制发布页链接'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
