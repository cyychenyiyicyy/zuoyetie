import 'dart:typed_data';

import '../entities/ai_lab_models.dart';
import '../entities/homework_db.dart';

class TieCloudHealth {
  const TieCloudHealth({
    required this.ok,
    required this.asrModel,
    required this.llmModel,
    this.llmProvider = '',
  });

  final bool ok;
  final String asrModel;
  final String llmModel;
  final String llmProvider;
}

class AiParseResult {
  const AiParseResult({
    required this.items,
    required this.rawOutput,
  });

  final List<AiParsedItem> items;
  final String rawOutput;
}

abstract class AiServiceRepository {
  Future<String> activateTieCloud(String sixDigitCode);
  Future<bool> verifyTieCloudActivation(String cloudToken);
  Future<TieCloudHealth> fetchTieCloudHealth();
  Future<String> testLlmConnection(AiConfig config);
  Future<String> transcribeWav(
    AiConfig config,
    Uint8List wavBytes, {
    String filename = 'recording.wav',
    Duration timeout = const Duration(seconds: 90),
  });
  Future<AiParseResult> parseManualHomework(
    AiConfig config,
    String transcript,
  );
  Future<AiParseResult> parseAiLabBatch({
    required AiConfig config,
    required String transcript,
    required String previousContext,
    required Map<String, List<dynamic>> existingBoardSummary,
  });
  Future<AiOrderCache?> generateDailyOrder({
    required AiConfig config,
    required HomeworkDb db,
    required String dateKey,
  });
}
