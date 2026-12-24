import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/date_utils.dart';
import '../../core/utils/id_generator.dart';
import '../../data/audio/audio_capture_service.dart';
import '../../data/audio/vad_dsp_processor.dart';
import '../../data/repositories/tiecloud_ai_repository.dart';
import '../../domain/entities/ai_lab_models.dart';
import '../../domain/repositories/ai_service_repository.dart';
import 'homework_controller.dart';

class AiLabState {
  const AiLabState({
    this.phase = AiLabPhase.off,
    this.level = 0.0,
    this.transcribedCount = 0,
    this.addedTotalCount = 0,
    this.liveTranscript = '',
    this.livePartCount = 0,
    this.nextFlushEtaSec,
    this.prefs = const AiLabPrefs(),
    this.batches = const <AiLabBatchRecord>[],
    this.history = const <AiLabHistoryRow>[],
    this.events = const <AiLabEventRow>[],
    this.lastError = '',
  });

  final AiLabPhase phase;
  final double level;
  final int transcribedCount;
  final int addedTotalCount;
  final String liveTranscript;
  final int livePartCount;
  final int? nextFlushEtaSec;
  final AiLabPrefs prefs;
  final List<AiLabBatchRecord> batches;
  final List<AiLabHistoryRow> history;
  final List<AiLabEventRow> events;
  final String lastError;

  bool get isRunning =>
      phase != AiLabPhase.off &&
      phase != AiLabPhase.stopped &&
      phase != AiLabPhase.error;

  AiLabState copyWith({
    AiLabPhase? phase,
    double? level,
    int? transcribedCount,
    int? addedTotalCount,
    String? liveTranscript,
    int? livePartCount,
    int? nextFlushEtaSec,
    bool clearEta = false,
    AiLabPrefs? prefs,
    List<AiLabBatchRecord>? batches,
    List<AiLabHistoryRow>? history,
    List<AiLabEventRow>? events,
    String? lastError,
  }) {
    return AiLabState(
      phase: phase ?? this.phase,
      level: level ?? this.level,
      transcribedCount: transcribedCount ?? this.transcribedCount,
      addedTotalCount: addedTotalCount ?? this.addedTotalCount,
      liveTranscript: liveTranscript ?? this.liveTranscript,
      livePartCount: livePartCount ?? this.livePartCount,
      nextFlushEtaSec:
          clearEta ? null : (nextFlushEtaSec ?? this.nextFlushEtaSec),
      prefs: prefs ?? this.prefs,
      batches: batches ?? this.batches,
      history: history ?? this.history,
      events: events ?? this.events,
      lastError: lastError ?? this.lastError,
    );
  }
}

final aiLabControllerProvider =
    NotifierProvider<AiLabController, AiLabState>(AiLabController.new);

/// 24/7 classroom AI listening state machine migrated verbatim from `src/ai-lab.js`.
class AiLabController extends Notifier<AiLabState> {
  static final RegExp _hwHintRe = RegExp(
    r'作业|周周练|练习册|导学案|学案|试卷|卷子|背诵|默写|抄写|听写|预习|复习|订正|改错|作文|周记|日记|大本|小本|同步|课时|第.{0,5}[页题课节章单元]|P\d+|p\d+|早读|晚自习|明[天日].{0,4}交|下[节周].{0,4}交|回去[做写背]|回家[做写背]|布置',
  );

  static const Duration _fastFlushDelay = Duration(seconds: 45);
  static const Duration _fastMaxCap = Duration(seconds: 90);
  static const Duration _idleFlushDelay = Duration(minutes: 3);
  static const Duration _batchHardCap = Duration(minutes: 18);
  static const Duration _contextTtl = Duration(minutes: 15);
  static const int _batchMaxChars = 36000;
  static const int _batchMaxParts = 60;
  static const int _queueLimit = 16;

  final AudioCaptureService _capture = AudioCaptureService();
  final Queue<VadSegmentEvent> _audioQueue = Queue<VadSegmentEvent>();
  bool _processingAudio = false;
  bool _analyzingBatch = false;

  final List<String> _liveParts = <String>[];
  int _batchStartedAt = 0;
  int _firstHintAt = 0;
  String _prevBatchContext = '';
  int _prevBatchAt = 0;
  String _prevBatchDate = '';

  Timer? _flushTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;

  @override
  AiLabState build() {
    ref.onDispose(() {
      _flushTimer?.cancel();
      _reconnectTimer?.cancel();
      unawaited(_capture.dispose());
    });
    unawaited(_loadPersistedLog());
    return const AiLabState();
  }

