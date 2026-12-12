/// Domain models for AI Lab (24/7 classroom listening) and AI Add parsing.
library;

enum AiLabPhase {
  off('off', '未开启'),
  starting('starting', '正在启动麦克风'),
  listening('listening', '正在监听课堂'),
  recording('recording', '检测到语音'),
  transcribing('transcribing', '语音转写中'),
  collecting('collecting', '累计课堂内容中'),
  analyzing('analyzing', 'AI 分析作业中'),
  added('added', '已自动入板'),
  noHomework('no-homework', '本段无明确作业'),
  reconnecting('reconnecting', '麦克风重连中'),
  stopped('stopped', '已停止'),
  error('error', '识别异常');

  const AiLabPhase(this.id, this.label);
  final String id;
  final String label;
}

class AiParsedItem {
  const AiParsedItem({
    required this.subjectId,
    required this.book,
    required this.detail,
    this.due = '',
    this.note = '',
    this.evidence = '',
  });

  final String subjectId;
  final String book;
  final String detail;
  final String due;
  final String note;
  final String evidence;

  AiParsedItem copyWith({
    String? subjectId,
    String? book,
    String? detail,
    String? due,
    String? note,
    String? evidence,
  }) {
    return AiParsedItem(
      subjectId: subjectId ?? this.subjectId,
      book: book ?? this.book,
      detail: detail ?? this.detail,
      due: due ?? this.due,
      note: note ?? this.note,
      evidence: evidence ?? this.evidence,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'subject': subjectId,
        'book': book,
        'detail': detail,
        'due': due,
        'note': note,
        'evidence': evidence,
      };
}

class AiLabBatchRecord {
  const AiLabBatchRecord({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.partCount,
    required this.transcript,
    required this.status,
    this.rawModelOutput = '',
    this.addedCount = 0,
    this.error = '',
  });

  final String id;
  final int startedAt;
  final int endedAt;
  final int partCount;
  final String transcript;
  final String status; // 'added' | 'no-homework' | 'error'
  final String rawModelOutput;
  final int addedCount;
  final String error;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'startedAt': startedAt,
        'endedAt': endedAt,
        'partCount': partCount,
        'transcript': transcript,
        'status': status,
        'rawModelOutput': rawModelOutput,
        'addedCount': addedCount,
        'error': error,
      };

  factory AiLabBatchRecord.fromJson(Map<String, dynamic> json) {
    return AiLabBatchRecord(
      id: (json['id'] ?? '').toString(),
      startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
      endedAt: (json['endedAt'] as num?)?.toInt() ?? 0,
      partCount: (json['partCount'] as num?)?.toInt() ?? 0,
      transcript: (json['transcript'] ?? '').toString(),
      status: (json['status'] ?? 'no-homework').toString(),
      rawModelOutput: (json['rawModelOutput'] ?? '').toString(),
      addedCount: (json['addedCount'] as num?)?.toInt() ?? 0,
      error: (json['error'] ?? '').toString(),
    );
  }
}

class AiLabHistoryRow {
  const AiLabHistoryRow({
    required this.at,
    required this.subjectId,
    required this.book,
    required this.detail,
    required this.due,
    required this.evidence,
  });

  final int at;
  final String subjectId;
  final String book;
  final String detail;
  final String due;
  final String evidence;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': at,
        'subjectId': subjectId,
        'book': book,
        'detail': detail,
        'due': due,
        'evidence': evidence,
      };

  factory AiLabHistoryRow.fromJson(Map<String, dynamic> json) {
    return AiLabHistoryRow(
      at: (json['at'] as num?)?.toInt() ?? 0,
      subjectId: (json['subjectId'] ?? '').toString(),
      book: (json['book'] ?? '').toString(),
      detail: (json['detail'] ?? '').toString(),
      due: (json['due'] ?? '').toString(),
      evidence: (json['evidence'] ?? '').toString(),
    );
  }
}

class AiLabEventRow {
  const AiLabEventRow({
    required this.at,
    required this.level,
    required this.message,
  });

  final int at;
  final String level; // 'info' | 'warn' | 'error'
  final String message;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'at': at,
        'level': level,
        'message': message,
      };

  factory AiLabEventRow.fromJson(Map<String, dynamic> json) {
    return AiLabEventRow(
      at: (json['at'] as num?)?.toInt() ?? 0,
      level: (json['level'] ?? 'info').toString(),
      message: (json['message'] ?? '').toString(),
    );
  }
}

class AiLabPrefs {
  const AiLabPrefs({this.autoStart = false});
  final bool autoStart;

  Map<String, dynamic> toJson() => <String, dynamic>{'autoStart': autoStart};

  factory AiLabPrefs.fromJson(dynamic raw) {
    if (raw is! Map) return const AiLabPrefs();
    return AiLabPrefs(autoStart: raw['autoStart'] == true);
  }
}
