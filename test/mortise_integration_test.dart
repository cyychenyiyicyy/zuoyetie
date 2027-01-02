import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mortise/mortise.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/mortise_extension_host.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/data/plugins/plugin_archive.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/plugin_settings_section.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';
import 'package:zuoyetie/presentation/widgets/plugins/mortise_brand_mark.dart';
import 'package:zuoyetie/presentation/widgets/plugins/plugin_extension_host.dart';
import 'package:zuoyetie/presentation/widgets/splash/zuoyetie_splash_overlay.dart';

class _MemHomeworkRepo implements HomeworkRepository {
  _MemHomeworkRepo(this.dirPath, [HomeworkDb? initial])
    : _db = initial ?? HomeworkDb.blank();

  final String dirPath;
  HomeworkDb _db;

  @override
  Future<String> getDataDirectoryPath() async => dirPath;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async => _db = db;

  @override
  String exportJsonString(HomeworkDb db) => jsonEncode(db.toJson());

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) =>
      HomeworkDb.fromJson(jsonDecode(rawJson));
}

class _MemPluginRepo extends PluginRepository {
  _MemPluginRepo() : super(pluginsDirProvider: () async => '');

  PersistedPluginState _persisted = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async =>
      const <ZuoyetiePluginManifest>[];

  @override
  Future<PersistedPluginState> loadState() async => _persisted;

  @override
  Future<void> saveState(PersistedPluginState state) async => _persisted = state;
}

Uint8List _buildMortiseZip(Map<String, String> entries) {
  final body = BytesBuilder(copy: false);
  final central = BytesBuilder(copy: false);
  var count = 0;
  for (final e in entries.entries) {
    final nameBytes = Uint8List.fromList(utf8.encode(e.key));
    final data = Uint8List.fromList(utf8.encode(e.value));
    final checksum = PluginArchive.crc32(data);
    final localOffset = body.length;

    final lh = ByteData(30);
    lh.setUint32(0, 0x04034b50, Endian.little);
    lh.setUint16(4, 20, Endian.little);
    lh.setUint16(6, 0, Endian.little);
    lh.setUint16(8, 0, Endian.little); // Store only (method 0)
    lh.setUint16(10, 0, Endian.little);
    lh.setUint16(12, 33, Endian.little);
    lh.setUint32(14, checksum, Endian.little);
    lh.setUint32(18, data.length, Endian.little);
    lh.setUint32(22, data.length, Endian.little);
    lh.setUint16(26, nameBytes.length, Endian.little);
    lh.setUint16(28, 0, Endian.little);
    final lhBytes = lh.buffer.asUint8List();
    body.add(lhBytes);
    body.add(nameBytes);
    body.add(data);

    final ch = ByteData(46);
    ch.setUint32(0, 0x02014b50, Endian.little);
    ch.setUint16(4, 20, Endian.little);
    final chBytes = ch.buffer.asUint8List();
    chBytes.setRange(6, 30, lhBytes, 4);
    ch.setUint32(42, localOffset, Endian.little);
    central.add(chBytes);
    central.add(nameBytes);
    count++;
  }
  final cdOffset = body.length;
  final cdBytes = central.takeBytes();
  body.add(cdBytes);

  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054b50, Endian.little);
  eocd.setUint16(8, count, Endian.little);
  eocd.setUint16(10, count, Endian.little);
  eocd.setUint32(12, cdBytes.length, Endian.little);
  eocd.setUint32(16, cdOffset, Endian.little);
  body.add(eocd.buffer.asUint8List());
  return body.takeBytes();
}

