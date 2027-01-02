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

    // Coexistence: legacy .ztp imports into the same directory without clobbering Mortise.
    final legacyZtp = _buildMortiseZip({
      'manifest.json': jsonEncode({
        'schemaVersion': 2,
        'id': 'legacy.hello',
        'name': '旧版插件',
        'version': '1.0.0',
        'permissions': ['dock:button'],
      }),
    });
    final legacyImported = await repo.importBytes(legacyZtp, const {});
    expect(legacyImported, isNotNull);
    expect(legacyImported!.isMortise, isFalse);

    final reloaded = await repo.loadDiskPlugins();
    expect(reloaded.map((p) => p.id), containsAll(['mortise.bamboo-theme', 'legacy.hello']));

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
}
