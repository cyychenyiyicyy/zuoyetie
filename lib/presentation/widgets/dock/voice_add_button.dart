import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../data/audio/audio_capture_service.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/ai_lab_models.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';
import '../christmas/christmas_comic_ui.dart';
import '../dialogs/ai_add_dialog.dart';

/// Keep the pointer on the dock. Opening a route while pressed cancels the
/// original gesture, so review only starts after release and transcription.
class VoiceAddButton extends ConsumerStatefulWidget {
  const VoiceAddButton({
    super.key,
    required this.ringOpen,
    required this.onTap,
    required this.openSettings,
    this.capture,
  });
  final bool ringOpen;
  final VoidCallback onTap, openSettings;
  final AudioCaptureService? capture;
  @override
  ConsumerState<VoiceAddButton> createState() => _VoiceAddButtonState();
}

enum _Phase { idle, opening, recording, recognizing }

class _VoiceAddButtonState extends ConsumerState<VoiceAddButton>
    with WidgetsBindingObserver {
  late final AudioCaptureService _audio;
  _Phase _phase = _Phase.idle;
  Future<bool>? _opening;
  Timer? _timeout;
  late String _date;
  late AiConfig _ai;
  bool _held = false;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    _audio = widget.capture ?? AudioCaptureService();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeout?.cancel();
    unawaited(_audio.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _cancel();
    }
  }

  void _message(String text) {
    if (mounted) showZuoyetieSnackBar(context, text, isError: true);
  }

  Future<void> _begin() async {
    if (_phase != _Phase.idle || widget.ringOpen) return;
    final state = ref.read(homeworkControllerProvider);
    _ai = state.db.ai;
    _date = state.activeDate;
    if (state.db.control.isActive &&
        !state.db.control.effectivePolicy.allowVoiceAi) {
      showZuoyetieSnackBar(context, '学校集控已禁用语音口述添加作业', isError: true);
      return;
    }
    if (!state.db.isAiReady('asr')) {
      showZuoyetieSnackBar(
        context,
        state.db.control.isActive ? '集控服务器暂未启用语音识别服务' : '请先配置语音识别接口',
        actionLabel: '去设置',
        onAction: widget.openSettings,
      );
      return;
    }
    _held = true;
    _cancelled = false;
    setState(() => _phase = _Phase.opening);
    final opening = _opening = _audio.startSingleShot();
    final ok = await opening;
    if (!mounted) {
      await _audio.dispose();
      return;
    }
    if (!_held) return; // Release already owns the pending permission request.
    if (!ok) {
      _held = false;
      setState(() => _phase = _Phase.idle);
      _message('无法打开麦克风，请检查录音权限');
      return;
    }
    setState(() => _phase = _Phase.recording);
    _timeout = Timer(
      const Duration(seconds: AppConstants.tieCloudMaxAudioSeconds),
      () {
        _cancel();
        _message('录音已达时长上限，请分段口述');
      },
    );
  }

  void _cancel() {
    _cancelled = true;
    if (_held) unawaited(_end());
  }

  Future<void> _end() async {
    if (!_held) return;
    _held = false;
    _timeout?.cancel();
    setState(() => _phase = _Phase.recognizing);
    try {
      final ok = await _opening!;
      if (!ok) {
        if (!_cancelled) {
          _message('未获得录音权限，请检查麦克风');
        }
        return;
      }
      final wav = await _audio.stopSingleShotWav();
      if (!mounted || _cancelled) return;
      if (wav == null || wav.length <= 44) {
        _message('没有录到声音，请按住说话，说完再松开');
        return;
      }
      final text =
          (await ref.read(aiServiceRepositoryProvider).transcribeWav(_ai, wav))
              .trim();
      if (!mounted || _cancelled) return;
      if (text.isEmpty) {
        _message('未识别到语音，请重新按住说话');
        return;
      }
      List<AiParsedItem> items = const [];
      if (ref.read(homeworkControllerProvider).db.isAiReady('llm')) {
        try {
          items =
              (await ref
                      .read(aiServiceRepositoryProvider)
                      .parseManualHomework(_ai, text))
                  .items;
        } catch (_) {
          // Keep the transcript available when the optional model is unavailable.
        }
        if (!mounted || _cancelled) return;
      }
      await showZuoyetieDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            AiAddDialog(transcript: text, date: _date, initialItems: items),
      );
    } catch (_) {
      _message('语音识别失败，请检查网络和语音接口');
    } finally {
      if (mounted) setState(() => _phase = _Phase.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final idle = _phase == _Phase.idle;
    final ring = widget.ringOpen;
    final text = switch (_phase) {
      _Phase.idle => ring ? '取消' : '添加作业',
      _Phase.opening => '打开麦克风',
      _Phase.recording => '松开识别',
      _Phase.recognizing => '识别中…',
    };
    final isChristmas = t.isChristmas;
    return Listener(
      onPointerCancel: (_) => _cancel(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPressStart: ring ? null : (_) => unawaited(_begin()),
        onLongPressEnd: ring ? null : (_) => unawaited(_end()),
        onLongPressCancel: ring
            ? null
            : () {
                if (_held) _cancel();
              },
        child: isChristmas
            ? ComicChristmasSurface(
                backgroundColor: ring
                    ? ChristmasComicPalette.snowCream
                    : _phase == _Phase.recording
                    ? ChristmasComicPalette.hollyGreen
                    : ChristmasComicPalette.crimson,
                gradientColors: ring
                    ? null
                    : _phase == _Phase.recording
                    ? const <Color>[Color(0xFF337C55), Color(0xFF215A3B)]
                    : const <Color>[Color(0xFFD9443F), Color(0xFFB52622)],
                borderColor: ring
                    ? ChristmasComicPalette.warmBorder
                    : ChristmasComicPalette.goldBorder,
                borderRadius: 999,
                borderWidth: 1.5,
                shadowOffset: const Offset(0, 5),
                shadowColor: ring
                    ? ChristmasComicPalette.warmShadow
                    : ChristmasComicPalette.crimsonDark,
                showSnowCap: !ring,
                showCandyRibbon: !ring,
                showHolly: !ring,
                showGloss: true,
                onTap: idle ? widget.onTap : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      idle
                          ? (ring ? Icons.close_rounded : Icons.add_rounded)
                          : Icons.mic_rounded,
                      size: 23,
                      color: ring ? ChristmasComicPalette.ink : Colors.white,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: ring ? ChristmasComicPalette.ink : Colors.white,
                      ),
                    ),
                  ],
                ),
              )
            : Material(
                color: ring
                    ? t.surfaceContainerHighest
                    : _phase == _Phase.recording
                    ? t.error
                    : t.primary,
                elevation: ring ? 0 : 1,
                shadowColor: t.outlineVariant,
                shape: StadiumBorder(
                  side: ring
                      ? BorderSide(color: t.outlineVariant)
                      : BorderSide.none,
                ),
                child: InkWell(
                  onTap: idle ? widget.onTap : null,
                  customBorder: const StadiumBorder(),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        idle
                            ? (ring ? Icons.close_rounded : Icons.add_rounded)
                            : Icons.mic_rounded,
                        size: 23,
                        color: ring ? t.onSurface : t.onPrimary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: ring ? t.onSurface : t.onPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