void main() {
  test('pure-theme .mortise imports, mounts after digest approval, and falls back on disable', () async {
    final dir = await Directory.systemTemp.createTemp('zyt_mortise_theme_');
    addTearDown(() => dir.delete(recursive: true));
    final pluginsDir = '${dir.path}/plugins';
    final repo = PluginRepository(pluginsDirProvider: () async => pluginsDir);

    final themeZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.bamboo-theme',
        'version': '0.1.1',
        'permissions': ['theme:write'],
        'theme': {
          'title': '青竹清浅',
          'accent': '#1E6F5C',
          'canvas': '#F2F8F5',
          'ink': '#162822',
        },
      }),
    });

    final imported = await repo.importBytes(themeZip, const {});
    expect(imported, isNotNull);
    expect(imported!.isMortise, isTrue);
    expect(imported.mortise!.isThemeOnly, isTrue);
    expect(imported.name, '青竹清浅');

    // v2.1.0 deprecation: legacy .ztp import is rejected cleanly with migration hint,
    // without clobbering existing Mortise extensions.
    final legacyZtp = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'schemaVersion': 2,
        'id': 'legacy.hello',
        'name': '旧版插件',
        'version': '1.0.0',
        'permissions': ['dock:button'],
      }),
    });
    await expectLater(
      repo.importBytes(legacyZtp, const {}),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('.mortise'),
        ),
      ),
    );

    final reloaded = await repo.loadDiskPlugins();
    expect(reloaded.map((p) => p.id), ['mortise.bamboo-theme']);

    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(dir.path)),
        pluginRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await container.read(pluginControllerProvider.notifier).reload();
    container.read(mortiseHostProvider);
    await container.read(mortiseHostProvider.notifier).waitForSync();

    // Unapproved Mortise theme must NOT mount yet.
    expect(container.read(mortiseHostProvider).themePack, isNull);

    // Approve digest -> theme pack activates.
    final mortisePlugin = container
        .read(pluginControllerProvider)
        .plugins
        .firstWhere((p) => p.id == 'mortise.bamboo-theme');
    await container
        .read(pluginControllerProvider.notifier)
        .approvePrivileged(mortisePlugin, true);
    await container.read(mortiseHostProvider.notifier).waitForSync();

    final activePack = container.read(mortiseHostProvider).themePack;
    expect(activePack, isNotNull);
    expect(activePack!.name, '青竹清浅');
    expect(activePack.base, 'light');

    // Disable extension -> clean fallback to null (standard theme).
    await container
        .read(pluginControllerProvider.notifier)
        .setPluginEnabled(mortisePlugin.id, false);
    await container.read(mortiseHostProvider.notifier).waitForSync();
    expect(container.read(mortiseHostProvider).themePack, isNull);
  });

  test('managed signed Mortise bundle installs and rejects disk tampering', () async {
    final dir = await Directory.systemTemp.createTemp('zyt_mortise_managed_');
    addTearDown(() => dir.delete(recursive: true));
    final repo = PluginRepository(pluginsDirProvider: () async => dir.path);

    final archive = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.school-theme',
        'version': '0.1.1',
        'permissions': ['theme:write'],
        'theme': {'title': '校本主题', 'accent': '#175CD3', 'canvas': '#F4F8FF'},
      }),
    });
    final archiveDigest = sha256.convert(archive).toString();
    final manifest = {
      'id': 'mortise.school-theme',
      'name': '校本主题',
      'version': '0.1.1',
      'permissions': ['theme:write'],
      'mortise': {'api': 1, 'digest': archiveDigest, 'hasScript': false},
    };
    final coreBundle = {
      'id': 'mortise.school-theme',
      'version': '0.1.1',
      'hasNodeRuntime': false,
      'manifest': manifest,
      'files': {'package.mortise.b64': base64Encode(archive)},
    };
    final bundleSha = sha256.convert(utf8.encode(jsonEncode(coreBundle))).toString();

    final installed = await repo.installFromBundle(
      coreBundle,
      bundleSha256: bundleSha,
    );
    expect(installed, isNotNull);
    expect(installed!.isMortise, isTrue);
    expect(installed.verifiedBundle, bundleSha);
    expect(
      await repo.verifyManagedPluginIntegrity('mortise.school-theme', bundleSha),
      isTrue,
    );

    // Tamper with archive on disk -> integrity check fails and scan drops it.
    final b64File = File('${installed.sourceDir}/package.mortise.b64');
    await b64File.writeAsString(' ', mode: FileMode.append);
    expect(
      await repo.verifyManagedPluginIntegrity('mortise.school-theme', bundleSha),
      isFalse,
    );
    expect(await repo.loadDiskPlugins(), isEmpty);
  });

  testWidgets('read-only Mortise slot renders on HomeworkBoard and falls back cleanly on disable', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('zyt_mortise_slot_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final pluginsDir = '${dir.path}/plugins';
    final repo = PluginRepository(pluginsDirProvider: () async => pluginsDir);

    final slotZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.board-banner',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script', 'ui:slots', 'host:read'],
      }),
      'main.js': """
        export default async ({ slots, host, h }) => {
          const count = await host.read('homeworkCount')
          await slots.add('board.top', 'center', h('Container', {
            padding: [14, 8],
            radius: 12,
            color: '#E6F4EA',
          }, h('Text', { text: 'Mortise 只读横幅 · 共 ' + count + ' 项作业', color: '#134E3A', size: 14, weight: 600 })))
        }
      """,
    });

    final db = HomeworkDb.blank().copyWith(
      days: {
        '2027-01-02': {
          'math': const [
            HomeworkItem(
              id: 'm1',
              book: '练习册',
              detail: '第 10 页',
              due: '明早',
              ts: 1700000000,
            ),
          ],
        },
      },
    );
    final hwRepo = _MemHomeworkRepo(dir.path, db);

    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(hwRepo),
        pluginRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await tester.runAsync(() async {
      await repo.importBytes(slotZip, const {});
      await container.read(homeworkControllerProvider.notifier).reloadLocalFromDisk();
      container.read(homeworkControllerProvider.notifier).setDate('2027-01-02');
      await container.read(pluginControllerProvider.notifier).reload();
      final plugin = container
          .read(pluginControllerProvider)
          .plugins
          .firstWhere((p) => p.id == 'mortise.board-banner');
      await container
          .read(pluginControllerProvider.notifier)
          .approvePrivileged(plugin, true);
      // Boot QuickJS-NG inside real async zone before widget pump.
      container.read(mortiseHostProvider);
      await container.read(mortiseHostProvider.notifier).waitForSync();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final mortise = ref.watch(mortiseHostProvider);
            final hw = ref.watch(homeworkControllerProvider);
            return MaterialApp(
              theme: AppTheme.forPack(ThemePack.builtIns.first),
              home: MortiseScope(
                kernel: mortise.kernel,
                child: Scaffold(
                  body: HomeworkBoard(
                    db: hw.db,
                    activeDate: hw.activeDate,
                    previewScale: 1.0,
                    onOpenSubject: (_) {},
                    onOpenRingPicker: () {},
                    onCopyYesterday: () {},
                    onOpenOverview: () {},
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mortise 只读横幅 · 共 1 项作业'), findsOneWidget);
    expect(find.text('练习册'), findsOneWidget);

    // Disable -> Mortise slot disappears and standard board remains intact.
    await tester.runAsync(() async {
      await container
          .read(pluginControllerProvider.notifier)
          .setPluginEnabled('mortise.board-banner', false);
      await container.read(mortiseHostProvider.notifier).waitForSync();
    });
    await tester.pumpAndSettle();

    expect(find.text('Mortise 只读横幅 · 共 1 项作业'), findsNothing);
    expect(find.text('练习册'), findsOneWidget);
  });

  for (final size in const [Size(1366, 768), Size(1920, 1080)]) {
    for (final themeId in const ['light', 'dark']) {
      testWidgets(
        'M3 plugin settings page renders cleanly with no hero card or overflow (${size.width.toInt()}x${size.height.toInt()} $themeId)',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final hwRepo = _MemHomeworkRepo(
            '',
            HomeworkDb.blank().copyWith(
              prefs: HomeworkDb.blank().prefs.copyWith(theme: themeId),
            ),
          );
          final container = ProviderContainer(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(hwRepo),
              pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            ],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: AppTheme.build(themeId),
                home: const Scaffold(
                  body: SettingsDialog(initialTab: 9),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(PluginSettingsSection), findsOneWidget);
          expect(find.text('TypeScript 插件扩展中心'), findsNothing);
          expect(find.text('Mortise 插件中心'), findsNothing);
          expect(find.text('信息胶囊 0'), findsNothing);
          expect(find.text('导入扩展'), findsOneWidget);
          expect(find.byType(MortiseBrandMark), findsOneWidget);
          expect(find.text('powered by mortise'), findsOneWidget);
          expect(find.text('.mortise · .ztp'), findsNothing);
          expect(find.text('ZYP.MORTISE'), findsNothing);

          // Verify bottom-left alignment of Mortise brand footer inside the dialog workspace.
          final footerRect = tester.getRect(
            find.byKey(const ValueKey<String>('mortise-powered-by-footer')),
          );
          final markRect = tester.getRect(find.byType(MortiseBrandMark));
          final sectionRect = tester.getRect(find.byType(PluginSettingsSection));
          expect(markRect.left - sectionRect.left, lessThan(24));
          expect(sectionRect.bottom - footerRect.bottom, lessThan(24));
        },
      );
    }
  }

  test('Mortise full ZTP/ZYP capability bridge: permissions, KV, fetch allowlist, mutations, hooks, sync & revocation', () async {
    final dir = await Directory.systemTemp.createTemp('zyt_mortise_caps_');
    addTearDown(() => dir.delete(recursive: true));
    final pluginsDir = '${dir.path}/plugins';
    final repo = PluginRepository(pluginsDirProvider: () async => pluginsDir);

    // 1. Reject Mortise package trying to claim runtime:node in assets/zuoyetie.json
    final forbiddenNodeZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.bad-node',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script'],
        'assets': ['assets/zuoyetie.json'],
      }),
      'main.js': 'export default async () => {}\n',
      'assets/zuoyetie.json': jsonEncode({
        'name': '非法 Node 声明',
        'permissions': ['runtime:node'],
      }),
    });
    final rejectedImport = await repo.importBytes(forbiddenNodeZip, const {});
    expect(rejectedImport, isNull);

    // 2. Full-capability Mortise package with assets/zuoyetie.json + assets/theme.json
    final fullZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.full-bridge',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': [
          'script',
          'theme:write',
          'storage:kv',
          'net:fetch',
          'ui:slots',
          'host:read',
          'host:command',
        ],
        'domains': ['allowed.example.com'],
        'assets': ['assets/zuoyetie.json', 'assets/theme.json'],
      }),
      'assets/zuoyetie.json': jsonEncode({
        'name': '全能力桥接测试',
        'author': '测试作者',
        'description': '覆盖读写、钩子、同步、存储、网络与槽位',
        'icon': 'star',
        'permissions': [
          'homework:read',
          'homework:write',
          'subjects:read',
          'checkin:read',
          'checkin:write',
          'settings:register',
          'settings:read',
          'ui:notify',
          'ui:override',
          'clipboard:write',
          'hooks:listen',
          'hooks:intercept',
          'sync:provider',
          'theme:read',
          'dock:page',
          'board:widget',
        ],
        'settings': [
          {
            'key': 'greeting',
            'type': 'text',
            'label': '问候语',
            'defaultValue': '你好 Mortise',
          },
        ],
        'hooks': [
          {
            'id': 'guard-hw',
            'event': 'homework.beforeAdd',
            'mode': 'before',
            'priority': 80,
          },
          {
            'id': 'watch-hw',
            'event': 'homework.afterAdd',
            'mode': 'after',
          },
        ],
        'syncProviders': [
          {
            'id': 'custom-cloud',
            'name': 'Mortise 测试同步源',
            'testAction': 'sync.test',
            'pushAction': 'sync.push',
            'pullAction': 'sync.pull',
          },
        ],
      }),
      'assets/theme.json': jsonEncode({
        'schema': 1,
        'id': 'mortise-rich-theme',
        'name': '全能力主题',
        'base': 'light',
        'colors': {
          'surface': '#FFF9F4',
          'primary': '#AB2839',
          'onSurface': '#382425',
        },
      }),
      'main.js': """
        export default async ({ host, kv, events, slots, fetch, h }) => {
          await host.command('zuoyetie.registerHandlers', {
            actions: ['runProbe', 'sync.test', 'sync.push', 'sync.pull'],
            hooks: ['homework.beforeAdd'],
          });
          await slots.add('titleBar.trailing', 'center', h('Text', { text: 'M-TITLE-BADGE' }));
          await slots.add('override.boardEmpty', 'replace', h('Text', { text: 'M-CUSTOM-EMPTY' }));

          events.on('zuoyetie:hook:after:mortise.full-bridge', async (ev) => {
            await kv.set('lastAfterEvent', ev.event);
          });

          events.on('zuoyetie:request:mortise.full-bridge', async (req) => {
            if (req.kind === 'hook:before' && req.event === 'homework.beforeAdd') {
              const book = req.payload?.params?.data?.book || '';
              if (book === 'FORBIDDEN') {
                await host.command('zuoyetie.reply', {
                  requestId: req.requestId,
                  result: { allow: false, rejectTitle: 'Mortise 拦截', rejectMessage: '禁止添加违禁书目' },
                });
                return;
              }
              await host.command('zuoyetie.reply', {
                requestId: req.requestId,
                result: { allow: true },
              });
              return;
            }
            if (req.kind === 'action' && req.actionId === 'runProbe') {
              const hw = await host.read('homework');
              const ck = await host.read('checkin');
              const ctx = await host.read('context');
              const settings = await host.read('settings');
              await kv.set('probeGreeting', settings.greeting);
              const kvVal = await kv.get('probeGreeting');
              await host.command('clipboard.write', 'CLIP:' + kvVal);
              await host.command('ui.notify', '探测成功');
              await host.command('homework.add', { subjectId: 'math', book: 'Mortise作业本', detail: 'P1-3' });
              await host.command('checkin.mutate', { op: 'toggleLeave', seat: 5 });
              const allowedRes = await fetch('https://allowed.example.com/ping');
              let blockedFetchFailed = false;
              try {
                await fetch('https://evil.example.org/steal');
              } catch (_) {
                blockedFetchFailed = true;
              }
              await host.command('zuoyetie.reply', {
                requestId: req.requestId,
                result: {
                  notice: 'OK:' + Object.keys(hw).length + ':' + ck.seatCount + ':' + ctx.theme + ':' + allowedRes.status + ':' + blockedFetchFailed,
                },
              });
              return;
            }
            if (req.kind === 'action' && req.actionId === 'sync.test') {
              await host.command('zuoyetie.reply', {
                requestId: req.requestId,
                result: { notice: 'Mortise 同步连通', syncResult: { ok: true } },
              });
              return;
            }
            if (req.kind === 'action' && req.actionId === 'sync.pull') {
              await host.command('zuoyetie.reply', {
                requestId: req.requestId,
                result: {
                  notice: '已拉取',
                  syncResult: {
                    ok: true,
                    days: {
                      '2027-01-02': {
                        english: [
                          { id: 'sync-1', book: '英语同步卷', detail: 'Unit 1', due: '明早', ts: 1700000100 },
                        ],
                      },
                    },
                  },
                },
              });
            }
          });
        };
      """,
    });

    final imported = await repo.importBytes(fullZip, const {});
    expect(imported, isNotNull);
    expect(imported!.name, '全能力桥接测试');
    expect(imported.mortise!.themePack?.name, '全能力主题');
    expect(imported.syncProviders.length, 1);
    expect(imported.hooks.length, 2);

    String? copiedText;
    final notices = <String>[];
    final fetchedUrls = <String>[];
    final hwRepo = _MemHomeworkRepo(dir.path);

    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(hwRepo),
        pluginRepositoryProvider.overrideWithValue(repo),
        mortiseClipboardWriterProvider.overrideWithValue((t) async {
          copiedText = t;
        }),
        mortiseFetchProvider.overrideWithValue((uri) async {
          fetchedUrls.add(uri.toString());
          return (status: 200, body: '{"pong":true}');
        }),
      ],
    );
    addTearDown(container.dispose);

    await container.read(homeworkControllerProvider.notifier).reloadLocalFromDisk();
    container.read(homeworkControllerProvider.notifier).setDate('2027-01-02');
    await container.read(pluginControllerProvider.notifier).reload();
    container.read(mortiseHostProvider);
    final noticeSub = container
        .read(mortiseHostProvider.notifier)
        .notices
        .listen(notices.add);
    addTearDown(noticeSub.cancel);
    await container.read(mortiseHostProvider.notifier).waitForSync();

    // Unapproved: theme, syncProviders, and runtime must stay inactive.
    expect(container.read(mortiseHostProvider).themePack, isNull);
    expect(container.read(pluginControllerProvider).syncProviders, isEmpty);

    // Approve digest -> full ThemePack + QuickJS isolate activate.
    final plugin = container
        .read(pluginControllerProvider)
        .plugins
        .firstWhere((p) => p.id == 'mortise.full-bridge');
    await container
        .read(pluginControllerProvider.notifier)
        .approvePrivileged(plugin, true);
    await container.read(mortiseHostProvider.notifier).waitForSync();

    expect(container.read(mortiseHostProvider).themePack?.name, '全能力主题');
    expect(container.read(pluginControllerProvider).syncProviders.length, 1);

    // Execute probe action across read/KV/clipboard/notify/homework:write/checkin:write/net:fetch allowlist.
    final probeRes = await container
        .read(pluginControllerProvider.notifier)
        .runAction(
          plugin: plugin,
          actionId: 'runProbe',
          db: container.read(homeworkControllerProvider).db,
          activeDate: '2027-01-02',
        );
    expect(probeRes.isError, isFalse, reason: probeRes.notice);
    expect(probeRes.notice, contains(':200:true'));
    expect(copiedText, 'CLIP:你好 Mortise');
    expect(fetchedUrls, ['https://allowed.example.com/ping']);
    expect(notices.any((m) => m.contains('探测成功')), isTrue);
    expect(
      container
          .read(homeworkControllerProvider)
          .db
          .dayMap('2027-01-02')['math']
          ?.any((it) => it.book == 'Mortise作业本'),
      isTrue,
    );
    expect(
      container
          .read(homeworkControllerProvider)
          .db
          .checkin
          .recordFor('2027-01-02')
          .leaveSeats,
      contains(5),
    );
    expect(
      container.read(pluginControllerProvider).storageFor(plugin)['probeGreeting'],
      '你好 Mortise',
    );

    // Verify before* interceptor hook rejects FORBIDDEN and allows normal book.
    final rejectedHook = await container
        .read(pluginControllerProvider.notifier)
        .runBeforeHook(
          event: 'homework.beforeAdd',
          payload: const {'book': 'FORBIDDEN'},
          db: container.read(homeworkControllerProvider).db,
          activeDate: '2027-01-02',
        );
    expect(rejectedHook.allow, isFalse);
    expect(rejectedHook.rejectTitle, 'Mortise 拦截');

    final allowedHook = await container
        .read(pluginControllerProvider.notifier)
        .runBeforeHook(
          event: 'homework.beforeAdd',
          payload: const {'book': '数学练习册'},
          db: container.read(homeworkControllerProvider).db,
          activeDate: '2027-01-02',
        );
    expect(allowedHook.allow, isTrue);

    // Verify after* lifecycle hook reaches QuickJS-NG and persists KV.
    await container
        .read(pluginControllerProvider.notifier)
        .emitAfterHook(
          event: 'homework.afterAdd',
          payload: const {'book': '数学练习册'},
          db: container.read(homeworkControllerProvider).db,
          activeDate: '2027-01-02',
        );
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(
      container.read(pluginControllerProvider).storageFor(plugin)['lastAfterEvent'],
      'homework.afterAdd',
    );

    // Verify custom sync:provider test & pull via Mortise QuickJS-NG.
    final syncEntry = container.read(pluginControllerProvider).syncProviders.first;
    final syncTest = await container
        .read(pluginControllerProvider.notifier)
        .runSyncProvider(
          entry: syncEntry,
          operation: 'test',
          db: container.read(homeworkControllerProvider).db,
          activeDate: '2027-01-02',
        );
    expect(syncTest.isError, isFalse);
    final syncPull = await container
        .read(pluginControllerProvider.notifier)
        .runSyncProvider(
          entry: syncEntry,
          operation: 'pull',
          db: container.read(homeworkControllerProvider).db,
          activeDate: '2027-01-02',
        );
    expect(syncPull.isError, isFalse, reason: syncPull.notice);
    expect(
      container
          .read(homeworkControllerProvider)
          .db
          .dayMap('2027-01-02')['english']
          ?.any((it) => it.book == '英语同步卷'),
      isTrue,
    );

    // Revoke consent -> theme, slots, sync providers immediately deactivated.
    await container
        .read(pluginControllerProvider.notifier)
        .approvePrivileged(plugin, false);
    await container.read(mortiseHostProvider.notifier).waitForSync();
    expect(container.read(mortiseHostProvider).themePack, isNull);
    expect(container.read(mortiseHostProvider).activeIds, isEmpty);
    expect(container.read(pluginControllerProvider).syncProviders, isEmpty);
  });

  testWidgets('Mortise UI slots & overrides mount across PluginSlotHost/PluginOverrideHost and board.center wraps cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final dir = Directory.systemTemp.createTempSync('zyt_mortise_ui_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = PluginRepository(pluginsDirProvider: () async => '${dir.path}/plugins');

    final uiZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.center-and-slots',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script', 'ui:slots', 'host:read'],
        'assets': ['assets/zuoyetie.json'],
      }),
      'assets/zuoyetie.json': jsonEncode({
        'name': '全槽位与中心卡测试',
        'permissions': ['ui:override'],
      }),
      'main.js': """
        export default async ({ slots, h }) => {
          await slots.add('titleBar.trailing', 'center', h('Text', { text: 'M-SLOT-TITLE' }));
          await slots.add('board.center', 'center', h('Text', { text: 'M-BOARD-CENTER-2027' }));
          await slots.add('override.aiOrderCard', 'replace', h('Text', { text: 'M-OVERRIDE-AI' }));
        };
      """,
    });

    final db = HomeworkDb.blank().copyWith(
      days: {
        '2027-01-02': {
          'chinese': const [HomeworkItem(id: 'c1', book: '语文练习', detail: 'P1', due: '明早', ts: 1)],
          'math': const [HomeworkItem(id: 'm1', book: '数学练习', detail: 'P2', due: '明早', ts: 2)],
          'english': const [HomeworkItem(id: 'e1', book: '英语练习', detail: 'P3', due: '明早', ts: 3)],
          'physics': const [HomeworkItem(id: 'p1', book: '物理练习', detail: 'P4', due: '明早', ts: 4)],
        },
      },
    );
    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(dir.path, db)),
        pluginRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await tester.runAsync(() async {
      await repo.importBytes(uiZip, const {});
      await container.read(homeworkControllerProvider.notifier).reloadLocalFromDisk();
      container.read(homeworkControllerProvider.notifier).setDate('2027-01-02');
      await container.read(pluginControllerProvider.notifier).reload();
      final plugin = container
          .read(pluginControllerProvider)
          .plugins
          .firstWhere((p) => p.id == 'mortise.center-and-slots');
      await container
          .read(pluginControllerProvider.notifier)
          .approvePrivileged(plugin, true);
      container.read(mortiseHostProvider);
      await container.read(mortiseHostProvider.notifier).waitForSync();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final mortise = ref.watch(mortiseHostProvider);
            final hw = ref.watch(homeworkControllerProvider);
            return MaterialApp(
              theme: AppTheme.forPack(ThemePack.builtIns.first),
              home: MortiseScope(
                kernel: mortise.kernel,
                child: Scaffold(
                  body: Column(
                    children: [
                      const PluginSlotHost(slot: 'titleBar.trailing', axis: Axis.horizontal),
                      const PluginOverrideHost(
                        target: 'aiOrderCard',
                        fallback: Text('ORIGINAL-AI'),
                      ),
                      Expanded(
                        child: HomeworkBoard(
                          db: hw.db,
                          activeDate: hw.activeDate,
                          previewScale: 1.0,
                          onOpenSubject: (_) {},
                          onOpenRingPicker: () {},
                          onCopyYesterday: () {},
                          onOpenOverview: () {},
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('M-SLOT-TITLE'), findsOneWidget);
    expect(find.text('M-OVERRIDE-AI'), findsOneWidget);
    expect(find.text('ORIGINAL-AI'), findsNothing);
    expect(find.text('M-BOARD-CENTER-2027'), findsOneWidget);
    expect(find.text('语文练习'), findsOneWidget);
    expect(find.text('物理练习'), findsOneWidget);

    // Disable -> all slots, overrides, and board.center fall back cleanly.
    await tester.runAsync(() async {
      await container
          .read(pluginControllerProvider.notifier)
          .setPluginEnabled('mortise.center-and-slots', false);
      await container.read(mortiseHostProvider.notifier).waitForSync();
    });
    await tester.pumpAndSettle();

    expect(find.text('M-SLOT-TITLE'), findsNothing);
    expect(find.text('M-OVERRIDE-AI'), findsNothing);
    expect(find.text('ORIGINAL-AI'), findsOneWidget);
    expect(find.text('M-BOARD-CENTER-2027'), findsNothing);
  });

  testWidgets('Mortise 2027 New Year countdown widget supports ThemeCanvas, embedded image assets, live settings, zero-state & disable fallback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final dir = Directory.systemTemp.createTempSync('zyt_mortise_ny2027_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = PluginRepository(pluginsDirProvider: () async => '${dir.path}/plugins');

    // Minimal valid 1x1 transparent PNG to verify binary asset rendering in QuickJS-NG
    final pngBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    );
    final entries = <String, Uint8List>{
      'manifest.json': Uint8List.fromList(utf8.encode(jsonEncode({
        'id': 'mortise.ny2027-test',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script', 'theme:write', 'ui:slots', 'ui:motion', 'host:read'],
        'assets': ['assets/theme.json', 'assets/zuoyetie.json', 'assets/art0.png'],
      }))),
      'assets/theme.json': Uint8List.fromList(utf8.encode(jsonEncode({
        'schema': 1,
        'id': 'ny2027-dawn-test',
        'name': '晨光序 · 2027',
        'base': 'light',
        'colors': {
          'surface': '#FFF9F4',
          'primary': '#AB2839',
          'onSurface': '#382425',
        },
        'canvas': {
          'width': 1920,
          'height': 1080,
          'back': [
            {'type': 'rect', 'x': 0, 'y': 0, 'width': 1920, 'height': 1080, 'fill': '#FFF8F2'},
          ],
        },
      }))),
      'assets/zuoyetie.json': Uint8List.fromList(utf8.encode(jsonEncode({
        'name': '晨光序 · 2027 (Mortise)',
        'permissions': ['settings:register'],
        'settings': [
          {
            'key': 'targetDate',
            'type': 'text',
            'label': '目标时刻',
            'defaultValue': '2099-01-01T00:00:00+08:00',
          },
        ],
      }))),
      'assets/art0.png': pngBytes,
      'main.js': Uint8List.fromList(utf8.encode("""
        export default async ({ h, slots, host, events, signal }) => {
          const init = (await host.read('settings')) || {};
          const target = signal(Date.parse(init.targetDate || '2099-01-01T00:00:00+08:00'));
          events.on('zuoyetie:settings:mortise.ny2027-test', (next) => {
            if (next && next.targetDate) target.value = Date.parse(next.targetDate);
          });
          await slots.add('board.center', 'center', () => {
            const left = Math.max(0, target.value - Date.now());
            return h('Column', { main: 'center', cross: 'center', gap: 6 },
              h('Image', { asset: 'assets/art0.png', width: 24, height: 24 }),
              h('Text', { text: left > 0 ? '距离 2027' : '2027 元旦快乐', size: 20, weight: 800, color: '#AB2839' }),
              h('Text', { text: '愿今年 草稿纸算第一遍就对', size: 15, color: '#382425' })
            );
          });
        };
      """)),
    };

    // Pack stored ZIP (method 0) with binary asset support
    final body = BytesBuilder(copy: false);
    final central = BytesBuilder(copy: false);
    var count = 0;
    for (final e in entries.entries) {
      final nameBytes = Uint8List.fromList(utf8.encode(e.key));
      final data = e.value;
      final checksum = PluginArchive.crc32(data);
      final localOffset = body.length;
      final lh = ByteData(30)
        ..setUint32(0, 0x04034b50, Endian.little)
        ..setUint16(4, 20, Endian.little)
        ..setUint16(8, 0, Endian.little)
        ..setUint16(12, 33, Endian.little)
        ..setUint32(14, checksum, Endian.little)
        ..setUint32(18, data.length, Endian.little)
        ..setUint32(22, data.length, Endian.little)
        ..setUint16(26, nameBytes.length, Endian.little);
      final lhBytes = lh.buffer.asUint8List();
      body
        ..add(lhBytes)
        ..add(nameBytes)
        ..add(data);
      final ch = ByteData(46)
        ..setUint32(0, 0x02014b50, Endian.little)
        ..setUint16(4, 20, Endian.little);
      final chBytes = ch.buffer.asUint8List();
      chBytes.setRange(6, 30, lhBytes, 4);
      ch.setUint32(42, localOffset, Endian.little);
      central
        ..add(chBytes)
        ..add(nameBytes);
      count++;
    }
    final cdOffset = body.length;
    final cdBytes = central.takeBytes();
    body.add(cdBytes);
    final eocd = ByteData(22)
      ..setUint32(0, 0x06054b50, Endian.little)
      ..setUint16(8, count, Endian.little)
      ..setUint16(10, count, Endian.little)
      ..setUint32(12, cdBytes.length, Endian.little)
      ..setUint32(16, cdOffset, Endian.little);
    body.add(eocd.buffer.asUint8List());
    final nyZip = body.takeBytes();

    final db = HomeworkDb.blank().copyWith(
      days: {
        '2027-01-02': {
          'chinese': const [HomeworkItem(id: 'c1', book: '同步学与练', detail: 'P86', due: '明早', ts: 1)],
          'physics': const [HomeworkItem(id: 'p1', book: '优化学案', detail: 'P73', due: '明早', ts: 2)],
          'math': const [HomeworkItem(id: 'm1', book: '校本作业', detail: 'P64', due: '明早', ts: 3)],
          'english': const [HomeworkItem(id: 'e1', book: '阳光课堂', detail: 'U5', due: '明早', ts: 4)],
        },
      },
    );
    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(dir.path, db)),
        pluginRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await tester.runAsync(() async {
      final imported = await repo.importBytes(nyZip, const {});
      expect(imported, isNotNull);
      expect(imported!.mortise!.themePack?.canvas, isNotNull);
      await container.read(homeworkControllerProvider.notifier).reloadLocalFromDisk();
      container.read(homeworkControllerProvider.notifier).setDate('2027-01-02');
      await container.read(pluginControllerProvider.notifier).reload();
      final plugin = container
          .read(pluginControllerProvider)
          .plugins
          .firstWhere((p) => p.id == 'mortise.ny2027-test');
      await container
          .read(pluginControllerProvider.notifier)
          .approvePrivileged(plugin, true);
      container.read(mortiseHostProvider);
      await container.read(mortiseHostProvider.notifier).waitForSync();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            final mortise = ref.watch(mortiseHostProvider);
            final hw = ref.watch(homeworkControllerProvider);
            return MaterialApp(
              theme: AppTheme.forPack(mortise.themePack ?? ThemePack.builtIns.first),
              home: MortiseScope(
                kernel: mortise.kernel,
                child: Scaffold(
                  body: HomeworkBoard(
                    db: hw.db,
                    activeDate: hw.activeDate,
                    previewScale: 1.0,
                    onOpenSubject: (_) {},
                    onOpenRingPicker: () {},
                    onCopyYesterday: () {},
                    onOpenOverview: () {},
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(mortiseHostProvider).themePack?.canvas, isNotNull);
    expect(find.text('距离 2027'), findsOneWidget);
    expect(find.text('愿今年 草稿纸算第一遍就对'), findsOneWidget);
    expect(find.byType(Image), findsAtLeastNWidgets(1));

    // Switch targetDate to past -> live settings event pushes midnight zero-state immediately.
    await tester.runAsync(() async {
      await container
          .read(pluginControllerProvider.notifier)
          .updatePluginSetting('mortise.ny2027-test', 'targetDate', '2020-01-01T00:00:00+08:00');
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pumpAndSettle();
    expect(find.text('2027 元旦快乐'), findsOneWidget);

    // Disable -> theme pack & board.center revert cleanly to standard board.
    await tester.runAsync(() async {
      await container
          .read(pluginControllerProvider.notifier)
          .setPluginEnabled('mortise.ny2027-test', false);
      await container.read(mortiseHostProvider.notifier).waitForSync();
    });
    await tester.pumpAndSettle();
    expect(container.read(mortiseHostProvider).themePack, isNull);
    expect(find.text('2027 元旦快乐'), findsNothing);
    expect(find.text('同步学与练'), findsOneWidget);
  });

  test('v2.1.0 regressions: pre-stage validation rejects wildcard net:fetch and leaves zero files on disk', () async {
    final dir = await Directory.systemTemp.createTemp('zyt_v21_reg_');
    addTearDown(() => dir.delete(recursive: true));
    final pluginsDir = '${dir.path}/plugins';
    final repo = PluginRepository(pluginsDirProvider: () async => pluginsDir);

    // net:fetch without explicit domains allowlist MUST be rejected before creating any folder on disk
    final wildcardNetZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.wildcard-net',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script', 'net:fetch'],
      }),
      'main.js': 'export default async () => {}\n',
    });
    expect(await repo.importBytes(wildcardNetZip, const {}), isNull);
    expect(Directory('$pluginsDir/mortise.wildcard-net').existsSync(), isFalse);

    // Forbidden runtime:node in assets/zuoyetie.json MUST be rejected before creating any folder on disk
    final forbiddenNodeZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.bad-node',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script'],
        'assets': ['assets/zuoyetie.json'],
      }),
      'main.js': 'export default async () => {}\n',
      'assets/zuoyetie.json': jsonEncode({
        'name': 'Bad Node',
        'permissions': ['runtime:node'],
      }),
    });
    expect(await repo.importBytes(forbiddenNodeZip, const {}), isNull);
    expect(Directory('$pluginsDir/mortise.bad-node').existsSync(), isFalse);
  });

  test('v2.1.0 regressions: uninstalling Mortise extension erases stale in-memory KV storage', () async {
    final dir = await Directory.systemTemp.createTemp('zyt_v21_kv_');
    addTearDown(() => dir.delete(recursive: true));
    final pluginsDir = '${dir.path}/plugins';
    final repo = PluginRepository(pluginsDirProvider: () async => pluginsDir);

    final kvZip = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'id': 'mortise.kv-cleanup',
        'version': '0.1.1',
        'main': 'main.js',
        'permissions': ['script', 'storage:kv'],
      }),
      'main.js': '''
export default async ({ kv }) => {
  await kv.set('counter', 42);
}
''',
    });
    await repo.importBytes(kvZip, const {});

    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(dir.path)),
        pluginRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await container.read(pluginControllerProvider.notifier).reload();
    final plugin = container
        .read(pluginControllerProvider)
        .plugins
        .firstWhere((p) => p.id == 'mortise.kv-cleanup');
    await container.read(pluginControllerProvider.notifier).approvePrivileged(plugin, true);
    container.read(mortiseHostProvider);
    await container.read(mortiseHostProvider.notifier).waitForSync();
    final kernel = container.read(mortiseHostProvider).kernel;
    expect(kernel.storage['mortise.kv-cleanup']?['counter'], 42);

    // Uninstall -> kernel storage for this extension must be erased cleanly.
    await container.read(pluginControllerProvider.notifier).removePlugin(plugin.id);
    await container.read(mortiseHostProvider.notifier).waitForSync();
    expect(kernel.storage['mortise.kv-cleanup'], isNull);
  });

  testWidgets('deprecated legacy .ztp banner renders in PluginSettingsSection and cleans up on tap', (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dir = await tester.runAsync(() => Directory.systemTemp.createTemp('zyt_legacy_banner_'));
    addTearDown(() => dir!.delete(recursive: true));
    final pluginsDir = '${dir!.path}/plugins';
    final legacyDir = Directory('$pluginsDir/old.ztp-demo');
    await tester.runAsync(() async {
      await legacyDir.create(recursive: true);
      await File('${legacyDir.path}/manifest.json').writeAsString(
        jsonEncode({'schemaVersion': 3, 'id': 'old.ztp-demo', 'name': '旧版倒计时', 'version': '1.0.0'}),
      );
    });

    final repo = PluginRepository(pluginsDirProvider: () async => pluginsDir);
    final container = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(dir.path)),
        pluginRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    await tester.runAsync(() => container.read(pluginControllerProvider.notifier).reload());
    expect(container.read(pluginControllerProvider).deprecatedLegacyPlugins, hasLength(1));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.build('light'),
          home: const Scaffold(body: PluginSettingsSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('旧版 .ztp 插件'), findsOneWidget);
    expect(find.textContaining('旧版倒计时'), findsOneWidget);
    expect(find.text('清理残留'), findsOneWidget);

    final removed = await tester.runAsync(
      () => container
          .read(pluginControllerProvider.notifier)
          .removeAllDeprecatedLegacyPlugins(),
    );
    expect(removed, 1);
    await tester.pumpAndSettle();

    expect(container.read(pluginControllerProvider).deprecatedLegacyPlugins, isEmpty);
    expect(find.text('清理残留'), findsNothing);
    expect(legacyDir.existsSync(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ZuoyetieSplashOverlay shows HidaTerm, Mortise and Flutter branding in default & custom modes across light/dark/narrow', (tester) async {
    for (final themeName in ['light', 'dark']) {
      for (final size in const [Size(1366, 768), Size(1920, 1080), Size(360, 780)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        // 1. Default splash overlay
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(themeName),
            home: MediaQuery(
              data: MediaQueryData(size: size, disableAnimations: true),
              child: Stack(
                children: [
                  ZuoyetieSplashOverlay(
                    isReady: false,
                    onFinished: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('HidaTerm'), findsOneWidget);
        expect(find.text('powered by Mortise'), findsOneWidget);
        expect(find.text('Flutter'), findsOneWidget);
        expect(find.byType(MortiseBrandMark), findsOneWidget);
        expect(find.byType(FlutterBrandMark), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2. Custom splash overlay (bottom white brand bar)
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(themeName),
            home: MediaQuery(
              data: MediaQueryData(size: size, disableAnimations: true),
              child: Stack(
                children: [
                  ZuoyetieSplashOverlay(
                    isReady: false,
                    onFinished: () {},
                    imageUrl: 'http://127.0.0.1:1/test-splash.png',
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('作业帖'), findsOneWidget);
        expect(find.text('HidaTerm'), findsOneWidget);
        expect(find.text('powered by Mortise'), findsOneWidget);
        expect(find.text('Flutter'), findsOneWidget);
        expect(find.byType(MortiseBrandMark), findsOneWidget);
        expect(find.byType(FlutterBrandMark), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
