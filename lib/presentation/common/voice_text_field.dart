import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/providers/homework_controller.dart';
import '../../core/theme/zuoyetie_tokens.dart';
import '../../data/audio/audio_capture_service.dart';
import 'zuoyetie_snackbar.dart';

/// TextField wrapper that automatically mounts a live microphone button when
/// `DB.ai.speech == 1 && ai.isReady('asr')`, preserving yitie's `mountVoiceButtons`.
class VoiceTextField extends ConsumerStatefulWidget {
  const VoiceTextField({
    super.key,
    required this.controller,
    this.labelText,
    this.hintText,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.enableVoice = true,
  });

  final TextEditingController controller;
  final String? labelText;
  final String? hintText;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final bool enableVoice;

  @override
  ConsumerState<VoiceTextField> createState() => _VoiceTextFieldState();
}

class _VoiceTextFieldState extends ConsumerState<VoiceTextField> {
  final AudioCaptureService _capture = AudioCaptureService();
  bool _recording = false;
  bool _transcribing = false;

  @override
  void dispose() {
    unawaited(_capture.dispose());
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    final aiCfg = ref.read(homeworkControllerProvider).db.ai;
    if (_transcribing) return;

    if (!_recording) {
      final ok = await _capture.startSingleShot();
      if (!ok && mounted) {
        showZuoyetieSnackBar(
          context,
          '无法打开麦克风，请检查系统录音权限与设备',
          isError: true,
        );
        return;
      }
      if (mounted) setState(() => _recording = true);
      return;
    }

    setState(() {
      _recording = false;
      _transcribing = true;
    });
    try {
      final wav = await _capture.stopSingleShotWav();
      if (wav == null || wav.length <= 44) {
        if (mounted) {
          showZuoyetieSnackBar(context, '未采集到有效语音');
        }
        return;
      }
      final text = await ref
          .read(aiServiceRepositoryProvider)
          .transcribeWav(aiCfg, wav);
      if (text.trim().isNotEmpty && mounted) {
        final merged = widget.controller.text.trim().isEmpty
            ? text.trim()
            : '${widget.controller.text.trim()} ${text.trim()}';
        widget.controller.text = merged;
        widget.controller.selection = TextSelection.fromPosition(
          TextPosition(offset: merged.length),
        );
        widget.onChanged?.call(merged);
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(context, '语音转写失败：$e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(homeworkControllerProvider).db;
    final showMic = widget.enableVoice &&
        (db.control.isActive
            ? db.control.effectivePolicy.allowVoiceAi && db.isAiReady('asr')
            : db.ai.speechEnabled && db.ai.isReady('asr'));
    final t = ZuoyetieTokens.of(context);

    return TextField(
      controller: widget.controller,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        labelText: widget.labelText,
        hintText: widget.hintText,
        counterText: '',
        suffixIcon: showMic
            ? IconButton(
                tooltip: _recording ? '停止并转写' : '语音输入',
                onPressed: _transcribing ? null : _toggleVoice,
                icon: _transcribing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _recording ? Icons.stop_circle_rounded : Icons.mic_rounded,
                        color: _recording ? t.error : t.primary,
                      ),
              )
            : null,
      ),
    );
  }
}
