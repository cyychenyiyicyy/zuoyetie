import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'vad_dsp_processor.dart';

/// Cross-platform microphone capture wrapper over `record` (PulseAudio/PipeWire on
/// Linux, WASAPI on Windows), supporting both single-shot voice input and
/// continuous 16 kHz VAD streaming for AI Lab.
class AudioCaptureService {
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _streamSub;
  VadDspProcessor? _vad;
  BytesBuilder? _singleShotBuffer;

  AudioRecorder _ensureRecorder() => _recorder ??= AudioRecorder();

  Future<bool> hasPermission() async {
    try {
      return await _ensureRecorder().hasPermission();
    } catch (_) {
      return false;
    }
  }

  /// Starts continuous 16 kHz mono PCM16 streaming into [VadDspProcessor].
  Future<bool> startContinuousVad({
    required void Function(VadSegmentEvent event) onSegmentReady,
    required void Function(double level) onLevelChanged,
    required void Function(bool speaking) onSpeakingChanged,
    required void Function(Object error) onStreamError,
  }) async {
    await stop();
    if (!await hasPermission()) return false;

    _vad = VadDspProcessor(
      inputSampleRate: 16000,
      onSegmentReady: onSegmentReady,
      onLevelChanged: onLevelChanged,
      onSpeakingChanged: onSpeakingChanged,
    );

    try {
      final stream = await _ensureRecorder().startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
          autoGain: true,
        ),
      );
      _streamSub = stream.listen(
        (Uint8List chunk) => _vad?.processPcm16Bytes(chunk),
        onError: onStreamError,
      );
      return true;
    } catch (e) {
      onStreamError(e);
      return false;
    }
  }

  /// Starts a single-shot manual recording (for VoiceTextField & AI Add).
  Future<bool> startSingleShot({void Function()? onSpeechEnd}) async {
    await stop();
    if (!await hasPermission()) return false;
    _singleShotBuffer = BytesBuilder(copy: false);
    final detector = onSpeechEnd == null
        ? null
        : VadDspProcessor(onSegmentReady: (_) => onSpeechEnd());
    try {
      final stream = await _ensureRecorder().startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
          autoGain: true,
        ),
      );
      _streamSub = stream.listen((Uint8List chunk) {
        _singleShotBuffer?.add(chunk);
        detector?.processPcm16Bytes(chunk);
      }, onError: (Object error) => onSpeechEnd?.call());
      return true;
    } catch (_) {
      _singleShotBuffer = null;
      return false;
    }
  }

  Future<Uint8List?> stopSingleShotWav() async {
    await _streamSub?.cancel();
    _streamSub = null;
    try {
      if (_recorder != null) {
        await _recorder!.stop();
      }
    } catch (_) {
      // ignore
    }
    final pcm = _singleShotBuffer?.takeBytes();
    _singleShotBuffer = null;
    if (pcm == null || pcm.isEmpty) return null;
    return VadDspProcessor.wrapPcm16ToWav(pcm, sampleRate: 16000);
  }

  Future<void> stop({bool flushVad = false}) async {
    if (flushVad) _vad?.flush();
    await _streamSub?.cancel();
    _streamSub = null;
    _vad = null;
    _singleShotBuffer = null;
    try {
      if (_recorder != null && await _recorder!.isRecording()) {
        await _recorder!.stop();
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> dispose() async {
    await stop();
    if (_recorder != null) {
      await _recorder!.dispose();
      _recorder = null;
    }
  }
}
