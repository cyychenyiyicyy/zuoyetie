import 'dart:math' as math;
import 'dart:typed_data';

class VadSegmentEvent {
  const VadSegmentEvent({
    required this.wavBytes,
    required this.durationSec,
  });

  final Uint8List wavBytes;
  final double durationSec;
}

/// Exact 1:1 Dart port of yitie's `src/ai-lab-capture.js` AudioWorklet DSP:
/// - 1st-order 80 Hz high-pass filter at native sample rate
/// - Adaptive noise floor & voiced threshold
/// - Boxcar-averaging downsampler to 16 kHz
/// - 0.8s circular pre-roll ring buffer
/// - 120ms speech trigger, 300ms minimum voiced duration
/// - 12s soft segment / 0.75s pause / 1.4s normal pause / 22s hard cap + 0.8s overlap
/// - 44-byte RIFF/WAVE 16-bit signed LE mono encoder
class VadDspProcessor {
  VadDspProcessor({
    this.inputSampleRate = 16000,
    this.onSegmentReady,
    this.onLevelChanged,
    this.onSpeakingChanged,
  })  : targetSampleRate = inputSampleRate > 16000 ? 16000 : inputSampleRate,
        _hpfAlpha = (1.0 / (1.0 + (2.0 * math.pi * 80.0) / inputSampleRate))
            .clamp(0.9, 0.995) {
    _resampleStep = inputSampleRate / targetSampleRate;
    _preRollLimit = (targetSampleRate * 0.8).ceil();
    _triggerVoiceLimit = (targetSampleRate * 0.12).ceil();
    _minVoiceLimit = (targetSampleRate * 0.30).ceil();
    _softSegmentLimit = (targetSampleRate * 12.0).ceil();
    _softPauseEndLimit = (targetSampleRate * 0.75).ceil();
    _pauseEndLimit = (targetSampleRate * 1.4).ceil();
    _maxSegmentLimit = (targetSampleRate * 22.0).ceil();
    _overlapLimit = (targetSampleRate * 0.8).ceil();

    _preRoll = Float32List(_preRollLimit);
    _segmentBuf = Float32List(_maxSegmentLimit + _preRollLimit + 1024);
  }

  final int inputSampleRate;
  final int targetSampleRate;
  final double _hpfAlpha;
  final void Function(VadSegmentEvent event)? onSegmentReady;
  final void Function(double level)? onLevelChanged;
  final void Function(bool speaking)? onSpeakingChanged;

  late final double _resampleStep;
  late final int _preRollLimit;
  late final int _triggerVoiceLimit;
  late final int _minVoiceLimit;
  late final int _softSegmentLimit;
  late final int _softPauseEndLimit;
  late final int _pauseEndLimit;
  late final int _maxSegmentLimit;
  late final int _overlapLimit;

  // HPF state
  double _prevX = 0.0;
  double _prevY = 0.0;

  // Noise floor & level meter state
  double _noiseFloor = 0.003;
  double _peakRms = 0.0;
  double _lastSentLevel = -1.0;
  int _frameCounter = 0;

  // Resampler accumulator
  double _resampleAcc = 0.0;
  double _resampleSum = 0.0;
  int _resampleCount = 0;

  // Pre-roll ring buffer
  late final Float32List _preRoll;
  int _preRollWrite = 0;
  int _preRollFilled = 0;

  // Segment capture state
  late final Float32List _segmentBuf;
  int _segOffset = 0;
  bool _inSpeech = false;
  int _consecVoice = 0;
  int _segVoicedSamples = 0;
  int _segSilenceSamples = 0;
  bool _isSpeakingUi = false;

