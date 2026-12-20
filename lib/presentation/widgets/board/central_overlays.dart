import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../application/providers/central_control_controller.dart';
import '../../../application/providers/desktop_shell_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../data/update_handoff.dart';
import '../../../domain/entities/central_control_models.dart';
import '../../../domain/entities/update_manifest.dart';
import '../../common/modal_dialog_helper.dart';

/// Standard MD3 Top Announcement Marquee Bar displayed right under the window
/// title bar whenever Central Control pushes active announcements.
class CentralAnnouncementMarqueeBar extends StatefulWidget {
  const CentralAnnouncementMarqueeBar({
    super.key,
    required this.announcements,
    required this.orgName,
    this.onDismiss,
  });

  final List<CentralAnnouncement> announcements;
  final String orgName;
  final ValueChanged<String>? onDismiss;

  @override
  State<CentralAnnouncementMarqueeBar> createState() =>
      _CentralAnnouncementMarqueeBarState();
}

class _CentralAnnouncementMarqueeBarState
    extends State<CentralAnnouncementMarqueeBar>
    with WidgetsBindingObserver {
  final ScrollController _scrollCtrl = ScrollController();
  Timer? _tickTimer;
  bool _paused = false;
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startMarquee();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // L4: Pause the 24ms marquee timer whenever window is hidden/minimized/backgrounded!
    _appVisible = state == AppLifecycleState.resumed;
  }

  @override
  void didUpdateWidget(covariant CentralAnnouncementMarqueeBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.announcements.length != widget.announcements.length ||
        (widget.announcements.isNotEmpty &&
            oldWidget.announcements.isNotEmpty &&
            widget.announcements.first.speed !=
                oldWidget.announcements.first.speed)) {
      _startMarquee();
    }
  }

  void _startMarquee() {
    _tickTimer?.cancel();
    final speed = widget.announcements.isNotEmpty
        ? widget.announcements.first.speed
        : 'normal';
    final stepPx = switch (speed) {
      'fast' => 2.2,
      'slow' => 0.75,
      _ => 1.3,
    };
    _tickTimer = Timer.periodic(const Duration(milliseconds: 24), (_) {
      if (!mounted || !_appVisible || _paused || !_scrollCtrl.hasClients) {
        return;
      }
      if (!TickerMode.valuesOf(context).enabled) return;
      final pos = _scrollCtrl.position;
      if (pos.maxScrollExtent <= 0) return;
      final next = pos.pixels + stepPx;
      if (next >= pos.maxScrollExtent) {
        _scrollCtrl.jumpTo(0);
      } else {
        _scrollCtrl.jumpTo(next);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickTimer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _showDetails(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    unawaited(
      showZuoyetieDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: <Widget>[
              Icon(Icons.campaign_rounded, color: t.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.orgName.isNotEmpty ? widget.orgName : '集控中心'} · 公告通知',
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final a in widget.announcements)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: t.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            a.text,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: t.onSurface,
                            ),
                          ),
                          if (a.detail.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            Text(
                              a.detail,
                              style: TextStyle(
                                fontSize: 13,
                                color: t.onSurfaceVariant,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.announcements.isEmpty) return const SizedBox.shrink();
    final t = ZuoyetieTokens.of(context);
    final lead = widget.announcements.first;

    final (Color bg, Color fg, IconData icon) = switch (lead.tone) {
      'urgent' => (
        t.errorContainer,
        t.onErrorContainer,
        Icons.priority_high_rounded,
      ),
      'warning' => (
        t.isDark ? const Color(0xFF5C3200) : const Color(0xFFFFE2BD),
        t.isDark ? const Color(0xFFFFE2BD) : const Color(0xFF381E00),
        Icons.warning_amber_rounded,
      ),
      'success' => (
        t.secondaryContainer,
        t.onSecondaryContainer,
        Icons.celebration_rounded,
      ),
      _ => (t.primaryContainer, t.onPrimaryContainer, Icons.campaign_rounded),
    };

    final joinedText = widget.announcements
        .map((a) => a.text)
        .join('     ·     ');

    return Padding(
      key: const ValueKey('central-announcement-marquee'),
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
      child: MouseRegion(
        onEnter: (_) => _paused = true,
        onExit: (_) => _paused = false,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: () => _showDetails(context),
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 36,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: <Widget>[
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: fg.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '集控公告',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _scrollCtrl,
                        scrollDirection: Axis.horizontal,
                        physics: const NeverScrollableScrollPhysics(),
                        child: Row(
                          children: <Widget>[
                            const SizedBox(width: 48),
                            Text(
                              joinedText,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                            const SizedBox(width: 160),
                            Text(
                              joinedText,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                            const SizedBox(width: 160),
                          ],
                        ),
                      ),
                    ),
                    if (lead.closable && widget.onDismiss != null)
                      IconButton(
                        tooltip: '暂时收起',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => widget.onDismiss?.call(lead.id),
                        icon: Icon(Icons.close_rounded, size: 16, color: fg),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Instant remote popup broadcast pushed from the Central Control Admin Console.
class CentralRemotePopupDialog extends StatefulWidget {
  const CentralRemotePopupDialog({
    super.key,
    required this.command,
    required this.orgName,
    required this.onAcknowledge,
  });

  final CentralCommand command;
  final String orgName;
  final Future<void> Function() onAcknowledge;

  @override
  State<CentralRemotePopupDialog> createState() =>
      _CentralRemotePopupDialogState();
}

class _CentralRemotePopupDialogState extends State<CentralRemotePopupDialog> {
  late int _secondsLeft;
  Timer? _timer;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final raw = widget.command.payload['countdownSec'];
    _secondsLeft = raw is num ? raw.toInt().clamp(0, 60) : 0;
    if (_secondsLeft > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _secondsLeft--;
          if (_secondsLeft <= 0) {
            _timer?.cancel();
            _timer = null;
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final payload = widget.command.payload;
    final title = (payload['title'] ?? '集控中心通知').toString();
    final message = (payload['message'] ?? payload['body'] ?? '').toString();
    final severity = (payload['severity'] ?? 'info').toString();
    final confirmLabel = (payload['confirmLabel'] ?? '我知道了').toString();

    final (Color bg, Color fg, IconData icon) = switch (severity) {
      'urgent' => (
        t.errorContainer,
        t.onErrorContainer,
        Icons.notification_important_rounded,
      ),
      'warning' => (
        t.isDark ? const Color(0xFF5C3200) : const Color(0xFFFFE2BD),
        t.isDark ? const Color(0xFFFFE2BD) : const Color(0xFF381E00),
        Icons.warning_amber_rounded,
      ),
      'celebration' => (
        t.secondaryContainer,
        t.onSecondaryContainer,
        Icons.celebration_rounded,
      ),
      _ => (t.primaryContainer, t.onPrimaryContainer, Icons.campaign_rounded),
    };

    return PopScope(
      canPop: _secondsLeft <= 0 && !_submitting,
      child: AlertDialog(
        key: const ValueKey('central-remote-popup-dialog'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: fg, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '来自 ${widget.orgName.isNotEmpty ? widget.orgName : '集控管理后台'}',
                    style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: 420,
            maxWidth: 560,
            maxHeight: 380,
          ),
          child: SingleChildScrollView(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 15.5,
                height: 1.55,
                color: t.onSurface,
              ),
            ),
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: _secondsLeft > 0 || _submitting
                ? null
                : () async {
                    setState(() => _submitting = true);
                    await widget.onAcknowledge();
                    if (context.mounted) Navigator.of(context).pop();
                  },
            child: Text(
              _secondsLeft > 0
                  ? '$confirmLabel（${_secondsLeft}s）'
                  : confirmLabel,
            ),
          ),
        ],
      ),
    );
  }
}

/// Non-dismissible Forced / Pinned Update blocking dialog under Central Control.
/// Defaults to downloading the cached installer directly from the Central Control server.
class CentralForcedUpdateDialog extends ConsumerStatefulWidget {
  const CentralForcedUpdateDialog({super.key});

  @override
  ConsumerState<CentralForcedUpdateDialog> createState() =>
      _CentralForcedUpdateDialogState();
}

class _CentralForcedUpdateDialogState
    extends ConsumerState<CentralForcedUpdateDialog> {
  bool _downloading = false;
  bool _installing = false;
  UpdateDownloadProgress? _progress;
  UpdateDownloadResult? _downloaded;
  String _error = '';

  Future<String> _resolveDir() async {
    try {
      final dl = await getDownloadsDirectory();
      if (dl != null) return p.join(dl.path, 'Zuoyetie-Updates');
    } catch (_) {}
    final dataDir = await ref
        .read(homeworkRepositoryProvider)
        .getDataDirectoryPath();
    return p.join(dataDir, 'updates');
  }

  Future<void> _downloadNow() async {
    final ccState = ref.read(centralControlControllerProvider);
    final hwState = ref.read(homeworkControllerProvider);
    final asset = ccState.forcedUpdateAsset;
    if (asset == null || _downloading) return;

    setState(() {
      _downloading = true;
      _error = '';
      _progress = UpdateDownloadProgress(
        receivedBytes: 0,
        totalBytes: asset.size,
        bytesPerSecond: 0,
        sourceLabel: asset.serverDownloadUrl.isNotEmpty
            ? '集控服务器高速通道'
            : '正在连接下载源...',
      );
    });

    try {
      final dir = await _resolveDir();
      final res = await ref
          .read(updateRepositoryProvider)
          .downloadReleaseAsset(
            asset: asset,
            destinationDir: dir,
            useMirror: hwState.db.update.useMirror,
            customMirror: hwState.db.update.customMirror,
            authBearerToken: hwState.db.control.deviceToken,
            preferServerDownload:
                hwState.db.control.updateDirective.preferServerDownload,
            serverSigningPublicKey: hwState.db.control.serverSigningPublicKey,
            assetId: ccState.forcedUpdateAssetId,
            onProgress: (prog) {
              if (mounted) setState(() => _progress = prog);
            },
          );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloaded = res;
      });
    } catch (e) {
      if (!mounted) return;
      ref
          .read(centralControlControllerProvider.notifier)
          .reportUpdate('确认更新下载失败 · $e');
      setState(() {
        _downloading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _installNow() async {
    final file = _downloaded?.filePath;
    if (file == null || _installing) return;
    setState(() => _installing = true);
    try {
      await ref.read(centralControlControllerProvider.notifier).refreshState();
      if (!mounted) return;
      final cc = ref.read(centralControlControllerProvider);
      if (!cc.forcedUpdateRequired ||
          cc.syncingState ||
          cc.lastError.isNotEmpty ||
          (cc.forcedUpdateAsset?.expectedSha256.toLowerCase() ?? '') !=
              _downloaded!.sha256Hex.toLowerCase()) {
        throw Exception('更新已撤回或变更');
      }
      await ref.read(homeworkControllerProvider.notifier).flushPendingWrites();
      await prepareInstaller(
        file,
        sha256: _downloaded!.sha256Hex,
        version: cc.forcedUpdateTargetVersion,
        rollback: cc.forcedUpdateIsRollback,
      );
      await ref.read(desktopShellControllerProvider.notifier).quitForInstall();
    } catch (e) {
      if (mounted) {
        ref
            .read(centralControlControllerProvider.notifier)
            .reportUpdate('确认更新安装失败 · $e');
        setState(() {
          _installing = false;
          _error = '启动安装程序失败：$e';
        });
      }
    }
  }

  String _fmtBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final ccState = ref.watch(centralControlControllerProvider);
    final cfg = ref.watch(homeworkControllerProvider).db.control;
    final t = ZuoyetieTokens.of(context);
    final asset = ccState.forcedUpdateAsset;
    final fromServer = asset?.serverDownloadUrl.isNotEmpty == true;

    // F1: Automatically dismiss immediately if admin revokes or clears forced update!
    ref.listen<bool>(
      centralControlControllerProvider.select((s) => s.forcedUpdateRequired),
      (prev, requiredNow) {
        if (!requiredNow && mounted) {
          final route = ModalRoute.of(context);
          if (route != null && route.isActive) {
            Navigator.of(context).removeRoute(route);
          }
        }
      },
    );

    return PopScope(
      canPop: !_downloading && !_installing,
      child: AlertDialog(
        key: const ValueKey('central-forced-update-dialog'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: t.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.system_update_alt_rounded,
                color: t.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    ccState.forcedUpdateIsRollback
                        ? '集控版本回退 · v${ccState.forcedUpdateTargetVersion}'
                        : (ccState.forcedUpdateIsPinned
                              ? '集控指定版本更新 · v${ccState.forcedUpdateTargetVersion}'
                              : '集控版本更新 · v${ccState.forcedUpdateTargetVersion}'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${cfg.orgName.isNotEmpty ? cfg.orgName : '集控中心'} · 当前版本 v${AppConstants.appVersion}',
                    style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                ccState.forcedUpdateMessage,
                style: TextStyle(fontSize: 14, color: t.onSurface, height: 1.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  Chip(
                    avatar: Icon(
                      fromServer
                          ? Icons.bolt_rounded
                          : Icons.cloud_download_rounded,
                      size: 16,
                    ),
                    label: Text(
                      fromServer ? '优先集控服务器高速下载' : '从发布源下载',
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (asset != null)
                    Chip(
                      label: Text(
                        '${asset.name} (${_fmtBytes(asset.size)})',
                        style: const TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (ccState.forcedUpdateNotes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  constraints: const BoxConstraints(maxHeight: 120),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: t.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      ccState.forcedUpdateNotes,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
              if (_downloading && _progress != null) ...<Widget>[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: _progress!.fraction,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_fmtBytes(_progress!.receivedBytes)} / ${_fmtBytes(_progress!.totalBytes)} · ${_progress!.sourceLabel}',
                  style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                ),
              ],
              if (_downloaded != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  '下载完成（${_downloaded!.sourceLabel}）${_downloaded!.sha256Verified ? '，SHA-256 校验通过' : ''}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1F7A4C),
                  ),
                ),
              ],
              if (_error.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(_error, style: TextStyle(fontSize: 12.5, color: t.error)),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          // F1: Classroom-safe escape hatches — never brick a board mid-lesson!
          if (!_downloading && !_installing)
            TextButton(
              onPressed: () {
                ref
                    .read(centralControlControllerProvider.notifier)
                    .snoozeForcedUpdate();
              },
              child: const Text('稍后提醒（30分钟）'),
            ),
          if (ccState.forcedUpdateAllowSkip && !_downloading && !_installing)
            OutlinedButton(
              onPressed: () async {
                await ref
                    .read(centralControlControllerProvider.notifier)
                    .skipForcedUpdateVersion(ccState.forcedUpdateTargetVersion);
              },
              child: const Text('跳过此版本'),
            ),
          if (_downloaded != null)
            FilledButton.icon(
              onPressed: _installing ? null : _installNow,
              icon: const Icon(Icons.install_desktop_rounded, size: 18),
              label: Text(_installing ? '正在退出安装…' : '立即退出并安装'),
            )
          else
            FilledButton.icon(
              onPressed: _downloading || asset == null ? null : _downloadNow,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                _downloading
                    ? '正在高速下载…'
                    : (asset == null ? '等待服务端上传当前平台安装包' : '立即下载更新'),
              ),
            ),
        ],
      ),
    );
  }
}
