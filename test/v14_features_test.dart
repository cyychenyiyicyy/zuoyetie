import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/layout/board_lpt_balancer.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/data/repositories/tiecloud_ai_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/common/zuoyetie_snackbar.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/board/subject_card.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/app_update_card.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/homework_editor_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dock/window_title_bar.dart';

class _MemRepo implements HomeworkRepository {
  _MemRepo(this._db);
  HomeworkDb _db;

  @override
  Future<String> getDataDirectoryPath() async => Directory.systemTemp.path;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async {
    _db = db;
  }

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

void main() {
  group('AI Dual-Mode Multi-Provider & Fallback', () {
    test('parses multi-provider JSON, unified providers, and cloud fields', () {
      final cfg = AiConfig.fromJson(<String, dynamic>{
        'mode': 'providers',
        'speech': 1,
        'llmProviders': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'Primary DeepSeek',
            'baseUrl': 'https://api.deepseek.com/',
            'apiKey': 'sk-1',
            'model': 'deepseek-chat',
            'enabled': true,
          },
          <String, dynamic>{
            'name': 'Backup OpenAI',
            'base_url': 'https://api.openai.com/v1',
            'api_key': 'sk-2',
            'model': 'gpt-4o-mini',
            'enabled': true,
          },
        ],
        'providers': <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'asr',
            'name': 'Whisper',
            'url': 'https://api.openai.com/v1',
            'key': 'sk-asr',
            'model': 'whisper-1',
          },
        ],
        'cloudServerUrl': 'https://cloud.example.com/yitieapi/',
        'cloudAuthCode': 'AUTH-9988',
      });

      expect(cfg.isCloudMode, isFalse);
      expect(cfg.speechEnabled, isTrue);
      expect(cfg.llmProviders, hasLength(2));
      expect(cfg.llmProviders.first.normalizedBaseUrl, 'https://api.deepseek.com');
      expect(cfg.asrProviders, hasLength(1));
      expect(cfg.isReady('llm'), isTrue);
      expect(cfg.isReady('asr'), isTrue);
      expect(cfg.normalizedCloudServerUrl, 'https://cloud.example.com/yitieapi');
      expect(cfg.cloudAuthCode, 'AUTH-9988');

      final cloudCfg = cfg.copyWith(mode: 'cloud');
      expect(cloudCfg.isCloudMode, isTrue);
      expect(cloudCfg.isReady('llm'), isTrue);
      expect(cloudCfg.isReady('asr'), isTrue);
      expect(cloudCfg.effectiveCloudCredential, 'AUTH-9988');

      final db = HomeworkDb(ai: cfg);
      final safe = db.toSafeExportJson();
      expect(safe.containsKey('ai'), isFalse);
    });

    test('LLM automatically falls back to next provider when primary fails', () async {
      final visited = <String>[];
      final mockClient = MockClient((req) async {
        visited.add(req.url.toString());
        if (req.url.host == 'p1.example.com') {
          return http.Response('{"error":"overloaded"}', 503);
        }
        return http.Response(
          jsonEncode(<String, dynamic>{
            'choices': <Map<String, dynamic>>[
              <String, dynamic>{
                'finish_reason': 'stop',
                'message': <String, dynamic>{'content': 'OK'},
              },
            ],
          }),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final repo = TieCloudAiRepository(client: mockClient);
      const cfg = AiConfig(
        mode: 'providers',
        llmProviders: <AiProviderEntry>[
          AiProviderEntry(
            id: 'p1',
            name: '线路一',
            baseUrl: 'https://p1.example.com',
            apiKey: 'sk-1',
            model: 'm1',
          ),
          AiProviderEntry(
            id: 'p2',
            name: '线路二',
            baseUrl: 'https://p2.example.com/v1',
            apiKey: 'sk-2',
            model: 'm2',
          ),
        ],
      );

      final result = await repo.testLlmConnection(cfg);
      expect(visited, <String>[
        'https://p1.example.com/v1/chat/completions',
        'https://p2.example.com/v1/chat/completions',
      ]);
      expect(result, contains('线路二'));
      expect(result, contains('自动顺延'));
    });

    test('ASR automatically falls back to next provider and normalizes paths', () async {
      final visited = <String>[];
      final mockClient = MockClient((req) async {
        visited.add(req.url.toString());
        if (req.url.host == 'asr1.example.com') {
          return http.Response('rate limited', 429);
        }
        return http.Response(
          jsonEncode(<String, dynamic>{'text': '数学练习册十二页明天交'}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final repo = TieCloudAiRepository(client: mockClient);
      const cfg = AiConfig(
        mode: 'providers',
        asrProviders: <AiProviderEntry>[
          AiProviderEntry(
            id: 'a1',
            name: '主语音',
            baseUrl: 'https://asr1.example.com/v1',
            apiKey: 'sk-a1',
            model: 'whisper-1',
          ),
          AiProviderEntry(
            id: 'a2',
            name: '备语音',
            baseUrl: 'https://asr2.example.com',
            apiKey: 'sk-a2',
            model: 'asr-1.0',
            endpointPath: '/v1/speech_to_text',
          ),
        ],
      );

      final text = await repo.transcribeWav(cfg, Uint8List.fromList(<int>[1, 2, 3]));
      expect(visited, <String>[
        'https://asr1.example.com/v1/audio/transcriptions',
        'https://asr2.example.com/v1/speech_to_text',
      ]);
      expect(text, '数学练习册十二页明天交');
    });

    test('self-hosted cloud server activation uses user-provided serverUrl', () async {
      Uri? hitUri;
      final mockClient = MockClient((req) async {
        hitUri = req.url;
        return http.Response(
          jsonEncode(<String, dynamic>{'token': 'cloud-jwt-token'}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });
      final repo = TieCloudAiRepository(client: mockClient);
      final token = await repo.activateCloudServer(
        serverUrl: 'https://my-school.example.com/yitieapi/',
        authCode: '123456',
      );
      expect(hitUri.toString(), 'https://my-school.example.com/yitieapi/v1/activate');
      expect(token, 'cloud-jwt-token');
    });
  });

  group('Sparse Board Layout Optimization', () {
    test('bounds single and double card widths and enables sparse boost', () {
      const oneItem = <HomeworkItem>[
        HomeworkItem(id: '1', book: '导学案', detail: 'P10', ts: 1),
      ];

      final single = BoardLptBalancer.balance(
        dayMap: const <String, List<HomeworkItem>>{'math': oneItem},
        subjectOrder: kSubjects.map((s) => s.id).toList(),
        viewportWidth: 1920,
        availableHeight: 960,
        baseFontPx: 18,
      );
      expect(single.columns, hasLength(1));
      expect(single.maxContentWidth, lessThanOrEqualTo(960));
      expect(single.isSparse, isTrue);
      expect(single.sparseBoost, greaterThan(1.0));

      final doubleBoard = BoardLptBalancer.balance(
        dayMap: const <String, List<HomeworkItem>>{
          'math': oneItem,
          'chinese': oneItem,
        },
        subjectOrder: kSubjects.map((s) => s.id).toList(),
        viewportWidth: 1920,
        availableHeight: 960,
        baseFontPx: 18,
      );
      expect(doubleBoard.columns, hasLength(2));
      expect(doubleBoard.maxContentWidth, lessThanOrEqualTo(1480));
      expect(doubleBoard.isSparse, isTrue);
      expect(doubleBoard.sparseBoost, greaterThan(1.0));
    });

    testWidgets('cards stretch to fill full board height cleanly even with a single subject', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = ZuoyetieDateUtils.todayKey();
      final db = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          today: const <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[
              HomeworkItem(id: 'm1', book: '同步学与练', detail: 'P12-13', due: '明天交', ts: 1),
            ],
          },
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: HomeworkBoard(
              db: db,
              activeDate: today,
              previewScale: 1.0,
              onOpenSubject: (_) {},
              onOpenRingPicker: () {},
              onCopyYesterday: () {},
              onOpenOverview: () {},
              onHideAiOrder: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final frameRect = tester.getRect(find.byKey(const ValueKey('board-content-frame')));
      expect(frameRect.width, lessThanOrEqualTo(961));
      expect(frameRect.height, greaterThan(700));
      final cardRect = tester.getRect(find.byType(SubjectCard));
      expect(cardRect.height, greaterThan(700));
    });
  });

  group('Custom Frameless Window Title Bar', () {
    testWidgets('renders top-right minimize, maximize, and close buttons and dispatches callbacks', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var minimized = false;
      var maximized = false;
      var closed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: WindowTitleBar(
              isMaximized: false,
              isFullScreen: false,
              onStartDrag: () {},
              onMinimize: () => minimized = true,
              onToggleMaximize: () => maximized = true,
              onClose: () => closed = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final minBtn = find.byKey(const ValueKey('window-minimize-btn'));
      final maxBtn = find.byKey(const ValueKey('window-maximize-btn'));
      final closeBtn = find.byKey(const ValueKey('window-close-btn'));
      expect(minBtn, findsOneWidget);
      expect(maxBtn, findsOneWidget);
      expect(closeBtn, findsOneWidget);

      // Verify positioned in the top-right corner
      expect(tester.getRect(closeBtn).right, greaterThan(1200));
      expect(tester.getRect(minBtn).right, lessThan(tester.getRect(closeBtn).left));

      await tester.tap(minBtn);
      await tester.tap(maxBtn);
      await tester.tap(closeBtn);
      expect(minimized, isTrue);
      expect(maximized, isTrue);
      expect(closed, isTrue);
    });
  });

  group('Built-in Updater Settings Persistence', () {
    testWidgets('preview channel and mirror switches persist in HomeworkDb', (
      tester,
    ) async {
      final repo = _MemRepo(HomeworkDb.blank());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: const Scaffold(
              body: SingleChildScrollView(child: AppUpdateCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(repo._db.update.checkPreview, isFalse);
      expect(repo._db.update.useMirror, isTrue);

      await tester.tap(find.byKey(const ValueKey('update-preview-switch')));
      await tester.pumpAndSettle();
      expect(repo._db.update.checkPreview, isTrue);

      await tester.tap(find.byKey(const ValueKey('update-mirror-switch')));
      await tester.pumpAndSettle();
      expect(repo._db.update.useMirror, isFalse);
    });
  });

  group('Main-Page Custom Homework & Adaptive SnackBar', () {
    testWidgets('custom homework entry is directly visible on Step 1 without ellipsis menu', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _MemRepo(HomeworkDb.blank());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: HomeworkEditorDialog(
                subjectId: 'math',
                onBackToRing: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final customEntry = find.byKey(const ValueKey('custom-homework-entry'));
      expect(customEntry, findsOneWidget);
      expect(find.text('自定义填写作业'), findsOneWidget);

      await tester.tap(customEntry);
      await tester.pumpAndSettle();
      expect(find.text('自定义作业'), findsOneWidget);
    });

    testWidgets('adaptive snackbar pill wraps content instead of spanning full screen width', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  onPressed: () => showZuoyetieSnackBar(
                    ctx,
                    '已添加数学作业',
                    actionLabel: '撤销',
                    onAction: () {},
                  ),
                  child: const Text('触发提示'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('触发提示'));
      await tester.pumpAndSettle();

      final pill = find.byKey(const ValueKey('adaptive-snackbar-pill'));
      expect(pill, findsOneWidget);
      final pillWidth = tester.getSize(pill).width;
      expect(pillWidth, greaterThan(120));
      expect(pillWidth, lessThan(420));
    });
  });
}
