import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/central_control_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../data/repositories/signed_update_repository.dart';
import '../../../domain/entities/central_control_models.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';

enum _EnrollMode { discover, pairing, bundle }

/// Dedicated Material Design 3 Central Control Settings Section.
/// Supports 4 modern binding flows:
/// 1. Server URL auto-discovery + visual Class selection (+ optional join code or admin approval)
/// 2. 6-digit Pairing Code (Device Flow, zero password typing on classroom board)
/// 3. One-paste `ZYT1:...` / `zuoyetie://enroll?...` invite bundle or `enrollment.json` import
class CentralControlSettingsSection extends ConsumerStatefulWidget {
  const CentralControlSettingsSection({super.key});

  @override
  ConsumerState<CentralControlSettingsSection> createState() =>
      _CentralControlSettingsSectionState();
}

class _CentralControlSettingsSectionState
    extends ConsumerState<CentralControlSettingsSection> {
  _EnrollMode _mode = _EnrollMode.discover;
  final TextEditingController _urlCtrl = TextEditingController();
  final TextEditingController _deviceNameCtrl = TextEditingController();
  final TextEditingController _joinCodeCtrl = TextEditingController();
  final TextEditingController _bundleCtrl = TextEditingController();

  bool _busy = false;
  String _errorMsg = '';
  CentralBootstrapInfo? _bootstrap;
  String? _selectedClassId;
  PairingSessionInfo? _activePairing;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    final ctrl = ref.read(centralControlControllerProvider.notifier);
    _deviceNameCtrl.text = ctrl.defaultDeviceName();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _urlCtrl.dispose();
    _deviceNameCtrl.dispose();
    _joinCodeCtrl.dispose();
    _bundleCtrl.dispose();
    super.dispose();
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// M15: When enrolling a classroom PC that already has local homework, let
  /// the teacher explicitly choose whether to merge/upload local history or
  /// start clean with the class cloud board (never silently pollute wrong class!).
  Future<bool?> _askEnrollmentDataChoice() async {
    final db = ref.read(homeworkControllerProvider).db;
    if (db.days.isEmpty) return false; // Nothing local to conflict with
    return showZuoyetieDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('本机已有历史作业，如何处理？'),
        content: const SizedBox(
          width: 440,
          child: Text(
            '检测到本机已有作业记录。为避免绑错班级污染他人数据，请选择加入集控后的数据策略：\n\n'
            '• 仅拉取班级云端作业（推荐）：清空本机旧作业，完全同步所选班级的云端内容。\n'
            '• 保留并合并上传：将本机现有作业合并上传到所选班级。',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('保留并合并上传'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空本机旧作业，仅用班级云端'),
          ),
        ],
      ),
    );
  }

  void _startPolling(PairingSessionInfo session) {
    _stopPolling();
    setState(() => _activePairing = session);
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!mounted) {
        _stopPolling();
        return;
      }
      final res = await ref
          .read(centralControlControllerProvider.notifier)
          .pollPairingStatus(
            serverUrl: session.serverUrl,
            pairingId: session.pairingId,
            pinnedSigningPublicKey: session.signingPublicKey,
            autoCommit: false,
          );
      if (!mounted) return;
      if (res.status == 'approved') {
        _stopPolling();
        final clearLocal = await _askEnrollmentDataChoice();
        if (!mounted) return;
        if (clearLocal == null) {
          setState(() => _activePairing = null);
          return;
        }
        await ref
            .read(centralControlControllerProvider.notifier)
            .commitApprovedEnrollment(res, clearLocalHomeworkFirst: clearLocal);
        if (!mounted) return;
        setState(() {
          _activePairing = null;
          _errorMsg = '';
        });
        showZuoyetieSnackBar(
          context,
          '已成功加入集控：${res.config?.displayServiceTitle ?? ''}',
          icon: Icons.verified_rounded,
        );
      } else if (res.status == 'rejected' ||
          res.status == 'expired' ||
          res.status == 'error') {
        _stopPolling();
        setState(() {
          _activePairing = null;
          _errorMsg =
              res.error ??
              (res.status == 'rejected' ? '管理员已拒绝此配对请求' : '配对码已过期，请重新生成');
        });
      }
    });
  }

  Future<void> _probeServer() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      setState(() => _errorMsg = '请输入集控服务器地址');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = '';
    });
    try {
      final info = await ref
          .read(centralControlControllerProvider.notifier)
          .probeServer(url);
      if (!mounted) return;
      setState(() {
        _bootstrap = info;
        // Section 3: NEVER pre-select class 1 to prevent binding to the wrong class!
        _selectedClassId = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMsg = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinSelectedClass() async {
    final boot = _bootstrap;
    final classId = _selectedClassId ?? '';
    final enrollCode = _joinCodeCtrl.text.trim();
    if (boot == null) {
      setState(() => _errorMsg = '请先探测集控服务器');
      return;
    }
    if (classId.isEmpty && enrollCode.isEmpty) {
      setState(() => _errorMsg = '请明确选择一个班级，或输入该班专属设备绑定码');
      return;
    }
    final clearLocal = await _askEnrollmentDataChoice();
    if (clearLocal == null || !mounted) return;

    setState(() {
      _busy = true;
      _errorMsg = '';
    });
    try {
      final res = await ref
          .read(centralControlControllerProvider.notifier)
          .enrollWithClass(
            serverUrl: boot.serverUrl,
            classId: classId,
            enrollCode: enrollCode,
            deviceName: _deviceNameCtrl.text.trim(),
            pinnedSigningPublicKey: boot.signingPublicKey,
            clearLocalHomeworkFirst: clearLocal,
          );
      if (!mounted) return;
      if (res.status == 'approved') {
        showZuoyetieSnackBar(
          context,
          '已成功加入集控：${res.config?.displayServiceTitle ?? boot.orgName}',
          icon: Icons.verified_rounded,
        );
      } else if (res.status == 'pending' && res.pairing != null) {
        _startPolling(res.pairing!);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMsg = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestPairing() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty) {
      setState(() => _errorMsg = '请先输入集控服务器地址');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = '';
    });
    try {
      final session = await ref
          .read(centralControlControllerProvider.notifier)
          .startPairing(
            serverUrl: url,
            deviceName: _deviceNameCtrl.text.trim(),
            preferredClassId: _selectedClassId,
          );
      if (!mounted) return;
      _startPolling(session);
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMsg = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enrollFromBundle({String? rawOverride}) async {
    final raw = (rawOverride ?? _bundleCtrl.text).trim();
    final parsed = ParsedJoinBundle.tryParse(raw);
    if (parsed == null) {
      setState(() => _errorMsg = '无法识别接入串或配置文件，请粘贴后台生成的 ZYT1:... 接入串');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = '';
    });
    try {
      var classId = parsed.classId;
      if (classId.isEmpty && parsed.inviteCode.isNotEmpty) {
        final boot = await ref
            .read(centralControlControllerProvider.notifier)
            .discoverWithInvite(
              serverUrl: parsed.serverUrl,
              inviteCode: parsed.inviteCode,
            );
        if (!mounted) return;
        if (boot.classes.isEmpty) {
          throw Exception('集控服务器尚未创建任何班级，请先在后台创建班级');
        }
        final picked = await _pickClassDialog(boot);
        if (picked == null || !mounted) {
          setState(() => _busy = false);
          return;
        }
        classId = picked;
      }
      final clearLocal = await _askEnrollmentDataChoice();
      if (clearLocal == null || !mounted) {
        setState(() => _busy = false);
        return;
      }
      final res = await ref
          .read(centralControlControllerProvider.notifier)
          .enrollWithInvite(
            serverUrl: parsed.serverUrl,
            inviteCode: parsed.inviteCode,
            classId: classId,
            deviceName: _deviceNameCtrl.text.trim(),
            pinnedSigningPublicKey: parsed.signingPublicKey,
            clearLocalHomeworkFirst: clearLocal,
          );
      if (!mounted) return;
      if (res.status == 'approved') {
        showZuoyetieSnackBar(
          context,
          '一键接入成功：${res.config?.displayServiceTitle ?? ''}',
          icon: Icons.verified_rounded,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMsg = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importProvisioningFile() async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: '集控预置配置文件', extensions: <String>['json']),
      ],
    );
    if (file == null || !mounted) return;
    final content = await file.readAsString();
    _bundleCtrl.text = content.trim();
    await _enrollFromBundle(rawOverride: content);
  }

  Future<String?> _pickClassDialog(CentralBootstrapInfo boot) {
    return showZuoyetieDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('选择班级 · ${boot.orgName}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final c in boot.classes)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: const Icon(Icons.school_rounded),
                    title: Text(c.name),
                    subtitle: c.grade.isNotEmpty ? Text(c.grade) : null,
                    onTap: () => Navigator.of(ctx).pop(c.id),
                  ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmUnenroll(CentralControlConfig cfg) async {
    final unlockCtrl = TextEditingController();
    final needsUnlock = cfg.effectivePolicy.lockUnenroll;
    final ok = await showZuoyetieDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(needsUnlock ? '验证管理员口令以退出集控' : '退出集控中心？'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                needsUnlock
                    ? '「${cfg.orgName}」已开启退出保护，请输入管理员密码、集控解除口令或离线应急退出 PIN（服务器离线时仍可凭应急 PIN 退出）。'
                    : '退出后本机将恢复为独立单机模式，可重新自行配置 WebDAV/自建同步与 AI 接口。本地已有作业会完整保留。',
              ),
              if (needsUnlock) ...<Widget>[
                const SizedBox(height: 12),
                TextField(
                  controller: unlockCtrl,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '管理员密码 / 解除口令',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认退出集控'),
          ),
        ],
      ),
    );
    final code = unlockCtrl.text.trim();
    unlockCtrl.dispose();
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(centralControlControllerProvider.notifier)
          .unenroll(unlockCode: code);
      if (mounted) {
        showZuoyetieSnackBar(
          context,
          '已退出集控中心，AI 与云同步已恢复手动配置',
          icon: Icons.link_off_rounded,
        );
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(
          context,
          e.toString().replaceFirst('Exception: ', ''),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final ccState = ref.watch(centralControlControllerProvider);
    final cfg = hwState.db.control;
    final cs = Theme.of(context).colorScheme;
    final t = ZuoyetieTokens.of(context);

    if (cfg.isActive) {
      return _buildEnrolledView(context, cfg, ccState, cs, t);
    }
    return _buildUnenrolledView(context, cs);
  }

  Widget _buildEnrolledView(
    BuildContext context,
    CentralControlConfig cfg,
    CentralControlRuntimeState ccState,
    ColorScheme cs,
    ZuoyetieTokens t,
  ) {
    final pol = cfg.effectivePolicy;
    final upd = cfg.updateDirective;
    final lockedTags = <String>[
      if (pol.lockTheme) '主题已锁定',
      if (pol.lockScale) '字号已锁定',
      if (pol.lockStartupWindow) '启动窗口已锁定',
      if (pol.lockSubjects) '科目已锁定',
      if (!pol.allowCardStudio) '禁用卡片工坊',
      if (!pol.allowClearDay) '禁清空当日',
      if (!pol.allowWipeData) '禁抹掉数据',
      if (!pol.allowLocalPlugins) '仅托管插件',
      if (pol.readOnlyMode) '只读展示模式',
      if (pol.lockUnenroll) '退出集控需验证',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Hero Connected Service Card
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: cs.primaryContainer.withValues(alpha: t.isDark ? 0.38 : 0.52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: cs.primary.withValues(alpha: 0.35)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 28,
                        color: cs.onPrimary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  cfg.orgName.isNotEmpty
                                      ? cfg.orgName
                                      : '已连接集控服务',
                                  key: const ValueKey('central-org-name'),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: ccState.sseConnected
                                      ? const Color(0xFF1F7A4C)
                                      : cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  ccState.sseConnected ? '实时在线' : '已绑定',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: ccState.sseConnected
                                        ? Colors.white
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '所属班级：${cfg.className.isNotEmpty ? cfg.className : cfg.classId}'
                            '${cfg.classGrade.isNotEmpty ? '（${cfg.classGrade}）' : ''}'
                            '  ·  设备：${cfg.deviceName.isNotEmpty ? cfg.deviceName : cfg.deviceId}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            cfg.normalizedServerUrl,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    FilledButton.icon(
                      onPressed: ccState.syncingState
                          ? null
                          : () async {
                              await ref
                                  .read(
                                    centralControlControllerProvider.notifier,
                                  )
                                  .refreshState();
                              await ref
                                  .read(homeworkControllerProvider.notifier)
                                  .syncNow();
                              if (context.mounted) {
                                showZuoyetieSnackBar(
                                  context,
                                  '已同步最新集控策略与班级作业',
                                  icon: Icons.sync_rounded,
                                );
                              }
                            },
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        ccState.syncingState ? '同步中...' : '立即同步策略与作业',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => unawaited(_confirmUnenroll(cfg)),
                      icon: const Icon(Icons.link_off_rounded, size: 18),
                      label: const Text('退出集控'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Automatic Takeover Matrix
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: cs.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '集控自动接管状态',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                _TakeoverRow(
                  icon: Icons.cloud_sync_rounded,
                  title: '班级作业云同步',
                  status: '已由集控接管（每 ${pol.syncIntervalSec} 秒 + 实时推送）',
                  active: true,
                ),
                _TakeoverRow(
                  icon: Icons.auto_awesome_rounded,
                  title: 'AI 语音与整理服务',
                  status: cfg.aiStatus.enabled
                      ? '已由集控代理接管（LLM: ${cfg.aiStatus.llmReady ? cfg.aiStatus.llmModel : '未配'} · ASR: ${cfg.aiStatus.asrReady ? cfg.aiStatus.asrModel : '未配'}）'
                      : '已由集控接管（服务端当前未启用 AI）',
                  active: cfg.aiStatus.enabled,
                ),
                _TakeoverRow(
                  icon: Icons.extension_rounded,
                  title: '远程插件托管',
                  status: cfg.managedPlugins.isEmpty
                      ? '暂无强制下发插件'
                      : '已同步 ${cfg.managedPlugins.length} 个集控托管插件',
                  active: cfg.managedPlugins.isNotEmpty,
                ),
                _TakeoverRow(
                  icon: Icons.campaign_rounded,
                  title: '顶部滚动公告',
                  status: cfg.announcements.isEmpty
                      ? '当前无生效公告'
                      : '正在展示 ${cfg.announcements.length} 条集控公告',
                  active: cfg.announcements.isNotEmpty,
                ),
                _TakeoverRow(
                  icon: Icons.system_update_alt_rounded,
                  title: '版本更新通道',
                  status: upd.isForced
                      ? '${upd.mode == "rollback" ? "回退" : "更新"}至 ${upd.targetVersion.isEmpty ? "集控指定版本" : "v${upd.targetVersion}"} · ${switch (upd.timing) {
                          "startup" => "下次启动自动安装",
                          "immediate" => "下载完成后立即重启更新",
                          "idle" => "空闲时自动重启（无人操作约 2 分钟）",
                          "window" => "${upd.windowStart} 至 ${upd.windowEnd} 无人自动安装",
                          _ => "需要老师确认",
                        }}'
                      : '自动更新已关闭，可手动检查',
                  active: upd.isForced,
                ),
                if (ccState.updateStatus.isNotEmpty)
                  _TakeoverRow(
                    icon: Icons.history_rounded,
                    title: '更新进度与结果',
                    status: ccState.updateStatus,
                    active:
                        ccState.updateProgress != null ||
                        ccState.updateReadyToInstall,
                  ),
                if (ccState.updateReadyToInstall ||
                    (upd.isForced &&
                        upd.timing != 'confirm' &&
                        upd.targetVersion.isNotEmpty &&
                        SignedUpdateRepository.compareVersions(
                              upd.targetVersion,
                              AppConstants.appVersion,
                            ) !=
                            0)) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        key: const ValueKey('central-restart-update-btn'),
                        onPressed: ccState.updateRestarting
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
                        icon: ccState.updateRestarting
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.restart_alt_rounded, size: 17),
                        label: Text(
                          ccState.updateRestarting
                              ? '正在准备重启更新...'
                              : (ccState.updateReadyToInstall
                                    ? '立即重启并应用 v${ccState.readyUpdateVersion}'
                                    : '立即下载并重启更新至 v${upd.targetVersion}'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),

        if (lockedTags.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: cs.surfaceContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '当前生效的集控锁定策略（策略版本 #${cfg.policyVersion}）',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final tag in lockedTags)
                        Chip(
                          avatar: Icon(
                            Icons.lock_rounded,
                            size: 15,
                            color: cs.primary,
                          ),
                          label: Text(
                            tag,
                            style: const TextStyle(fontSize: 12),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUnenrolledView(BuildContext context, ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Hero intro card
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: cs.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.hub_rounded,
                    size: 26,
                    color: cs.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '加入学校 / 组织集控中心',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '连接集控后将自动显示学校/服务名称、自动接管班级云同步与 AI 服务，并支持远程策略下发、顶部滚动公告、即时弹窗、远程插件安装与局域网高速强制更新。未加入集控时仍可在「独立同步 / AI 助手」自由配置 WebDAV 或个人接口。',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3-Mode Modern Binding Selector
        SegmentedButton<_EnrollMode>(
          showSelectedIcon: false,
          segments: const <ButtonSegment<_EnrollMode>>[
            ButtonSegment<_EnrollMode>(
              value: _EnrollMode.discover,
              icon: Icon(Icons.school_rounded, size: 18),
              label: Text('地址选班加入'),
            ),
            ButtonSegment<_EnrollMode>(
              value: _EnrollMode.pairing,
              icon: Icon(Icons.pin_rounded, size: 18),
              label: Text('6 位配对码（免输密码）'),
            ),
            ButtonSegment<_EnrollMode>(
              value: _EnrollMode.bundle,
              icon: Icon(Icons.qr_code_2_rounded, size: 18),
              label: Text('一键接入串 / 配置文件'),
            ),
          ],
          selected: <_EnrollMode>{_mode},
          onSelectionChanged: (next) {
            if (next.isNotEmpty) {
              _stopPolling();
              setState(() {
                _mode = next.first;
                _activePairing = null;
                _errorMsg = '';
              });
            }
          },
        ),
        const SizedBox(height: 14),

        if (_activePairing != null)
          _buildPairingWaitingCard(_activePairing!, cs)
        else if (_mode == _EnrollMode.discover)
          _buildDiscoverPanel(cs)
        else if (_mode == _EnrollMode.pairing)
          _buildPairingPanel(cs)
        else
          _buildBundlePanel(cs),

        if (_errorMsg.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.error_outline_rounded, size: 18, color: cs.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _errorMsg,
                    style: TextStyle(fontSize: 13, color: cs.onErrorContainer),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDiscoverPanel(ColorScheme cs) {
    final boot = _bootstrap;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const ValueKey('central-server-url'),
                    controller: _urlCtrl,
                    decoration: const InputDecoration(
                      labelText: '集控服务器地址',
                      hintText: 'https://school.example.org',
                      prefixIcon: Icon(Icons.dns_rounded),
                      isDense: true,
                    ),
                    onSubmitted: (_) => unawaited(_probeServer()),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonalIcon(
                  key: const ValueKey('central-probe-btn'),
                  onPressed: _busy ? null : _probeServer,
                  icon: const Icon(Icons.travel_explore_rounded, size: 18),
                  label: Text(_busy ? '探测中...' : '探测服务与班级'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _deviceNameCtrl,
              decoration: const InputDecoration(
                labelText: '本机显示名称（便于后台识别教室）',
                hintText: '例如：高二(3)班 希沃大屏',
                prefixIcon: Icon(Icons.desktop_windows_rounded),
                isDense: true,
              ),
            ),
            if (boot != null) ...<Widget>[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.verified_rounded, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            boot.orgName,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (boot.orgSubtitle.isNotEmpty)
                            Text(
                              boot.orgSubtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          Text(
                            '地址：${boot.serverUrl}${boot.signingPublicKey.isNotEmpty ? ' · 公钥指纹：${boot.signingPublicKey.length > 16 ? '${boot.signingPublicKey.substring(0, 8)}…${boot.signingPublicKey.substring(boot.signingPublicKey.length - 8)}' : boot.signingPublicKey}' : ''}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${boot.classes.length} 个班级',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (boot.classes.isEmpty) ...<Widget>[
                Text(
                  '当前服务器已隐藏未登录班级名单（隐私保护模式）。请直接输入本班专属设备绑定码，或改用「6 位配对码」由信息老师在后台分配班级。',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 10),
              ] else ...<Widget>[
                const Text(
                  '请明确选择本教室所属班级（不默认预选）：',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final c in boot.classes)
                      ChoiceChip(
                        label: Text(
                          c.grade.isNotEmpty
                              ? '${c.grade} · ${c.name}'
                              : c.name,
                        ),
                        selected: _selectedClassId == c.id,
                        onSelected: (_) =>
                            setState(() => _selectedClassId = c.id),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _joinCodeCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: '本班设备绑定码（独立于家长只读码与编辑码；留空可向后台发起配对审批）',
                  hintText: '输入管理员提供的班级设备绑定码',
                  prefixIcon: Icon(Icons.key_rounded),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _joinSelectedClass,
                  icon: const Icon(Icons.login_rounded, size: 18),
                  label: Text(
                    _joinCodeCtrl.text.trim().isNotEmpty
                        ? '使用绑定码加入班级'
                        : '提交加入申请',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPairingPanel(ColorScheme cs) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '最适合教室一体机大屏：无需输入任何授权码或密码。点击生成 6 位配对码后，管理员在手机或电脑后台选中班级一键批准，本机即刻自动完成绑定！',
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _urlCtrl,
              decoration: const InputDecoration(
                labelText: '集控服务器地址',
                hintText: 'https://school.example.org',
                prefixIcon: Icon(Icons.dns_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _deviceNameCtrl,
              decoration: const InputDecoration(
                labelText: '本机设备名称',
                prefixIcon: Icon(Icons.desktop_windows_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const ValueKey('central-request-pairing-btn'),
                onPressed: _busy ? null : _requestPairing,
                icon: const Icon(Icons.pin_rounded, size: 18),
                label: Text(_busy ? '正在生成...' : '生成 6 位配对码'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPairingWaitingCard(PairingSessionInfo session, ColorScheme cs) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.primaryContainer.withValues(alpha: 0.48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: <Widget>[
            Text(
              '${session.orgName.isNotEmpty ? session.orgName : '集控中心'} · 等待管理员批准',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: cs.primary, width: 2),
              ),
              child: SelectableText(
                session.displayCode,
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                  color: cs.primary,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text(
                  '请在管理后台「设备与绑定」核对此配对码并分配班级，批准后自动连接…',
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                _stopPolling();
                setState(() => _activePairing = null);
              },
              child: const Text('取消配对'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBundlePanel(ColorScheme cs) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '粘贴管理员在后台生成的「一键接入串」（ZYT1:... 或 zuoyetie://enroll?...），或直接导入批量部署配置文件 enrollment.json。',
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('central-bundle-input'),
              controller: _bundleCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '一键接入串 / enrollment.json 内容',
                hintText: 'ZYT1:eyJ2IjoxLCJzIjoi...',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: () async {
                    final clip = await Clipboard.getData(Clipboard.kTextPlain);
                    if (clip?.text != null && clip!.text!.trim().isNotEmpty) {
                      _bundleCtrl.text = clip.text!.trim();
                    }
                  },
                  icon: const Icon(Icons.content_paste_rounded, size: 17),
                  label: const Text('从剪贴板粘贴'),
                ),
                if (!kIsWeb)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _importProvisioningFile,
                    icon: const Icon(Icons.upload_file_rounded, size: 17),
                    label: const Text('导入 enrollment.json'),
                  ),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => unawaited(_enrollFromBundle()),
                  icon: const Icon(Icons.bolt_rounded, size: 18),
                  label: Text(_busy ? '接入中...' : '一键接入集控'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TakeoverRow extends StatelessWidget {
  const _TakeoverRow({
    required this.icon,
    required this.title,
    required this.status,
    required this.active,
  });

  final IconData icon;
  final String title;
  final String status;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Icon(
            icon,
            size: 19,
            color: active ? cs.primary : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 132,
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
          Expanded(
            child: Text(
              status,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