  Future<File> _logFile() async {
    final dir = await ref.read(homeworkRepositoryProvider).getDataDirectoryPath();
    return File(p.join(dir, 'ai_lab_log.json'));
  }

  Future<void> _loadPersistedLog() async {
    try {
      final f = await _logFile();
      if (!await f.exists()) return;
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! Map) return;
      final prefs = AiLabPrefs.fromJson(decoded['prefs']);
      final batches = (decoded['batches'] is List
              ? decoded['batches'] as List<dynamic>
              : const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(AiLabBatchRecord.fromJson)
          .take(36)
          .toList();
      final history = (decoded['history'] is List
              ? decoded['history'] as List<dynamic>
              : const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(AiLabHistoryRow.fromJson)
          .take(30)
          .toList();
      final events = (decoded['events'] is List
              ? decoded['events'] as List<dynamic>
              : const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(AiLabEventRow.fromJson)
          .take(25)
          .toList();
      state = state.copyWith(
        prefs: prefs,
        batches: batches,
        history: history,
        events: events,
      );
      if (prefs.autoStart) {
        final db = ref.read(homeworkControllerProvider).db;
        final allowed =
            !db.control.isActive || db.control.effectivePolicy.allowAiLab;
        if (allowed && db.isAiReady('asr') && db.isAiReady('llm')) {
          unawaited(start());
        }
      }
    } catch (_) {
      // ignore corrupted log
    }
  }

  Future<void> _savePersistedLog() async {
    try {
      final f = await _logFile();
      final data = <String, dynamic>{
        'prefs': state.prefs.toJson(),
        'batches': state.batches.take(36).map((e) => e.toJson()).toList(),
        'history': state.history.take(30).map((e) => e.toJson()).toList(),
        'events': state.events.take(25).map((e) => e.toJson()).toList(),
      };
      await f.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // best effort
    }
  }

  void _logEvent(String level, String message) {
    final next = <AiLabEventRow>[
      AiLabEventRow(
        at: DateTime.now().millisecondsSinceEpoch,
        level: level,
        message: message,
      ),
      ...state.events,
    ].take(25).toList();
    state = state.copyWith(events: next);
    unawaited(_savePersistedLog());
  }

  Future<void> setAutoStart(bool autoStart) async {
    state = state.copyWith(prefs: AiLabPrefs(autoStart: autoStart));
    await _savePersistedLog();
  }

  Future<void> start() async {
    final db = ref.read(homeworkControllerProvider).db;
    if (db.control.isActive && !db.control.effectivePolicy.allowAiLab) {
      state = state.copyWith(
        phase: AiLabPhase.error,
        lastError: '学校集控策略已禁用全天课堂 AI 识别',
      );
      _logEvent('error', state.lastError);
      return;
    }
    if (!db.isAiReady('asr') || !db.isAiReady('llm')) {
      state = state.copyWith(
        phase: AiLabPhase.error,
        lastError: db.control.isActive
            ? '集控服务器尚未启用完整的语音与大模型 AI 服务'
            : '请先在「设置 → AI 助手」配置模型/语音接口或自部署云端服务',
      );
      _logEvent('error', state.lastError);
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectAttempt = 0;
    state = state.copyWith(phase: AiLabPhase.starting, lastError: '');
    _logEvent('info', '正在启动 16kHz VAD 课堂监听');

    final ok = await _capture.startContinuousVad(
      onSegmentReady: _onAudioSegment,
      onLevelChanged: (lvl) => state = state.copyWith(level: lvl),
      onSpeakingChanged: (speaking) {
        if (!state.isRunning) return;
        if (state.phase == AiLabPhase.listening ||
            state.phase == AiLabPhase.recording ||
            state.phase == AiLabPhase.collecting) {
          state = state.copyWith(
            phase: speaking
                ? AiLabPhase.recording
                : (_liveParts.isEmpty
                    ? AiLabPhase.listening
                    : AiLabPhase.collecting),
          );
        }
      },
      onStreamError: (err) => _scheduleReconnect('音频流中断：$err'),
    );

    if (!ok) {
      _scheduleReconnect('无法打开系统麦克风');
      return;
    }

    state = state.copyWith(phase: AiLabPhase.listening);
    _logEvent('info', '课堂监听已启动');
  }

  Future<void> stop() async {
    _flushTimer?.cancel();
    _reconnectTimer?.cancel();
    await _capture.stop(flushVad: true);
    if (_liveParts.isNotEmpty) {
      unawaited(flushNow());
    }
    state = state.copyWith(
      phase: AiLabPhase.stopped,
      level: 0.0,
      clearEta: true,
    );
    _logEvent('info', '课堂监听已手动停止');
  }

  void _scheduleReconnect(String reason) {
    const backoffsSec = <int>[3, 6, 12, 20, 30];
    final waitSec = backoffsSec[_reconnectAttempt.clamp(0, backoffsSec.length - 1)];
    _reconnectAttempt++;
    state = state.copyWith(
      phase: AiLabPhase.reconnecting,
      lastError: reason,
      level: 0.0,
    );
    _logEvent('warn', '$reason，${waitSec}s 后重连');
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: waitSec), () {
      unawaited(start());
    });
  }

  void _onAudioSegment(VadSegmentEvent event) {
    if (_audioQueue.length >= _queueLimit) {
      _audioQueue.removeFirst();
      _logEvent('warn', '音频队列已满，丢弃最旧一段');
    }
    _audioQueue.add(event);
    unawaited(_drainAudioQueue());
  }

  Future<void> _drainAudioQueue() async {
    if (_processingAudio) return;
    _processingAudio = true;
    try {
      while (_audioQueue.isNotEmpty) {
        final seg = _audioQueue.removeFirst();
        await _transcribeSegment(seg);
      }
    } finally {
      _processingAudio = false;
    }
  }

  Future<void> _transcribeSegment(VadSegmentEvent seg) async {
    final aiCfg = ref.read(homeworkControllerProvider).db.ai;
    final repo = ref.read(aiServiceRepositoryProvider);
    state = state.copyWith(phase: AiLabPhase.transcribing);

    const retryDelays = <Duration>[Duration(seconds: 2), Duration(seconds: 5)];
    String? text;
    Object? lastErr;

    for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
      try {
        text = await repo.transcribeWav(
          aiCfg,
          seg.wavBytes,
          filename: 'classroom.wav',
          timeout: const Duration(seconds: 180),
        );
        break;
      } catch (e) {
        lastErr = e;
        if (attempt < retryDelays.length) {
          await Future<void>.delayed(retryDelays[attempt]);
        }
      }
    }

    if (text == null) {
      _logEvent('error', 'ASR 转写失败：$lastErr');
      if (state.isRunning) {
        state = state.copyWith(phase: AiLabPhase.listening);
      }
      return;
    }

    final clean = text.trim();
    if (clean.isEmpty || TieCloudAiRepository.isNoiseTranscript(clean)) {
      if (state.isRunning) {
        state = state.copyWith(
          phase: _liveParts.isEmpty
              ? AiLabPhase.listening
              : AiLabPhase.collecting,
        );
      }
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_liveParts.isEmpty) {
      _batchStartedAt = nowMs;
      _firstHintAt = 0;
    }
    _liveParts.add(clean);
    final joined = _liveParts.join('\n');

    state = state.copyWith(
      phase: AiLabPhase.collecting,
      transcribedCount: state.transcribedCount + 1,
      liveTranscript: joined,
      livePartCount: _liveParts.length,
    );

    final hasHint = _hwHintRe.hasMatch(clean);
    if (hasHint && _firstHintAt == 0) {
      _firstHintAt = nowMs;
    }

    // Check hard caps first (18m / 36k chars / 60 parts)
    final elapsedMs = nowMs - _batchStartedAt;
    if (elapsedMs >= _batchHardCap.inMilliseconds ||
        joined.length >= _batchMaxChars ||
        _liveParts.length >= _batchMaxParts) {
      unawaited(flushNow());
      return;
    }

    // Schedule fast flush (45s, capped at 90s from first hint) or idle flush (3m)
    _flushTimer?.cancel();
    Duration delay;
    if (_firstHintAt > 0) {
      final sinceFirstHint = nowMs - _firstHintAt;
      final remainingCap = _fastMaxCap.inMilliseconds - sinceFirstHint;
      delay = remainingCap <= 1000
          ? const Duration(seconds: 1)
          : Duration(
              milliseconds: remainingCap < _fastFlushDelay.inMilliseconds
                  ? remainingCap
                  : _fastFlushDelay.inMilliseconds,
            );
    } else {
      delay = _idleFlushDelay;
    }

    state = state.copyWith(nextFlushEtaSec: delay.inSeconds);
    _flushTimer = Timer(delay, () {
      unawaited(flushNow());
    });
  }

