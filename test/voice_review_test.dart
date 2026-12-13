import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/data/audio/audio_capture_service.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/data/repositories/tiecloud_ai_repository.dart';
import 'package:zuoyetie/domain/entities/ai_lab_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/repositories/ai_service_repository.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/ai_add_dialog.dart';

class _Memory extends LocalHomeworkRepository {
  HomeworkDb db = const HomeworkDb(
    ai: AiConfig(
      mode: 'cloud',
      cloudServerUrl: 'https://example.org',
      cloudAuthCode: 'test',
    ),
  );
  @override
  Future<HomeworkDb> load() async => db;
  @override
  Future<void> save(HomeworkDb db) async {
    this.db = db;
  }
}

class _Audio extends AudioCaptureService {
  VoidCallback? finish;
  @override
  Future<bool> startSingleShot({VoidCallback? onSpeechEnd}) async {
    finish = onSpeechEnd;
    return true;
  }

  @override
  Future<Uint8List?> stopSingleShotWav() async => Uint8List(1024);
}

class _Ai extends TieCloudAiRepository {
  String? parsed;
  @override
  Future<String> transcribeWav(
    AiConfig config,
    Uint8List wavBytes, {
    String filename = 'recording.wav',
    Duration timeout = const Duration(seconds: 90),
  }) async => '数学练习册第十页';
  @override
  Future<AiParseResult> parseManualHomework(
    AiConfig config,
    String transcript,
  ) async {
    parsed = transcript;
    return const AiParseResult(
      items: [AiParsedItem(subjectId: 'math', book: '练习册', detail: 'P10')],
      rawOutput: '',
    );
  }
}

void main() {
  testWidgets(
    'speech end allows editing and needs confirmation before saving',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _Memory();
      final ai = _Ai();
      final audio = _Audio();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(repo),
            aiServiceRepositoryProvider.overrideWithValue(ai),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, child) {
                  if (!ref.watch(homeworkControllerProvider).loaded) {
                    return const SizedBox.shrink();
                  }
                  return TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => AiAddDialog(capture: audio),
                    ),
                    child: const Text('口述'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('口述'));
      await tester.pumpAndSettle();
      expect(find.text('停止录音'), findsOneWidget);
      audio.finish!();
      await tester.pumpAndSettle();
      expect(repo.db.days, isEmpty);
      final labels = tester
          .widgetList<Text>(find.byType(Text))
          .map((v) => v.data)
          .join(' / ');
      expect(ai.parsed, '数学练习册第十页', reason: labels);
      expect(find.byTooltip('核对作业'), findsOneWidget, reason: labels);
      await tester.tap(find.byTooltip('核对作业'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(1), 'P11');
      await tester.tap(find.text('应用'));
      await tester.pumpAndSettle();
      expect(repo.db.days, isEmpty);
      await tester.tap(find.text('确认添加 (1)'));
      await tester.pumpAndSettle();
      expect(repo.db.days.values.single['math']!.single.detail, 'P11');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
