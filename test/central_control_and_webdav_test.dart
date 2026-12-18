import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/repositories/server_cloud_sync_repository.dart';
import 'package:zuoyetie/data/repositories/signed_update_repository.dart';
import 'package:zuoyetie/data/repositories/tiecloud_ai_repository.dart';
import 'package:zuoyetie/data/repositories/webdav_sync_repository.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/entities/update_manifest.dart';
import 'package:zuoyetie/presentation/widgets/board/central_overlays.dart';
import 'package:zuoyetie/presentation/widgets/plugins/plugin_ui_renderer.dart';

class _MemPluginRepo extends PluginRepository {
  _MemPluginRepo() : super(pluginsDirProvider: () async => '/tmp/zyt-p-test');

  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async =>
      const <ZuoyetiePluginManifest>[];

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async {
    _state = state;
  }
}

void main() {
  group('Central Control models & join bundle parsing', () {
    test('parses ZYT1 bundle, zuoyetie:// deep link, and enrollment.json', () {
      final raw = jsonEncode(<String, dynamic>{
        's': 'https://cc.school.edu.cn/',
        'i': 'ZYT-INV-9988',
        'c': 'cls_1',
        'o': '星海实验中学',
      });
      final zyt1 = 'ZYT1:${base64UrlEncode(utf8.encode(raw)).replaceAll('=', '')}';
      final p1 = ParsedJoinBundle.tryParse(zyt1);
      expect(p1, isNotNull);
      expect(p1!.serverUrl, 'https://cc.school.edu.cn');
      expect(p1.inviteCode, 'ZYT-INV-9988');
      expect(p1.classId, 'cls_1');
      expect(p1.orgName, '星海实验中学');

      final p2 = ParsedJoinBundle.tryParse(
        'zuoyetie://enroll?server=http%3A%2F%2F10.0.0.5%3A8080&invite=CODE123&class=cls_2',
      );
      expect(p2, isNotNull);
      expect(p2!.serverUrl, 'http://10.0.0.5:8080');
      expect(p2.inviteCode, 'CODE123');
      expect(p2.classId, 'cls_2');

      final p3 = ParsedJoinBundle.tryParse(
        jsonEncode(<String, dynamic>{
          'serverUrl': 'https://board.campus.local',
          'inviteCode': 'AUTO-01',
          'classId': 'cls_3',
        }),
      );
      expect(p3, isNotNull);
      expect(p3!.inviteCode, 'AUTO-01');
      expect(ParsedJoinBundle.tryParse('not-a-bundle'), isNull);
    });

    test('HomeworkDb strips sync and central control credentials on safe export', () {
      const db = HomeworkDb(
        sync: SyncConfig(
          on: 1,
          mode: 'webdav',
          webdavUrl: 'https://dav.jianguoyun.com/dav',
          webdavUsername: 'teacher@school.edu',
          webdavPassword: 'secret-app-password',
          webdavPath: '/zuoyetie/class1.json',
        ),
        control: CentralControlConfig(
          enrolled: true,
          serverUrl: 'https://cc.school.edu',
          deviceId: 'dev_1',
          deviceToken: 'zt_dev_secret',
          orgName: '示范中学',
          classId: 'cls_1',
          className: '高一(1)班',
          aiStatus: CentralAiStatus(enabled: true, llmReady: true, asrReady: true),
        ),
      );

      expect(db.control.isActive, isTrue);
      expect(db.isEffectiveSyncActive, isTrue);
      expect(db.isAiReady('llm'), isTrue);
      expect(db.isAiReady('asr'), isTrue);

      final exported = db.toSafeExportJson();
      expect(exported.containsKey('sync'), isFalse);
      expect(exported.containsKey('control'), isFalse);

      final roundTrip = HomeworkDb.fromJson(db.toJson());
      expect(roundTrip.sync.mode, 'webdav');
      expect(roundTrip.sync.isWebDavMode, isTrue);
      expect(roundTrip.sync.webdavUsername, 'teacher@school.edu');
      expect(roundTrip.control.enrolled, isTrue);
      expect(roundTrip.control.orgName, '示范中学');
    });
  });

  group('WebDAV Cloud Sync & Central Control Takeover Routing', () {
    const date = '2026-12-18';
    const localItem = HomeworkItem(id: 'hw1', book: '练习册', detail: 'P10', ts: 1);
    const remoteItem = HomeworkItem(id: 'hw2', book: '试卷', detail: '第一套', ts: 2);

    test('WebDavSyncRepository tests PROPFIND, creates parent dir, and 3-way merges', () async {
      final methods = <String>[];
      String? savedBody;
      final repo = WebDavSyncRepository(
        client: MockClient((req) async {
          methods.add('${req.method} ${req.url.path}');
          expect(req.headers['Authorization'], startsWith('Basic '));
          if (req.method == 'PROPFIND') {
            return http.Response('', 207);
          }
          if (req.method == 'GET') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(
                  ServerCloudSyncRepository.payload(
                    const HomeworkDb(
                      days: <String, Map<String, List<HomeworkItem>>>{
                        date: <String, List<HomeworkItem>>{'math': <HomeworkItem>[remoteItem]},
                      },
                    ),
                  ),
                ),
              ),
              200,
            );
          }
          if (req.method == 'PUT' && savedBody == null) {
            savedBody = 'retry';
            return http.Response('', 409); // triggers MKCOL parent dir creation
          }
          if (req.method == 'MKCOL') {
            return http.Response('', 201);
          }
          if (req.method == 'PUT') {
            savedBody = utf8.decode(req.bodyBytes);
            return http.Response('', 201);
          }
          return http.Response('', 404);
        }),
      );

      const syncCfg = SyncConfig(
        on: 1,
        mode: 'webdav',
        webdavUrl: 'https://dav.example.com/dav',
        webdavUsername: 'alice',
        webdavPassword: 'pwd',
        webdavPath: '/zuoyetie/homework.json',
      );
      final testRes = await repo.testConnection(syncCfg);
      expect(testRes.ok, isTrue);

      const db = HomeworkDb(
        sync: syncCfg,
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{'math': <HomeworkItem>[localItem]},
        },
      );
      final syncRes = await repo.synchronize(db);
      expect(syncRes.ok, isTrue);
      expect(syncRes.addedCount, 1);
      expect(methods, contains('MKCOL /dav/zuoyetie/'));
      expect(syncRes.mergedDb!.itemsFor(date, 'math').map((e) => e.id).toSet(), <String>{'hw1', 'hw2'});
      expect(savedBody, contains('练习册'));
      expect(savedBody, contains('试卷'));
    });

    test('ServerCloudSyncRepository prioritizes Central Control over manual sync settings', () async {
      String? requestedPath;
      String? authHeader;
      final repo = ServerCloudSyncRepository(
        client: MockClient((req) async {
          requestedPath = req.url.path;
          authHeader = req.headers['Authorization'];
          if (req.method == 'GET') {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(<String, dynamic>{
                  'revision': 1,
                  ...ServerCloudSyncRepository.payload(HomeworkDb.blank()),
                }),
              ),
              200,
            );
          }
          return http.Response.bytes(req.bodyBytes, 200);
        }),
      );

      const db = HomeworkDb(
        sync: SyncConfig(
          on: 1,
          mode: 'webdav',
          webdavUrl: 'https://ignored.webdav.local/dav',
        ),
        control: CentralControlConfig(
          enrolled: true,
          serverUrl: 'https://cc.school.edu',
          deviceId: 'dev_1',
          deviceToken: 'zt_dev_live',
          classId: 'cls_1',
        ),
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{'math': <HomeworkItem>[localItem]},
        },
      );

      final res = await repo.synchronize(db);
      expect(res.ok, isTrue);
      expect(requestedPath, '/api/v1/device/homework');
      expect(authHeader, 'Bearer zt_dev_live');
    });

    test('TieCloudAiRepository auto-routes LLM to Central Control proxy when enrolled', () async {
      Uri? hitUri;
      String? authHeader;
      final aiRepo = TieCloudAiRepository(
        centralControlProvider: () => const CentralControlConfig(
          enrolled: true,
          serverUrl: 'https://cc.school.edu',
          deviceId: 'dev_1',
          deviceToken: 'zt_dev_ai_token',
          aiStatus: CentralAiStatus(enabled: true, llmReady: true, llmModel: 'school-llm'),
        ),
        client: MockClient((req) async {
          hitUri = req.url;
          authHeader = req.headers['Authorization'];
          return http.Response.bytes(
            utf8.encode(
              jsonEncode(<String, dynamic>{
                'choices': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'message': <String, dynamic>{'content': 'OK'},
                  },
                ],
              }),
            ),
            200,
          );
        }),
      );

      final msg = await aiRepo.testLlmConnection(const AiConfig());
      expect(hitUri.toString(), 'https://cc.school.edu/api/v1/device/ai/chat/completions');
      expect(authHeader, 'Bearer zt_dev_ai_token');
      expect(msg, isNotEmpty);
    });
  });

  group('Central Control Server-First Update Download', () {
    test('downloads from Central Control server first with Bearer auth and verifies SHA-256', () async {
      final bytes = utf8.encode('ZUOYETIE-UPDATE-BINARY-PAYLOAD-2026');
      final digest = await Sha256().hash(bytes);
      final expectedHex = digest.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();

      final requestedUrls = <String>[];
      final repo = SignedUpdateRepository(
        client: MockClient.streaming((req, _) async {
          requestedUrls.add(req.url.toString());
          expect(req.headers['Authorization'], 'Bearer zt_dev_upd');
          return http.StreamedResponse(
            Stream<List<int>>.value(bytes),
            200,
            contentLength: bytes.length,
          );
        }),
      );

      final tmpDir = await Directory.systemTemp.createTemp('zyt-upd-test-');
      addTearDown(() => tmpDir.delete(recursive: true));

      final res = await repo.downloadReleaseAsset(
        asset: UpdateReleaseAsset(
          name: 'Zuoyetie-2.1.0-Setup-x64.exe',
          downloadUrl: 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v2.1.0/Zuoyetie-2.1.0-Setup-x64.exe',
          serverDownloadUrl: 'https://cc.school.edu/api/v1/device/updates/download/asset_1',
          expectedSha256: expectedHex,
          size: bytes.length,
        ),
        destinationDir: tmpDir.path,
        authBearerToken: 'zt_dev_upd',
        preferServerDownload: true,
      );

      expect(requestedUrls.first, 'https://cc.school.edu/api/v1/device/updates/download/asset_1');
      expect(res.sha256Verified, isTrue);
      expect(res.sha256Hex, expectedHex);
      expect(res.sourceLabel, contains('集控服务器'));
      expect(File(res.filePath).existsSync(), isTrue);
    });
  });

  group('MD3 Overlays & Plugin v2 Expanded UI Components', () {
    testWidgets('CentralAnnouncementMarqueeBar renders and dismisses cleanly', (tester) async {
      String? dismissedId;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: CentralAnnouncementMarqueeBar(
              orgName: '星海实验中学',
              announcements: const <CentralAnnouncement>[
                CentralAnnouncement(
                  id: 'ann_1',
                  text: '全校周五下午 15:00 开展消防演练',
                  tone: 'warning',
                  closable: true,
                ),
              ],
              onDismiss: (id) => dismissedId = id,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('集控公告'), findsOneWidget);
      expect(find.textContaining('全校周五下午'), findsWidgets);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      expect(dismissedId, 'ann_1');
    });

    testWidgets('CentralRemotePopupDialog displays urgent broadcast and fires ack', (tester) async {
      var acked = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: CentralRemotePopupDialog(
              orgName: '星海实验中学',
              command: const CentralCommand(
                id: 'cmd_1',
                type: 'popup',
                payload: <String, dynamic>{
                  'title': '紧急教务通知',
                  'message': '请各班班长下课后到教务处领取期末准考证',
                  'severity': 'urgent',
                },
              ),
              onAcknowledge: () async {
                acked = true;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('紧急教务通知'), findsOneWidget);
      expect(find.textContaining('期末准考证'), findsOneWidget);

      await tester.tap(find.text('我知道了'));
      await tester.pump();
      expect(acked, isTrue);
    });

    testWidgets('PluginUiRenderer renders expanded v2 components without errors', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final manifest = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'id': 'community.v2-showcase',
        'name': 'V2 组件展示',
        'version': '2.0.0',
        'permissions': <String>['homework:read', 'checkin:read', 'storage:kv'],
      })!;

      final node = PluginUiNode.fromJson(<String, dynamic>{
        'type': 'column',
        'props': <String, dynamic>{'gap': 12},
        'children': <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'countdown',
            'props': <String, dynamic>{
              'title': '距离期末统考',
              'targetDate': '2027-01-20',
              'fallbackDays': 30,
            },
          },
          <String, dynamic>{
            'type': 'ringProgress',
            'props': <String, dynamic>{'value': 0.75, 'label': '任务完成率', 'hint': '3 / 4'},
          },
          <String, dynamic>{
            'type': 'barChart',
            'props': <String, dynamic>{
              'items': <Map<String, dynamic>>[
                <String, dynamic>{'label': '数学', 'value': 3, 'display': '3 项'},
                <String, dynamic>{'label': '语文', 'value': 2, 'display': '2 项'},
              ],
            },
          },
          <String, dynamic>{
            'type': 'timeline',
            'props': <String, dynamic>{
              'items': <Map<String, dynamic>>[
                <String, dynamic>{'time': '08:00', 'title': '早读', 'status': 'done'},
                <String, dynamic>{'time': '08:30', 'title': '数学课', 'status': 'active'},
              ],
            },
          },
          <String, dynamic>{
            'type': 'table',
            'props': <String, dynamic>{
              'columns': <String>['节次', '周一'],
              'rows': <List<String>>[
                <String>['第1节', '语文'],
              ],
            },
          },
          <String, dynamic>{
            'type': 'checkboxList',
            'props': <String, dynamic>{
              'storageKey': 'demo_checks',
              'items': <Map<String, dynamic>>[
                <String, dynamic>{'id': 'a', 'label': '擦黑板'},
              ],
            },
          },
          <String, dynamic>{'type': 'checkinSummary'},
        ],
      });

      String? firedAction;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: Consumer(
                builder: (ctx, ref, _) {
                  final ctrl = ref.read(pluginControllerProvider.notifier);
                  return SingleChildScrollView(
                    child: PluginUiRenderer(
                      node: node,
                      plugin: manifest,
                      controller: ctrl,
                      db: HomeworkDb.blank(),
                      activeDate: '2026-12-18',
                      onAction: (id, _) => firedAction = id,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('距离期末统考'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('数学'), findsOneWidget);
      expect(find.text('早读'), findsOneWidget);
      expect(find.text('擦黑板'), findsOneWidget);

      await tester.tap(find.text('擦黑板'));
      await tester.pump();
      expect(firedAction, 'toggleChecklistItem');
    });
  });
}