  Future<void> flushNow() async {
    if (_analyzingBatch || _liveParts.isEmpty) return;
    _analyzingBatch = true;
    _flushTimer?.cancel();

    final transcript = _liveParts.join('\n');
    final partCount = _liveParts.length;
    final startedAt = _batchStartedAt;
    _liveParts.clear();
    _batchStartedAt = 0;
    _firstHintAt = 0;

    state = state.copyWith(
      phase: AiLabPhase.analyzing,
      liveTranscript: '',
      livePartCount: 0,
      clearEta: true,
    );

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final today = ZuoyetieDateUtils.todayKey();
    final previousCtx = (_prevBatchDate == today &&
            nowMs - _prevBatchAt <= _contextTtl.inMilliseconds)
        ? (_prevBatchContext.length > 2400
            ? _prevBatchContext.substring(_prevBatchContext.length - 2400)
            : _prevBatchContext)
        : '';

    try {
      final hwState = ref.read(homeworkControllerProvider);
      final hwCtrl = ref.read(homeworkControllerProvider.notifier);
      final repo = ref.read(aiServiceRepositoryProvider);

      final existingSummary = <String, List<dynamic>>{
        for (final e in hwState.db.dayMap(today).entries)
          e.key: e.value
              .map((i) => <String>[e.key, i.book, i.detail, i.due])
              .toList(),
      };

      AiParseResult? parsed;
      Object? lastErr;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          parsed = await repo.parseAiLabBatch(
            config: hwState.db.ai,
            transcript: transcript,
            previousContext: previousCtx,
            existingBoardSummary: existingSummary,
          );
          break;
        } catch (e) {
          lastErr = e;
          if (attempt == 0) await Future<void>.delayed(const Duration(seconds: 4));
        }
      }

