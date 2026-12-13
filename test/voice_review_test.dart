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
import 'package:zuoyetie/presentation/widgets/dock/voice_add_button.dart';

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
  int started = 0, stopped = 0;
  @override
  Future<bool> startSingleShot() async {
    started++;
    return true;
  }

  @override
  Future<Uint8List?> stopSingleShotWav() async {
    stopped++;
    return Uint8List(1024);
  }
}

class _Ai extends TieCloudAiRepository {
  String? parsed;
  int requests = 0;
  @override
  Future<String> transcribeWav(
    AiConfig config,
    Uint8List wavBytes, {
    String filename = 'recording.wav',
    Duration timeout = const Duration(seconds: 90),
  }) async {
    requests++;
    return '数学练习册第十页';
  }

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
    'hold records in place, release allows editing and needs confirmation before saving',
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
                  return SizedBox(
                    width: 152,
                    height: 68,
                    child: VoiceAddButton(
                      ringOpen: false,
                      onTap: () {},
                      openSettings: () {},
                      capture: audio,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.text('添加作业')),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(audio.started, 1);
      expect(audio.stopped, 0);
      expect(find.text('松开识别'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(ai.parsed, isNull);
      expect(ai.requests, 0);
      await hold.up();
      await tester.pumpAndSettle();
      expect(audio.stopped, 1);
      expect(ai.requests, 1);
      expect(find.text('核对识别结果'), findsOneWidget);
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
      final cancelled = await tester.startGesture(
        tester.getCenter(find.text('添加作业')),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(audio.started, 2);
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(audio.stopped, 2);
      expect(ai.requests, 1);
      expect(find.text('核对识别结果'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