  /// Feeds raw 16-bit signed little-endian mono PCM bytes from native microphone stream.
  void processPcm16Bytes(Uint8List bytes) {
    final sampleCount = bytes.length ~/ 2;
    if (sampleCount == 0) return;
    final bd = ByteData.sublistView(bytes);
    final floats = Float32List(sampleCount);
    for (var i = 0; i < sampleCount; i++) {
      floats[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
    }
    processFloatFrame(floats);
  }

  /// Processes normalized `[-1.0, 1.0]` float audio samples in 128-sample chunks.
  void processFloatFrame(Float32List samples) {
    const chunkSize = 128;
    for (var offset = 0; offset < samples.length; offset += chunkSize) {
      final end = math.min(offset + chunkSize, samples.length);
      _processChunk(samples, offset, end);
    }
  }

  void _processChunk(Float32List src, int start, int end) {
    final len = end - start;
    if (len <= 0) return;

    // 1. 80Hz 1st-order HPF + RMS energy
    var sumSq = 0.0;
    final filtered = Float32List(len);
    for (var i = 0; i < len; i++) {
      final x = src[start + i];
      final y = _hpfAlpha * (_prevY + x - _prevX);
      _prevX = x;
      _prevY = y;
      filtered[i] = y;
      sumSq += y * y;
    }

    final rms = math.sqrt(sumSq / len);
    final threshold = math.max(0.006, _noiseFloor * 2.4);
    final voiced = rms >= threshold;

    final floorRate = rms < _noiseFloor ? 0.015 : 0.0005;
    _noiseFloor = math.min(0.02, _noiseFloor + (rms - _noiseFloor) * floorRate);

    // 2. UI level meter (~100ms throttle, delta >= 0.04)
    _peakRms = math.max(rms, _peakRms * 0.85);
    _frameCounter++;
    final levelInterval = math.max(1, ((inputSampleRate / 128.0) * 0.1).round());
    if (_frameCounter % levelInterval == 0) {
      final level = math.min(1.0, math.sqrt(math.max(0.0, _peakRms - 0.002) * 14.0));
      if ((level - _lastSentLevel).abs() >= 0.04) {
        _lastSentLevel = level;
        onLevelChanged?.call(level);
      }
    }

    // 3. Boxcar downsampling to targetSampleRate (16kHz) + VAD state machine
    for (var i = 0; i < len; i++) {
      _resampleSum += filtered[i];
      _resampleCount++;
      _resampleAcc += 1.0;
      if (_resampleAcc >= _resampleStep) {
        final sample = (_resampleSum / _resampleCount).clamp(-1.0, 1.0);
        _resampleSum = 0.0;
        _resampleCount = 0;
        _resampleAcc -= _resampleStep;
        _pushDownsampledSample(sample, voiced);
      }
    }
  }

  void _pushDownsampledSample(double sample, bool voiced) {
    if (!_inSpeech) {
      _preRoll[_preRollWrite] = sample;
      _preRollWrite = (_preRollWrite + 1) % _preRollLimit;
      if (_preRollFilled < _preRollLimit) _preRollFilled++;

      if (voiced) {
        _consecVoice++;
        if (_consecVoice >= _triggerVoiceLimit) {
          _startSpeechFromPreRoll();
        }
      } else {
        _consecVoice = 0;
      }
      return;
    }

    // Inside active speech segment
    if (_segOffset < _segmentBuf.length) {
      _segmentBuf[_segOffset++] = sample;
    }

    if (voiced) {
      _segVoicedSamples++;
      _segSilenceSamples = 0;
    } else {
      _segSilenceSamples++;
    }

    final pauseLimit =
        _segOffset >= _softSegmentLimit ? _softPauseEndLimit : _pauseEndLimit;

    if (_segOffset >= _maxSegmentLimit) {
      _emitCurrentSegment(keepOverlap: true);
    } else if (_segSilenceSamples >= pauseLimit) {
      _emitCurrentSegment(keepOverlap: false);
    }
  }

  void _startSpeechFromPreRoll() {
    _inSpeech = true;
    _segOffset = 0;
    _segVoicedSamples = _consecVoice;
    _segSilenceSamples = 0;
    _consecVoice = 0;

    // Copy circular pre-roll in chronological order
    final startIdx =
        _preRollFilled < _preRollLimit ? 0 : _preRollWrite;
    for (var i = 0; i < _preRollFilled; i++) {
      _segmentBuf[_segOffset++] = _preRoll[(startIdx + i) % _preRollLimit];
    }
    _preRollWrite = 0;
    _preRollFilled = 0;

    if (!_isSpeakingUi) {
      _isSpeakingUi = true;
      onSpeakingChanged?.call(true);
    }
  }

  void _emitCurrentSegment({required bool keepOverlap}) {
    final total = _segOffset;
    final voicedTotal = _segVoicedSamples;

    if (voicedTotal >= _minVoiceLimit && total > 0) {
      final clip = Float32List.sublistView(_segmentBuf, 0, total);
      final wav = encodeFloat32ToWav(clip, sampleRate: targetSampleRate);
      onSegmentReady?.call(VadSegmentEvent(
        wavBytes: wav,
        durationSec: total / targetSampleRate,
      ));
    }

    if (keepOverlap && total > _overlapLimit) {
      final overlapStart = total - _overlapLimit;
      for (var i = 0; i < _overlapLimit; i++) {
        _segmentBuf[i] = _segmentBuf[overlapStart + i];
      }
      _segOffset = _overlapLimit;
      _segVoicedSamples = 0;
      _segSilenceSamples = 0;
    } else {
      _inSpeech = false;
      _segOffset = 0;
      _segVoicedSamples = 0;
      _segSilenceSamples = 0;
      if (_isSpeakingUi) {
        _isSpeakingUi = false;
        onSpeakingChanged?.call(false);
      }
    }
  }

  /// Flushes any active buffered speech segment immediately (e.g. on stop).
  void flush() {
    if (_inSpeech && _segOffset > 0) {
      _emitCurrentSegment(keepOverlap: false);
    }
  }

  void reset() {
    _prevX = 0;
    _prevY = 0;
    _noiseFloor = 0.003;
    _peakRms = 0;
    _lastSentLevel = -1;
    _preRollWrite = 0;
    _preRollFilled = 0;
    _segOffset = 0;
    _inSpeech = false;
    _consecVoice = 0;
    _segVoicedSamples = 0;
    _segSilenceSamples = 0;
    if (_isSpeakingUi) {
      _isSpeakingUi = false;
      onSpeakingChanged?.call(false);
    }
  }

  /// Encodes normalized mono Float32 samples into a 44-byte RIFF/WAVE 16-bit PCM buffer.
  static Uint8List encodeFloat32ToWav(
    Float32List samples, {
    int sampleRate = 16000,
  }) {
    final dataLength = samples.length * 2;
    final buffer = Uint8List(44 + dataLength);
    final bd = ByteData.sublistView(buffer);

    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        buffer[offset + i] = s.codeUnitAt(i);
      }
    }

