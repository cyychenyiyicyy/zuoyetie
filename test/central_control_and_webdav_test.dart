import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/repositories/central_control_repository.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/data/repositories/server_cloud_sync_repository.dart';
import 'package:zuoyetie/data/repositories/signed_update_repository.dart';
import 'package:zuoyetie/data/repositories/tiecloud_ai_repository.dart';
import 'package:zuoyetie/data/repositories/webdav_sync_repository.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/entities/update_manifest.dart';
import 'package:zuoyetie/presentation/common/zuoyetie_snackbar.dart';
import 'package:zuoyetie/presentation/widgets/board/central_overlays.dart';
import 'package:zuoyetie/presentation/widgets/plugins/plugin_ui_renderer.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/dock/bottom_dock.dart';
import 'package:zuoyetie/presentation/widgets/splash/zuoyetie_splash_overlay.dart';
import 'package:zuoyetie/domain/entities/ai_lab_models.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';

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
      final zyt1 =
          'ZYT1:${base64UrlEncode(utf8.encode(raw)).replaceAll('=', '')}';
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

    test(
      'HomeworkDb strips sync and central control credentials on safe export',
      () {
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
            aiStatus: CentralAiStatus(
              enabled: true,
              llmReady: true,
              asrReady: true,
            ),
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
      },
    );
  });

  group('WebDAV Cloud Sync & Central Control Takeover Routing', () {
    const date = '2026-12-18';
    const localItem = HomeworkItem(
      id: 'hw1',
      book: '练习册',
      detail: 'P10',
      ts: 1,
    );
    const remoteItem = HomeworkItem(
      id: 'hw2',
      book: '试卷',
      detail: '第一套',
      ts: 2,
    );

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
                        date: <String, List<HomeworkItem>>{
                          'math': <HomeworkItem>[remoteItem],
                        },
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
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[localItem],
          },
        },
      );
      final syncRes = await repo.synchronize(db);
      expect(syncRes.ok, isTrue);
      expect(syncRes.addedCount, 1);
      expect(methods, contains('MKCOL /dav/zuoyetie/'));
      expect(
        syncRes.mergedDb!.itemsFor(date, 'math').map((e) => e.id).toSet(),
        <String>{'hw1', 'hw2'},
      );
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
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[localItem],
          },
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
          aiStatus: CentralAiStatus(
            enabled: true,
            llmReady: true,
            llmModel: 'school-llm',
          ),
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
      expect(
        hitUri.toString(),
        'https://cc.school.edu/api/v1/device/ai/chat/completions',
      );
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

      final ed = Ed25519();
      final key = await ed.newKeyPair();
      final sig = await ed.sign(
        utf8.encode('asset:asset_1:$expectedHex'),
        keyPair: key,
      );
      final requestedUrls = <String>[];
      final repo = SignedUpdateRepository(
        client: MockClient.streaming((req, _) async {
          requestedUrls.add(req.url.toString());
          expect(req.headers['Authorization'], 'Bearer zt_dev_upd');
          return http.StreamedResponse(
            Stream<List<int>>.value(bytes),
            200,
            headers: {'x-signature-ed25519': base64Encode(sig.bytes)},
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
          serverDownloadUrl:
              'https://cc.school.edu/api/v1/device/updates/download/asset_1',
          expectedSha256: expectedHex,
          size: bytes.length,
        ),
        destinationDir: tmpDir.path,
        authBearerToken: 'zt_dev_upd',
        assetId: 'asset_1',
        serverSigningPublicKey: base64Encode(
          (await key.extractPublicKey()).bytes,
        ),
        preferServerDownload: true,
      );

      expect(
        requestedUrls.first,
        'https://cc.school.edu/api/v1/device/updates/download/asset_1',
      );
      expect(res.sha256Verified, isTrue);
      expect(res.sha256Hex, expectedHex);
      expect(res.sourceLabel, contains('集控服务器'));
      expect(File(res.filePath).existsSync(), isTrue);
    });
  });

  group('MD3 Overlays & Plugin v2 Expanded UI Components', () {
    testWidgets('CentralAnnouncementMarqueeBar renders and dismisses cleanly', (
      tester,
    ) async {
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

    testWidgets(
      'CentralRemotePopupDialog displays urgent broadcast and fires ack',
      (tester) async {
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
      },
    );

    testWidgets(
      'PluginUiRenderer renders expanded v2 components without errors',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final manifest = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 2,
          'id': 'community.v2-showcase',
          'name': 'V2 组件展示',
          'version': '2.0.0',
          'permissions': <String>[
            'homework:read',
            'checkin:read',
            'timer:schedule',
            'storage:kv',
          ],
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
              'props': <String, dynamic>{
                'value': 0.75,
                'label': '任务完成率',
                'hint': '3 / 4',
              },
            },
            <String, dynamic>{
              'type': 'barChart',
              'props': <String, dynamic>{
                'items': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'label': '数学',
                    'value': 3,
                    'display': '3 项',
                  },
                  <String, dynamic>{
                    'label': '语文',
                    'value': 2,
                    'display': '2 项',
                  },
                ],
              },
            },
            <String, dynamic>{
              'type': 'timeline',
              'props': <String, dynamic>{
                'items': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'time': '08:00',
                    'title': '早读',
                    'status': 'done',
                  },
                  <String, dynamic>{
                    'time': '08:30',
                    'title': '数学课',
                    'status': 'active',
                  },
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
      },
    );
  });

  group('Zuoyetie 2.0 Security, Storage, Sync & UX Regression Suite', () {
    const date = '2026-12-18';
    const localItem = HomeworkItem(
      id: 'hw1',
      book: '练习册',
      detail: 'P10',
      ts: 1,
    );

    test('H1: WebDAV 404/empty remote preserves local items instead of wiping them', () async {
      var putCount = 0;
      String? uploadedBody;
      final repo = WebDavSyncRepository(
        client: MockClient((req) async {
          if (req.method == 'GET') {
            return http.Response('', 404);
          }
          if (req.method == 'PUT') {
            putCount++;
            uploadedBody = utf8.decode(req.bodyBytes);
            return http.Response('', 201);
          }
          return http.Response('', 200);
        }),
      );

      final existingBaseline = ServerCloudSyncRepository.payload(
        const HomeworkDb(
          days: <String, Map<String, List<HomeworkItem>>>{
            date: <String, List<HomeworkItem>>{
              'math': <HomeworkItem>[localItem],
            },
          },
        ),
      );
      final syncCfg = SyncConfig(
        on: 1,
        mode: 'webdav',
        webdavUrl: 'https://dav.example.com/dav',
        webdavUsername: 'alice',
        webdavPassword: 'pwd',
        webdavPath: '/zuoyetie/homework.json',
        baseline: existingBaseline,
      );

      final db = HomeworkDb(
        sync: syncCfg,
        days: const <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[localItem],
          },
        },
      );
      final res = await repo.synchronize(db);
      expect(res.ok, isTrue);
      expect(putCount, 1);
      expect(res.mergedDb!.itemsFor(date, 'math').map((e) => e.id), <String>[
        'hw1',
      ]);
      expect(uploadedBody, contains('练习册'));

      // Empty local + 404 remote must NOT write empty file to remote
      putCount = 0;
      final emptyRes = await repo.synchronize(HomeworkDb(sync: syncCfg));
      expect(emptyRes.ok, isTrue);
      expect(putCount, 0);
    });

    test('M4: 3-way merge keeps visible conflict copy on concurrent edits and preserves reorder', () {
      const baseItem = HomeworkItem(
        id: 'hw1',
        book: '练习册',
        detail: 'P10',
        ts: 1,
      );
      const localEdited = HomeworkItem(
        id: 'hw1',
        book: '练习册',
        detail: 'P10-12',
        ts: 2,
      );
      const remoteEdited = HomeworkItem(
        id: 'hw1',
        book: '练习册',
        detail: 'P10-15',
        ts: 3,
      );

      const previous = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[baseItem],
          },
        },
      );
      const local = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[localEdited],
          },
        },
      );
      const remote = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[remoteEdited],
          },
        },
      );

      final (
        merged,
        _,
        conflicts,
      ) = ServerCloudSyncRepository.mergeRemoteDaysWithStats(
        local,
        remote,
        previous: previous,
      );
      expect(conflicts, 1);
      final items = merged.itemsFor(date, 'math');
      expect(items.length, 2);
      expect(items.any((e) => e.book.contains('[冲突]')), isTrue);

      // Pure local reorder when remote order is unchanged
      const itemA = HomeworkItem(id: 'a', book: 'A', ts: 1);
      const itemB = HomeworkItem(id: 'b', book: 'B', ts: 2);
      const prevOrder = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[itemA, itemB],
          },
        },
      );
      const localReordered = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[itemB, itemA],
          },
        },
      );
      final (
        reordered,
        _,
        c2,
      ) = ServerCloudSyncRepository.mergeRemoteDaysWithStats(
        localReordered,
        prevOrder,
        previous: prevOrder,
      );
      expect(c2, 0);
      expect(reordered.itemsFor(date, 'math').map((e) => e.id), <String>[
        'b',
        'a',
      ]);
    });

    test('L7, L8 & M12: corrupt JSON falls back to backup, CardStyle validates images & externalizes assets', () async {
      expect(
        CardStyle.isValidImageBytes(
          Uint8List.fromList(<int>[
            0x48,
            0x65,
            0x6C,
            0x6C,
            0x6F,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
          ]),
        ),
        isFalse,
      );
      final fakePng = Uint8List.fromList(<int>[
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
      ]);
      expect(CardStyle.isValidImageBytes(fakePng), isTrue);

      final clamped = CardStyle.fromJson(<String, dynamic>{
        'caption': '1234567890123456789012345678901234567890EXTRA',
        'image': base64Encode(utf8.encode('not-a-valid-png-header')),
      });
      expect(clamped.caption.length, CardStyle.maxCaptionLength);
      expect(clamped.image, isNull);
      expect(CardStyle.presetById('holiday_christmas'), isNotNull);

      final tmpDir = await Directory.systemTemp.createTemp('zyt-local-repo-');
      addTearDown(() => tmpDir.delete(recursive: true));
      final repo = LocalHomeworkRepository(overrideDataDir: tmpDir);

      final styled = CardStyle.defaultStyle.change('caption', '测试背景')
        ..image = fakePng;
      final db = HomeworkDb(
        days: const <String, Map<String, List<HomeworkItem>>>{
          date: <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[localItem],
          },
        },
        styles: <String, CardStyle>{'math': styled, 'chinese': styled},
      );
      await repo.save(db);

      // M12: Image externalized & deduplicated into a single file under card-assets/
      final assetsDir = Directory(
        '${tmpDir.path}${Platform.pathSeparator}card-assets',
      );
      expect(assetsDir.existsSync(), isTrue);
      expect(assetsDir.listSync().whereType<File>().length, 1);

      final loaded = await repo.load();
      expect(loaded.styles['math']?.image, fakePng);
      expect(loaded.styles['chinese']?.image, fakePng);

      // L7: Non-Map JSON in data.json falls back cleanly to data.json.bak
      await repo.save(db); // creates data.json.bak
      await File('${tmpDir.path}${Platform.pathSeparator}data.json')
          .writeAsString('[]');
      final recovered = await repo.load();
      expect(recovered.itemsFor(date, 'math').single.id, 'hw1');
    });

    test('F3: mandatory SHA-256 refuses unverified installers, Ed25519 & PBKDF2 verify cleanly', () async {
      final bytes = utf8.encode('UNSIGNED-BINARY');
      final updRepo = SignedUpdateRepository(
        client: MockClient.streaming((_, _) async {
          return http.StreamedResponse(
            Stream<List<int>>.value(bytes),
            200,
            contentLength: bytes.length,
          );
        }),
      );
      final tmpDir = await Directory.systemTemp.createTemp('zyt-f3-test-');
      addTearDown(() => tmpDir.delete(recursive: true));

      await expectLater(
        updRepo.downloadReleaseAsset(
          asset: const UpdateReleaseAsset(
            name: 'Zuoyetie-2.0.0.exe',
            downloadUrl: 'https://github.com/cyychenyiyicyy/zuoyetie/releases/download/v2.0.0/Zuoyetie-2.0.0.exe',
          ),
          destinationDir: tmpDir.path,
        ),
        throwsA(isA<Exception>()),
      );
      expect(tmpDir.listSync(), isEmpty);

      // Ed25519 signature verification over canonical command payload
      final ed = Ed25519();
      final kp = await ed.newKeyPair();
      final pub = await kp.extractPublicKey();
      final pubB64 = base64Encode(pub.bytes);
      const cmd = CentralCommand(
        id: 'cmd_signed_1',
        scope: 'class',
        targetId: 'cls_1',
        type: 'clear_day',
        payload: <String, dynamic>{'date': '2026-12-18'},
        createdAt: 1700000000000,
      );
      final sig = await ed.sign(
        utf8.encode(cmd.canonicalSignPayload()),
        keyPair: kp,
      );
      final sigB64 = base64Encode(sig.bytes);
      expect(
        await CentralControlRepository.verifyEd25519Signature(
          publicKeyBase64: pubB64,
          payload: cmd.canonicalSignPayload(),
          signatureBase64: sigB64,
        ),
        isTrue,
      );
      expect(
        await CentralControlRepository.verifyEd25519Signature(
          publicKeyBase64: pubB64,
          payload: '${cmd.canonicalSignPayload()}tampered',
          signatureBase64: sigB64,
        ),
        isFalse,
      );

      // PBKDF2-SHA256 PIN verification (cross-platform Node/Dart format)
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 100000,
        bits: 256,
      );
      final sk = await pbkdf2.deriveKeyFromPassword(
        password: '886644',
        nonce: utf8.encode('test-salt-hex'),
      );
      final hex = (await sk.extractBytes())
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      final stored = 'pbkdf2\$100000\$test-salt-hex\$$hex';
      expect(
        await CentralControlRepository.verifyPbkdf2Pin('886644', stored),
        isTrue,
      );
      expect(
        await CentralControlRepository.verifyPbkdf2Pin('000000', stored),
        isFalse,
      );
    });

    test('L2 & Section 6: Saturday makeup check-in date & strict plugin permissions', () {
      // Monday 2026-12-14 with Saturday 2026-12-12 makeup class homework
      final monday = DateTime(2026, 12, 14);
      expect(
        ZuoyetieDateUtils.defaultCheckinDateKey(monday, <String>[
          '2026-12-11',
          '2026-12-12',
          '2026-12-14',
        ]),
        '2026-12-12',
      );
      expect(ZuoyetieDateUtils.defaultCheckinDateKey(monday), '2026-12-11');

      // Empty permissions = deny all; `*` wildcard never accepted;
      // explicit write permissions are allowed in v3 open platform but require privileged consent.
      final emptyPerm = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
        'id': 'community.unprivileged',
        'name': '无权限插件',
        'permissions': <String>[],
      })!;
      expect(emptyPerm.hasPermission('homework:read'), isFalse);
      expect(emptyPerm.hasPermission('storage:kv'), isFalse);
      expect(emptyPerm.requiresPrivilegedConsent, isFalse);

      final writePerm = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
        'id': 'community.write-attempt',
        'name': '高级写权限插件',
        'permissions': <String>[
          '*',
          'homework:write',
          'checkin:write',
          'homework:read',
        ],
      })!;
      expect(writePerm.hasPermission('*'), isFalse);
      expect(writePerm.hasPermission('homework:write'), isTrue);
      expect(writePerm.hasPermission('checkin:write'), isTrue);
      expect(writePerm.requiresPrivilegedConsent, isTrue);
      expect(writePerm.hasPermission('storage:kv'), isFalse);
      expect(writePerm.hasPermission('homework:read'), isTrue);
    });

    testWidgets(
      'U11: root Overlay snackbar renders above AlertDialog cleanly',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showDialog<void>(
                    context: ctx,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('测试弹窗'),
                      actions: <Widget>[
                        FilledButton(
                          onPressed: () => showZuoyetieSnackBar(dCtx, '顶层提示可见'),
                          child: const Text('发提示'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('开弹窗'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('开弹窗'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('发提示'));
        await tester.pump();

        expect(find.text('测试弹窗'), findsOneWidget);
        expect(find.text('顶层提示可见'), findsOneWidget);
      },
    );

    testWidgets(
      'Section 9: Desktop ZuoyetieSplashOverlay fixed title & tap-to-skip',
      (tester) async {
        var finished = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: ZuoyetieSplashOverlay(
              isReady: true,
              onFinished: () => finished = true,
            ),
          ),
        );
        await tester.pump();
        expect(find.text('HidaTerm'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 480));
        expect(find.text('通知帖'), findsNothing);
        expect(find.text('作业帖'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('课表帖'), findsNothing);
        expect(find.text('作业帖'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('公告帖'), findsNothing);
        expect(find.text('作业帖'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('作业帖'), findsOneWidget);

        // Tap to skip once ready (pump start frame, past 280ms exit fade, and flush whenComplete)
        await tester.tap(find.byKey(const ValueKey('zuoyetie-splash-overlay')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 140));
        await tester.pump();
        expect(finished, isTrue);
      },
    );

    test('Central v3: ManagedThemeDirective canonical Ed25519 signature & config round-trip', () async {
      final ed = Ed25519();
      final kp = await ed.newKeyPair();
      final pub = await kp.extractPublicKey();
      final pubB64 = base64Encode(pub.bytes);

      const directive = ManagedThemeDirective(
        id: 'campus-emerald',
        name: '青青校园',
        version: '1.0.0',
        base: 'light',
        sha256:
            'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        mode: 'apply',
        downloadUrl: '/api/v1/device/themes/campus-emerald/pack',
      );
      final sig = await ed.sign(
        utf8.encode(directive.canonicalSignPayload()),
        keyPair: kp,
      );
      final signed = ManagedThemeDirective.fromJson(<String, dynamic>{
        ...directive.toJson(),
        'signature': base64Encode(sig.bytes),
      });
      expect(
        await CentralControlRepository.verifyEd25519Signature(
          publicKeyBase64: pubB64,
          payload: signed.canonicalSignPayload(),
          signatureBase64: signed.signature,
        ),
        isTrue,
      );

      final cfg = CentralControlConfig(
        enrolled: true,
        serverUrl: 'https://school.example',
        deviceToken: 'zt_dev_1',
        installedManagedThemeShas: const <String, String>{
          'campus-emerald':
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        },
        managedThemes: <ManagedThemeDirective>[signed],
      );
      final roundTrip = CentralControlConfig.fromJson(cfg.toJson());
      expect(roundTrip.managedThemes.length, 1);
      expect(roundTrip.managedThemes.first.id, 'campus-emerald');
      expect(
        roundTrip.installedManagedThemeShas['campus-emerald'],
        directive.sha256,
      );
    });

    testWidgets(
      'Unified Mobile & Desktop Flutter layout renders cleanly at 390x844 with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fabKey = GlobalKey();
        const db = HomeworkDb(
          days: <String, Map<String, List<HomeworkItem>>>{
            date: <String, List<HomeworkItem>>{
              'chinese': <HomeworkItem>[
                HomeworkItem(id: 'c1', book: '默写', detail: '岳阳楼记', ts: 1),
              ],
              'math': <HomeworkItem>[
                HomeworkItem(id: 'm1', book: '导学案', detail: 'P42-44', ts: 2),
              ],
              'english': <HomeworkItem>[
                HomeworkItem(id: 'e1', book: '阳光课堂', detail: 'Unit 4', ts: 3),
              ],
            },
          },
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  HomeworkBoard(
                    db: db,
                    activeDate: date,
                    previewScale: 1.0,
                    onOpenSubject: (_) {},
                    onOpenRingPicker: () {},
                    onCopyYesterday: () {},
                    onOpenOverview: () {},
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: BottomDock(
                      fabKey: fabKey,
                      activeDate: date,
                      themeId: 'light',
                      zoomPreviewScale: 1.0,
                      syncStatus: SyncIndicatorStatus.ok,
                      syncStatusText: '已同步',
                      dockNotice: '',
                      aiLabPhase: AiLabPhase.off,
                      ringOpen: false,
                      zoomPopoverOpen: false,
                      isFullScreen: false,
                      onChangeMode: (_) {},
                      onPrevDay: () {},
                      onTodayOrCal: () {},
                      onNextDay: () {},
                      onOpenCalendar: () {},
                      onOpenSyncSettings: () {},
                      onOpenAiLab: () {},
                      onCopyYesterday: () {},
                      onClearDay: () {},
                      onToggleZoomPopover: () {},
                      onZoomPreviewChanged: (_) {},
                      onZoomCommitted: (_) {},
                      onCycleTheme: () {},
                      onOpenSettings: () {},
                      onToggleFullScreen: () {},
                      onOpenOverview: () {},
                      onToggleMiniMode: () {},
                      onOpenAiSettings: () {},
                      onToggleRing: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('语文'), findsOneWidget);
        expect(find.text('数学'), findsOneWidget);
        expect(find.byKey(const ValueKey('dock-mode-board')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