      if (parsed == null) {
        throw Exception(lastErr.toString());
      }

      _prevBatchContext = transcript;
      _prevBatchAt = nowMs;
      _prevBatchDate = today;

      var added = 0;
      final newHistoryRows = <AiLabHistoryRow>[];

      for (final item in parsed.items) {
        final currentItems =
            ref.read(homeworkControllerProvider).db.itemsFor(today, item.subjectId);
        final dup = currentItems
            .where((e) => e.book == item.book && e.detail == item.detail)
            .firstOrNull;
        if (dup != null) {
          // Backfill missing due/note only on existing ai-lab items
          if (dup.isFromAiLab &&
              ((dup.due.isEmpty && item.due.isNotEmpty) ||
                  (dup.note.isEmpty && item.note.isNotEmpty))) {
            await hwCtrl.updateHomework(
              subjectId: item.subjectId,
              dateKey: today,
              updated: dup.copyWith(
                due: dup.due.isEmpty ? item.due : dup.due,
                note: dup.note.isEmpty ? item.note : dup.note,
              ),
            );
          }
          continue;
        }

        await hwCtrl.addHomework(
          subjectId: item.subjectId,
          book: item.book,
          detail: item.detail,
          due: item.due,
          note: item.note,
          source: 'ai-lab',
          dateKey: today,
        );
        added++;
        newHistoryRows.add(AiLabHistoryRow(
          at: nowMs,
          subjectId: item.subjectId,
          book: item.book,
          detail: item.detail,
          due: item.due,
          evidence: item.evidence,
        ));
      }

      final record = AiLabBatchRecord(
        id: IdGenerator.next(),
        startedAt: startedAt,
        endedAt: nowMs,
        partCount: partCount,
        transcript: transcript,
        status: added > 0 ? 'added' : 'no-homework',
        rawModelOutput: parsed.rawOutput,
        addedCount: added,
      );

      state = state.copyWith(
        phase: added > 0 ? AiLabPhase.added : AiLabPhase.noHomework,
        addedTotalCount: state.addedTotalCount + added,
        batches: <AiLabBatchRecord>[record, ...state.batches].take(36).toList(),
        history: <AiLabHistoryRow>[...newHistoryRows, ...state.history]
            .take(30)
            .toList(),
      );
      _logEvent(
        'info',
        added > 0 ? '分析完成：自动入板 $added 条作业' : '分析完成：本段无明确课后作业',
      );
    } catch (e) {
      final record = AiLabBatchRecord(
        id: IdGenerator.next(),
        startedAt: startedAt,
        endedAt: nowMs,
        partCount: partCount,
        transcript: transcript,
        status: 'error',
        error: e.toString(),
      );
      state = state.copyWith(
        phase: AiLabPhase.error,
        lastError: e.toString(),
        batches: <AiLabBatchRecord>[record, ...state.batches].take(36).toList(),
      );
      _logEvent('error', 'AI 分析失败：$e');
    } finally {
      _analyzingBatch = false;
      await _savePersistedLog();
    }
  }
}