    writeAscii(0, 'RIFF');
    bd.setUint32(4, 36 + dataLength, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    bd.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    bd.setUint16(20, 1, Endian.little); // audioFormat = 1 (PCM)
    bd.setUint16(22, 1, Endian.little); // numChannels = 1 (mono)
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, sampleRate * 2, Endian.little); // byteRate
    bd.setUint16(32, 2, Endian.little); // blockAlign
    bd.setUint16(34, 16, Endian.little); // bitsPerSample
    writeAscii(36, 'data');
    bd.setUint32(40, dataLength, Endian.little);

    var byteOffset = 44;
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      final pcm = (clamped * 32767.0).round().clamp(-32768, 32767);
      bd.setInt16(byteOffset, pcm, Endian.little);
      byteOffset += 2;
    }
    return buffer;
  }

  /// Wraps raw 16-bit signed LE mono PCM bytes directly with a 44-byte WAV header.
  static Uint8List wrapPcm16ToWav(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
  }) {
    final buffer = Uint8List(44 + pcmBytes.length);
    final bd = ByteData.sublistView(buffer);
    void writeAscii(int offset, String s) {
      for (var i = 0; i < s.length; i++) {
        buffer[offset + i] = s.codeUnitAt(i);
      }
    }

    writeAscii(0, 'RIFF');
    bd.setUint32(4, 36 + pcmBytes.length, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    bd.setUint32(16, 16, Endian.little);
    bd.setUint16(20, 1, Endian.little);
    bd.setUint16(22, 1, Endian.little);
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, sampleRate * 2, Endian.little);
    bd.setUint16(32, 2, Endian.little);
    bd.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    bd.setUint32(40, pcmBytes.length, Endian.little);
    buffer.setRange(44, buffer.length, pcmBytes);
    return buffer;
  }
}
