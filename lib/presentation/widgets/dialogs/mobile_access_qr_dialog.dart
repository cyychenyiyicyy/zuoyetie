import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/central_control_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/qr_code_encoder.dart';
import '../../../data/repositories/central_control_repository.dart';
import '../../../domain/entities/central_control_models.dart';
import '../../common/zuoyetie_snackbar.dart';

/// Displays a short-lived, single-use QR code that lets a phone open and
/// passwordlessly edit (or view) the current classroom's homework board.
class MobileAccessQrDialog extends ConsumerStatefulWidget {
  const MobileAccessQrDialog({super.key});

  @override
  ConsumerState<MobileAccessQrDialog> createState() =>
      _MobileAccessQrDialogState();
}

class _MobileAccessQrDialogState extends ConsumerState<MobileAccessQrDialog> {
  String _selectedRole = 'edit';
  bool _loading = true;
  bool _revokingSession = false;
  String? _error;
  MobileAccessQrInfo? _qrInfo;
  String _status = 'pending'; // pending | claimed | expired | revoked
  bool _canRevokeSession = false;
  int _remainingSec = 0;
  int _localExpiresAtMs = 0;
  CentralControlConfig? _lastConfig;
  CentralControlRepository? _repoRef;

  Timer? _countdownTimer;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(homeworkControllerProvider).db.control;
    _lastConfig = cfg;
    _repoRef = ref.read(centralControlRepositoryProvider);
    if (cfg.effectivePolicy.readOnlyMode) {
      _selectedRole = 'read';
    }
    unawaited(_generateQr());
  }

  @override
  void dispose() {
    _stopTimers();
    // Auto-revoke unclaimed pending ticket on dialog close for safety
    final info = _qrInfo;
    final cfg = _lastConfig;
    final repo = _repoRef;
    if (info != null &&
        _status == 'pending' &&
        cfg != null &&
        cfg.isActive &&
        repo != null) {
      unawaited(
        repo.revokeMobileAccessQr(cfg, info.ticketId).catchError((_) {}),
      );
    }
    super.dispose();
  }

  void _stopTimers() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _generateQr({String? roleOverride}) async {
    final cfg = ref.read(homeworkControllerProvider).db.control;
    _lastConfig = cfg;
    final repo = ref.read(centralControlRepositoryProvider);
    _repoRef = repo;
    final targetRole = roleOverride ?? _selectedRole;

    _stopTimers();
    setState(() {
      _selectedRole = targetRole;
      _loading = true;
      _error = null;
      _status = 'pending';
      _canRevokeSession = false;
    });

    try {
      final info = await repo.createMobileAccessQr(
        cfg,
        role: targetRole,
        ttlSec: 120,
      );
      if (!mounted) return;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final ttlMs = (info.expiresAt - info.serverTime).clamp(15000, 300000);
      setState(() {
        _qrInfo = info;
        _selectedRole = info.role;
        _loading = false;
        _status = 'pending';
        _canRevokeSession = false;
        _localExpiresAtMs = nowMs + ttlMs;
        _remainingSec = (ttlMs / 1000).ceil();
      });
      _startTimers();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _startTimers() {
    _stopTimers();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_status != 'pending') return;
      final leftMs = _localExpiresAtMs - DateTime.now().millisecondsSinceEpoch;
      final leftSec = leftMs > 0 ? (leftMs / 1000).ceil() : 0;
      if (leftSec <= 0) {
        setState(() {
          _remainingSec = 0;
          _status = 'expired';
        });
        _stopTimers();
      } else if (leftSec != _remainingSec) {
        setState(() => _remainingSec = leftSec);
      }
    });

    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_pollStatus());
    });
  }

  Future<void> _pollStatus() async {
    final info = _qrInfo;
    if (!mounted || info == null) return;
    if (_status == 'expired' || _status == 'revoked') {
      _stopTimers();
      return;
    }
    final cfg = ref.read(homeworkControllerProvider).db.control;
    if (!cfg.isActive) return;
    try {
      final res = await ref
          .read(centralControlRepositoryProvider)
          .pollMobileAccessQr(cfg, info.ticketId);
      if (!mounted || _qrInfo?.ticketId != info.ticketId) return;
      setState(() {
        _status = res.status;
        _canRevokeSession = res.canRevokeSession;
      });
      if (res.status == 'expired' ||
          res.status == 'revoked' ||
          (res.status == 'claimed' && !res.canRevokeSession)) {
        _stopTimers();
      }
    } catch (_) {
      // Transient polling hiccup: keep waiting quietly
    }
  }

  Future<void> _revokeIssuedSession() async {
    final info = _qrInfo;
    if (info == null || _revokingSession) return;
    final cfg = ref.read(homeworkControllerProvider).db.control;
    setState(() => _revokingSession = true);
    try {
      await ref
          .read(centralControlRepositoryProvider)
          .revokeMobileAccessQr(cfg, info.ticketId, revokeSession: true);
      if (!mounted) return;
      setState(() {
        _revokingSession = false;
        _status = 'revoked';
        _canRevokeSession = false;
      });
      _stopTimers();
      showZuoyetieSnackBar(
        context,
        '已撤销本次手机登录授权，手机端下次操作将需重新验证',
        icon: Icons.verified_user_rounded,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _revokingSession = false);
      showZuoyetieSnackBar(
        context,
        '撤销失败：${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    }
  }

  String _formatCountdown(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final cfg = ref.watch(homeworkControllerProvider).db.control;
    final readOnlyForced =
        (_qrInfo?.readOnlyForced ?? false) || cfg.effectivePolicy.readOnlyMode;
    final classLabel = _qrInfo?.className.isNotEmpty == true
        ? _qrInfo!.className
        : (cfg.className.isNotEmpty ? cfg.className : '当前班级');
    final compactViewport = MediaQuery.sizeOf(context).height < 660;
    final qrBoxSize = compactViewport ? 224.0 : 264.0;

    return Dialog(
      key: const ValueKey('mobile-access-qr-dialog'),
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: t.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.qr_code_2_rounded,
                      color: t.onPrimaryContainer,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '手机扫码访问',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        Text(
                          '${cfg.orgName.isNotEmpty ? '${cfg.orgName} · ' : ''}$classLabel',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Permission selector (Edit vs Read-only)
              Row(
                children: <Widget>[
                  Expanded(
                    child: ChoiceChip(
                      key: const ValueKey('qr-role-edit'),
                      label: Center(
                        child: Text(
                          '扫码可编辑作业',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: (_selectedRole == 'edit' && !readOnlyForced)
                                ? t.onPrimaryContainer
                                : t.onSurface,
                          ),
                        ),
                      ),
                      selected: _selectedRole == 'edit' && !readOnlyForced,
                      onSelected: readOnlyForced || _loading
                          ? null
                          : (selected) {
                              if (selected && _selectedRole != 'edit') {
                                unawaited(_generateQr(roleOverride: 'edit'));
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      key: const ValueKey('qr-role-read'),
                      label: Center(
                        child: Text(
                          '仅查看与缺交',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: (_selectedRole == 'read' || readOnlyForced)
                                ? t.onPrimaryContainer
                                : t.onSurface,
                          ),
                        ),
                      ),
                      selected: _selectedRole == 'read' || readOnlyForced,
                      onSelected: _loading
                          ? null
                          : (selected) {
                              if (selected && _selectedRole != 'read') {
                                unawaited(_generateQr(roleOverride: 'read'));
                              }
                            },
                    ),
                  ),
                ],
              ),
              if (readOnlyForced) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  '集控策略已开启只读模式，手机扫码仅授予只读权限。',
                  style: TextStyle(fontSize: 12, color: t.onTertiaryContainer),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 16),

              // QR Code stage
              Center(
                child: Container(
                  width: qrBoxSize,
                  height: qrBoxSize,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: t.outlineVariant, width: 1.2),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _buildQrStage(t, qrSize: qrBoxSize - 8),
                ),
              ),
              const SizedBox(height: 14),

              // Live status bar
              _buildStatusBanner(t),
              const SizedBox(height: 10),
              Text(
                '手机微信/浏览器扫码即免输入授权码访问（自动保持登录）。每个二维码仅限单次使用、2 分钟失效，关闭窗口将立即作废未扫二维码。',
                style: TextStyle(
                  fontSize: 12,
                  color: t.onSurfaceVariant,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),

              // Action buttons
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 10,
                runSpacing: 8,
                children: <Widget>[
                  if (_status == 'claimed' && _canRevokeSession)
                    OutlinedButton.icon(
                      key: const ValueKey('qr-revoke-session-btn'),
                      onPressed: _revokingSession ? null : _revokeIssuedSession,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: t.error,
                        side: BorderSide(color: t.error.withValues(alpha: 0.5)),
                      ),
                      icon: const Icon(Icons.block_rounded, size: 17),
                      label: Text(_revokingSession ? '撤销中...' : '撤销本次手机授权'),
                    ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('qr-refresh-btn'),
                    onPressed: _loading ? null : () => _generateQr(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('刷新二维码'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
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

  Widget _buildQrStage(ZuoyetieTokens t, {double qrSize = 256}) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.error_outline_rounded, size: 36, color: t.error),
            const SizedBox(height: 10),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.error),
            ),
          ],
        ),
      );
    }
    final info = _qrInfo;
    if (info == null) return const SizedBox.shrink();

    final isInactive = _status != 'pending';
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Opacity(
          opacity: isInactive ? 0.18 : 1.0,
          child: QrCodeView(
            key: const ValueKey('mobile-access-qr-view'),
            data: info.qrUrl,
            size: qrSize,
          ),
        ),
        if (_status == 'claimed')
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFF2E9E5B),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 34,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                '手机已扫码连接',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF14532D),
                ),
              ),
            ],
          )
        else if (_status == 'expired' || _status == 'revoked')
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                _status == 'expired'
                    ? Icons.timer_off_rounded
                    : Icons.block_rounded,
                size: 42,
                color: t.onSurface,
              ),
              const SizedBox(height: 8),
              Text(
                _status == 'expired' ? '二维码已过期' : '已撤销授权',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: t.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => _generateQr(),
                child: const Text('点击刷新'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildStatusBanner(ZuoyetieTokens t) {
    final (Color bg, Color fg, IconData icon, String text) = switch (_status) {
      'claimed' => (
        const Color(0xFF2E9E5B).withValues(alpha: 0.14),
        const Color(0xFF1E7E45),
        Icons.smartphone_rounded,
        _selectedRole == 'edit'
            ? '手机已免密登录（可编辑作业与登记缺交）'
            : '手机已免密登录（仅只读查看）',
      ),
      'expired' => (
        t.errorContainer.withValues(alpha: 0.6),
        t.onErrorContainer,
        Icons.schedule_rounded,
        '二维码已超时失效，请点击「刷新二维码」重新生成',
      ),
      'revoked' => (
        t.surfaceContainerHighest,
        t.onSurfaceVariant,
        Icons.lock_rounded,
        '本次授权已撤销，如需继续请重新生成二维码',
      ),
      _ => (
        t.primaryContainer.withValues(alpha: 0.55),
        t.onPrimaryContainer,
        Icons.schedule_rounded,
        _loading
            ? '正在向集控服务器申请安全免密凭证...'
            : '等待手机扫码 · 有效期剩余 ${_formatCountdown(_remainingSec)}',
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
