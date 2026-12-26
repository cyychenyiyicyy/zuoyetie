import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/data/plugins/plugin_archive.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/plugins/plugin_storage_native.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/card_studio.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/cloud_ai_settings_section.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/homework_editor_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';

class _MemHwRepo implements HomeworkRepository {
  _MemHwRepo(this._db);
  HomeworkDb _db;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async {
    _db = db;
  }

  @override
  Future<String> getDataDirectoryPath() async => Directory.systemTemp.path;

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

class _StubPluginRepo extends PluginRepository {
  _StubPluginRepo({
    this.diskPlugins = const <ZuoyetiePluginManifest>[],
    this.onInvoke,
  }) : super(pluginsDirProvider: () async => Directory.systemTemp.path);

  final List<ZuoyetiePluginManifest> diskPlugins;
  final Future<PluginActionResult?> Function(
    ZuoyetiePluginManifest plugin,
    String actionId,
    Map<String, dynamic> payload,
    String? hookEvent,
  )?
  onInvoke;

  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async => diskPlugins;

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async {
    _state = state;
  }

  @override
  Future<PluginActionResult?> invokeExternalRuntime({
    required ZuoyetiePluginManifest plugin,
    required String actionId,
    required Map<String, dynamic> payload,
    String? hookEvent,
    int timeoutMs = 6000,
  }) async {
    if (onInvoke != null) {
      return onInvoke!(plugin, actionId, payload, hookEvent);
    }
    return null;
  }
}

/// Valid 1x1 PNG bytes (avoids FakeAsync deadlock on dart:ui Picture.toImage).
Uint8List _makeTinyPng() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ThemePack.loadBundled(rootBundle));

  group('Quick-add custom note & customizable note quick presets', () {
    test('UserPrefs serializes and restores custom note presets cleanly', () {
      const def = UserPrefs();
      expect(def.customNotePresets, isNull);
      expect(def.effectiveNotePresets, isNotEmpty);

      final custom = UserPrefs.fromJson(<String, dynamic>{
        'notePresets': <String>['家长签字', '  家长签字  ', '', '明天早读抽查'],
      });
      expect(custom.customNotePresets, <String>['家长签字', '明天早读抽查']);
      expect(custom.toJson()['notePresets'], <String>['家长签字', '明天早读抽查']);
    });

    testWidgets(
      'Quick-add homework supports typing a custom note directly in 备注与题号 dialog',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final hwRepo = _MemHwRepo(
          const HomeworkDb(
            prefs: UserPrefs(customNotePresets: <String>['带红笔订正', '拍照发群']),
          ),
        );
        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(hwRepo),
            pluginRepositoryProvider.overrideWithValue(_StubPluginRepo()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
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

        // Pick first book in Step 1 (Quick Add)
        final firstBook = container
            .read(homeworkControllerProvider)
            .db
            .booksOf('math')
            .first
            .name;
        await tester.tap(find.text(firstBook).first);
        await tester.pumpAndSettle();

        // Open 备注与题号 modal
        await tester.tap(find.text('备注与题号'));
        await tester.pumpAndSettle();

        // Custom quick words from settings are visible
        expect(find.text('带红笔订正'), findsOneWidget);
        expect(find.text('拍照发群'), findsOneWidget);

        // Type a free-form custom note in the quick-note input!
        final noteInput = find.byKey(const ValueKey('quick-note-input'));
        expect(noteInput, findsOneWidget);
        await tester.enterText(noteInput, '把大题步骤写完整');
        await tester.pumpAndSettle();

        // Also tap a custom quick preset chip to append
        await tester.tap(find.text('带红笔订正'));
        await tester.pumpAndSettle();

        // Apply and submit
        await tester.tap(find.text('应用'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('添加到今天'));
        await tester.pumpAndSettle();

        final st = container.read(homeworkControllerProvider);
        final saved = st.db.itemsFor(st.activeDate, 'math');
        expect(saved, hasLength(1));
        expect(saved.single.note, '把大题步骤写完整；带红笔订正');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Settings Center lets users add, delete, and reset custom note quick words',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHwRepo(const HomeworkDb()),
            ),
            pluginRepositoryProvider.overrideWithValue(_StubPluginRepo()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: const Scaffold(
                body: SettingsDialog(
                  initialSection: SettingsSection.classroom,
                  initialSubTab: 2,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('note-presets-settings-section')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('note-preset-add-input')),
          '周末带回家复习',
        );
        await tester.tap(find.byKey(const ValueKey('note-preset-add-btn')));
        await tester.pumpAndSettle();

        expect(
          container
              .read(homeworkControllerProvider)
              .db
              .prefs
              .effectiveNotePresets,
          contains('周末带回家复习'),
        );

        await tester.tap(find.byKey(const ValueKey('note-preset-reset-btn')));
        await tester.pumpAndSettle();
        expect(
          container.read(homeworkControllerProvider).db.prefs.customNotePresets,
          isNull,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Single-file .ztp ZIP plugin packaging', () {
    test('PluginArchive writes, reads, verifies CRC32 and blocks path traversal', () {
      final zipBytes = PluginArchive.writeZip(<String, Uint8List>{
        'manifest.json': Uint8List.fromList(
          utf8.encode('{"id":"community.zip-test","name":"ZIP 测试","version":"1.0.0"}'),
        ),
        'assets/readme.txt': Uint8List.fromList(utf8.encode('你好，单文件插件包！' * 40)),
      });
      expect(PluginArchive.isZipBytes(zipBytes), isTrue);

      final unpacked = PluginArchive.readZip(zipBytes);
      expect(unpacked.keys, containsAll(<String>['manifest.json', 'assets/readme.txt']));
      expect(utf8.decode(unpacked['assets/readme.txt']!), '你好，单文件插件包！' * 40);

      // Path sanitization blocks zip-slip
      expect(PluginArchive.sanitizeEntryPath('../escape.js'), isNull);
      expect(PluginArchive.sanitizeEntryPath('/etc/passwd'), isNull);
      expect(PluginArchive.sanitizeEntryPath('C:\\Windows\\x'), isNull);
      expect(PluginArchive.sanitizeEntryPath('./sub/ok.mjs'), 'sub/ok.mjs');
    });

    test('packPluginDirectoryToZtpBytes and importPluginFromFile round-trip on disk', () async {
      final tmp = await Directory.systemTemp.createTemp('zyt-ztp-test-');
      addTearDown(() => tmp.delete(recursive: true));

      final srcDir = Directory(p.join(tmp.path, 'src'));
      final pluginsDir = Directory(p.join(tmp.path, 'plugins'));
      await srcDir.create(recursive: true);
      await File(p.join(srcDir.path, 'manifest.json')).writeAsString(
        jsonEncode(<String, dynamic>{
          'schemaVersion': 3,
          'id': 'community.ztp-demo',
          'name': '单文件插件包演示',
          'version': '1.2.3',
          'permissions': <String>['ui:notify', 'ui:slots'],
          'uiSlots': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'top-tip',
              'slot': 'board.top',
              'body': <String, dynamic>{'type': 'text', 'text': '来自 .ztp'},
            },
          ],
        }),
      );
      await File(p.join(srcDir.path, 'README.md')).writeAsString('# Demo\n');

      final ztpPath = p.join(tmp.path, 'demo.ztp');
      final exported = await exportPluginDirectoryToZtp(srcDir.path, ztpPath);
      expect(exported, isTrue);
      expect(await File(ztpPath).exists(), isTrue);

      final imported = await importPluginFromFile(pluginsDir.path, ztpPath);
      expect(imported, isNotNull);
      expect(imported!.id, 'community.ztp-demo');
      expect(imported.version, '1.2.3');
      expect(imported.uiSlots.single.slot, 'board.top');
      expect(
        await File(p.join(imported.sourceDir!, 'package-meta.json')).exists(),
        isTrue,
      );
    });
  });

  group('Plugin v3 open platform: interceptor hooks, custom sync & UI overrides', () {
    testWidgets(
      'cardStyle.beforeSetBackground hook can reject background image and auto-pop rejection dialog',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        Map<String, dynamic>? capturedPayload;
        var allowImage = false;

        final guardPlugin = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 3,
          'id': 'community.image-guard',
          'name': '图片内容审查插件',
          'version': '1.0.0',
          'runtimeScript': 'runtime.mjs',
          'permissions': <String>[
            'runtime:node',
            'network:fetch',
            'hooks:intercept',
            'ui:modal',
          ],
          'hooks': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'bg-review',
              'event': 'cardStyle.beforeSetBackground',
              'mode': 'before',
              'priority': 90,
            },
          ],
        }, sourceDir: '/tmp/guard')!;

        final pluginRepo = _StubPluginRepo(
          diskPlugins: <ZuoyetiePluginManifest>[guardPlugin],
          onInvoke: (plugin, actionId, payload, hookEvent) async {
            capturedPayload = payload;
            if (hookEvent == 'cardStyle.beforeSetBackground') {
              if (!allowImage) {
                return const PluginActionResult(
                  allow: false,
                  rejectTitle: '图片审查未通过',
                  rejectMessage: '外部审核 API 返回不合规，已阻止设为卡片背景。',
                );
              }
              return const PluginActionResult(allow: true);
            }
            return const PluginActionResult();
          },
        );

        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHwRepo(const HomeworkDb()),
            ),
            pluginRepositoryProvider.overrideWithValue(pluginRepo),
          ],
        );
        addTearDown(container.dispose);

        await container.read(pluginControllerProvider.notifier).reload();
        final pCtrl = container.read(pluginControllerProvider.notifier);
        await pCtrl.setPluginEnabled(guardPlugin.id, true);
        await pCtrl.approveNode(guardPlugin, true);
        await pCtrl.approvePrivileged(guardPlugin, true);

        final png = _makeTinyPng();
        final sampleFile = XFile.fromData(
          png,
          name: 'custom-bg.png',
          path: 'custom-bg.png',
          mimeType: 'image/png',
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: CardStudio(
                  subject: kSubjects.first,
                  chooseBackground: () async => sampleFile,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Background tool in left rail & tap 上传本地背景图
        await tester.tap(find.text('背景'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('上传本地背景图').first);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)),
        );
        await tester.pumpAndSettle();

        // Hook received image preview metadata and rejected it with an AlertDialog
        expect(capturedPayload, isNotNull);
        final hookData = capturedPayload!['params']['data'] as Map<String, dynamic>;
        expect(hookData['fileName'], 'custom-bg.png');
        expect((hookData['base64Preview'] as String).isNotEmpty, isTrue);
        final rejectDialog = find.byKey(
          const ValueKey('plugin-hook-rejection-dialog'),
        );
        expect(rejectDialog, findsOneWidget);
        expect(find.text('图片审查未通过'), findsOneWidget);
        expect(
          find.descendant(
            of: rejectDialog,
            matching: find.textContaining('外部审核 API 返回不合规'),
          ),
          findsOneWidget,
        );

        // Dismiss dialog, then allow image through and verify no rejection pops up
        await tester.tap(find.text('知道了'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('plugin-hook-rejection-dialog')), findsNothing);

        allowImage = true;
        await tester.tap(find.text('上传本地背景图').first);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('plugin-hook-rejection-dialog')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Custom sync provider plugin appears in Sync settings and pulls homework with homework:write',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final syncPlugin = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 3,
          'id': 'community.my-sync',
          'name': '自建服务器同步插件',
          'version': '1.0.0',
          'runtimeScript': 'runtime.mjs',
          'permissions': <String>[
            'runtime:node',
            'network:fetch',
            'sync:provider',
            'homework:read',
            'homework:write',
            'ui:notify',
          ],
          'syncProviders': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'custom-gateway',
              'name': '私有后端网关',
              'description': '连接自建 REST API 双向同步作业',
            },
          ],
        }, sourceDir: '/tmp/mysync')!;

        final pluginRepo = _StubPluginRepo(
          diskPlugins: <ZuoyetiePluginManifest>[syncPlugin],
          onInvoke: (plugin, actionId, payload, hookEvent) async {
            if (actionId == 'sync.pull') {
              return const PluginActionResult(
                notice: '已从私有网关拉取 1 条作业',
                syncResult: <String, dynamic>{
                  'ok': true,
                  'days': <String, dynamic>{
                    '2026-12-26': <String, dynamic>{
                      'english': <Map<String, dynamic>>[
                        <String, dynamic>{
                          'id': 'remote-e1',
                          'book': '自建同步测试卷',
                          'detail': 'Unit 6',
                          'due': '明天交',
                          'note': '来自自定义远程插件',
                          'ts': 100,
                        },
                      ],
                    },
                  },
                },
              );
            }
            return const PluginActionResult(notice: '私有网关连接正常');
          },
        );

        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHwRepo(const HomeworkDb()),
            ),
            pluginRepositoryProvider.overrideWithValue(pluginRepo),
          ],
        );
        addTearDown(container.dispose);

        final pCtrl = container.read(pluginControllerProvider.notifier);
        await pCtrl.reload();
        await pCtrl.setPluginEnabled(syncPlugin.id, true);
        await pCtrl.approveNode(syncPlugin, true);

        // Before privileged consent, sync provider is NOT exposed
        expect(container.read(pluginControllerProvider).syncProviders, isEmpty);

        // Grant privileged consent -> appears in Sync settings and pulls homework
        await pCtrl.approvePrivileged(syncPlugin, true);
        expect(container.read(pluginControllerProvider).syncProviders, hasLength(1));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: const Scaffold(
                body: SingleChildScrollView(child: CloudAiSettingsSection()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('插件自定义远程连接 / 同步引擎'), findsOneWidget);
        expect(find.textContaining('私有后端网关'), findsOneWidget);

        await tester.tap(find.text('从远端拉取'));
        await tester.pumpAndSettle();

        final pulled = container
            .read(homeworkControllerProvider)
            .db
            .itemsFor('2026-12-26', 'english');
        expect(pulled, hasLength(1));
        expect(pulled.single.book, '自建同步测试卷');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'UI component override replaces built-in boardEmpty when consented and restores on revoke',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final uiPlugin = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 3,
          'id': 'community.custom-ui',
          'name': '自定义看板界面插件',
          'version': '1.0.0',
          'permissions': <String>['ui:override'],
          'uiOverrides': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'my-empty',
              'target': 'boardEmpty',
              'body': <String, dynamic>{
                'type': 'text',
                'text': '插件接管的自定义空看板视图',
              },
            },
          ],
        }, sourceDir: '/tmp/customui')!;

        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHwRepo(const HomeworkDb()),
            ),
            pluginRepositoryProvider.overrideWithValue(
              _StubPluginRepo(diskPlugins: <ZuoyetiePluginManifest>[uiPlugin]),
            ),
          ],
        );
        addTearDown(container.dispose);

        final pCtrl = container.read(pluginControllerProvider.notifier);
        await pCtrl.reload();
        await pCtrl.setPluginEnabled(uiPlugin.id, true);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: HomeworkBoard(
                  db: const HomeworkDb(),
                  activeDate: '2026-12-26',
                  previewScale: 1.0,
                  onOpenSubject: (_) {},
                  onOpenRingPicker: () {},
                  onCopyYesterday: () {},
                  onOpenOverview: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Without privileged consent -> built-in UI remains active
        expect(find.text('插件接管的自定义空看板视图'), findsNothing);

        // Grant privileged consent -> plugin override replaces built-in empty board
        await pCtrl.approvePrivileged(uiPlugin, true);
        await tester.pumpAndSettle();
        expect(find.text('插件接管的自定义空看板视图'), findsOneWidget);

        // Revoke consent -> built-in empty board restores instantly
        await pCtrl.approvePrivileged(uiPlugin, false);
        await tester.pumpAndSettle();
        expect(find.text('插件接管的自定义空看板视图'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
