import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/presentation/widgets/board/theme_backdrop.dart';
import 'package:zuoyetie/data/plugins/plugin_archive.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/domain/entities/extension_scene.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/presentation/widgets/plugins/extension_board.dart';
import 'package:zuoyetie/presentation/widgets/plugins/extension_surface.dart';

Fields sample([String name = 'focus']) => jsonDecode(
  File('plugins-sdk/examples/$name/manifest.json').readAsStringSync(),
) as Fields;
ZuoyetiePluginManifest? parse(Fields input) =>
    ZuoyetiePluginManifest.tryParseJson(jsonEncode(input));
const dawn = 'newyear-2027-unified';

void main() {
  final directory = Platform.environment['ZYT_SCENE_FIXTURES'];
  if (directory != null) {
    for (final id in ['studio.dawn-2027', 'studio.focus']) {
      test(
        'signed server envelope can be installed and rechecked • $id',
        () async {
          final bundle = jsonDecode(
            File('$directory/$id.bundle.json').readAsStringSync(),
          ) as Fields;
          final dir = await Directory.systemTemp.createTemp('signed_scene_');
          addTearDown(() => dir.delete(recursive: true));
          final repo = PluginRepository(
            pluginsDirProvider: () async => dir.path,
          );
          final sha = bundle['sha256'] as String;
          final p = await repo.installFromBundle(bundle, bundleSha256: sha);
          expect(p?.id, id);
          expect(await repo.verifyManagedPluginIntegrity(id, sha), isTrue);
          final disk = (await repo.loadDiskPlugins()).single;
          expect(disk.verifiedBundle, sha);
          final path = File('${disk.sourceDir}/manifest.json');
          await path.writeAsString(' ', mode: FileMode.append);
          expect(await repo.verifyManagedPluginIntegrity(id, sha), isFalse);
          expect(await repo.loadDiskPlugins(), isEmpty);
        },
      );
    }
  }

  test('named actions cannot borrow privileges and inert attachments cannot carry paths', () {
    final m = sample();
    final e = m['extension'] as Fields;
    final tap = e['views'][0]['taps'][0] as Fields;
    e['commands'] = {
      'start': {'action': 'set', 'key': 'end', 'value': 123},
    };
    e['views'][0]['taps'] = [
      {'command': 'start', 'box': tap['box']},
    ];
    expect(parse(m), isNotNull);
    e['commands']['start']['action'] = 'open';
    expect(parse(m), isNull);
    e['commands']['start']['action'] = 'set';
    e['resources'] = {'../a.svg': 'YQ=='};
    expect(parse(m), isNull);
  });
  test('legacy zyt.scene.1 extensions are retired and never mount in v2.1.0', () {
    final p = parse(sample())!;
    final state = PluginRegistryState(plugins: [p]);
    expect(state.activeExtensions, isEmpty);
    final trusted = state.copyWith(
      settingsMap: {
        p.id: {'__hostPrivilegedVersion': p.approvalKey},
      },
    );
    expect(trusted.activeExtensions, isEmpty);
    final inputs = sceneInputs(p, trusted, const HomeworkDb(), '2026-12-31');
    expect(inputs.keys, isNot(contains('total')));
    expect(inputs.keys, isNot(contains('class')));
    expect(inputs.keys, isNot(contains('weather')));
  });

  test('deny undeclared actions, external scripts, arbitrary opcodes and oversized scenes', () {
    for (final change in <void Function(Fields)>[
      (m) => m['permissions'] = ['ui:slots'],
      (m) => m['permissions'] = ['ui:slots', 'network:fetch'],
      (m) => m['runtimeScript'] = 'main.js',
      (m) => m['extension']['views'][0]['fps'] = 61,
      (m) => m['extension']['views'][0]['taps'][0]['key'] = '__hostNodeVersion',
      (m) => m['extension']['views'][0]['draw'][0]['kind'] = 'web',
      (m) => m['extension']['assets'] = {'a': 'file:///etc'},
      (m) => m['extension']['vars'] = {
        'x': ['eval', '1'],
      },
      (m) => m['extension']['views'][0]['draw'] = List.filled(221, {
        'kind': 'rect',
      }),
      (m) => m['extension']['layout'] = [
        {
          'min': 1,
          'max': 3,
          'card': [0, 0, 1, 1],
        },
      ],
    ]) {
      final m = sample();
      change(m);
      expect(parse(m), isNull);
    }
    expect(
      () => SceneScope({}, {}, fuel: 1).eval(['+', 1, 2]),
      throwsFormatException,
    );
    expect(() => SceneScope({}, {}).number(['/', 1, 0]), throwsFormatException);
  });

  test('layout is authored in the package, disjoint, bounded, with narrow fallback', () {
    final scene = parse(sample(dawn))!.extension!;
    for (var n = 1; n <= 12; n++) {
      final rects = resolveSceneLayout(scene, {}, n, const Size(1800, 900))!;
      expect(rects.length, n + 1);
      expect(rects.last.center, const Offset(.5, .5));
      for (final r in rects) {
        expect(
          rects.where((s) => s != r && s.deflate(.0001).overlaps(r)),
          isEmpty,
        );
      }
    }
    expect(resolveSceneLayout(scene, {}, 6, const Size(460, 900)), isNull);
    final invalid = sample(dawn);
    invalid['extension']['layout'][0]['card'] = [0, 0, 1, 1];
    expect(
      resolveSceneLayout(
        parse(invalid)!.extension!,
        {},
        6,
        const Size(1400, 800),
      ),
      isNull,
    );
  });

  test('midnight, reduced motion, nine synchronized images and wishes', () {
    final plugin = parse(sample(dawn))!, scene = plugin.extension!;
    final vars = sceneInputs(
      plugin,
      const PluginRegistryState(),
      const HomeworkDb(),
      '2026-12-31',
    );
    final epoch = DateTime.utc(2026, 12, 31, 16).millisecondsSinceEpoch;
    Fields frame(int delta) =>
        scene.scope({...vars, 'now': epoch + delta, 'reduce': 1}).values;
    expect(frame(-1)['secs'], 1);
    expect(frame(0)['secs'], 0);
    expect(frame(86400000)['secs'], 0);
    expect(frame(10)['turn'], 1);
    expect(frame(10)['roll'], 1);
    expect(scene.assets.length, 9);
    final index = {
      for (var i = 0; i < 9; i++) (frame(i * 4200)['index'] as num) % 9,
    };
    expect(index.length, 9);
    expect(plugin.toJson()['extension'], scene.source);
  });

  test('legacy .ztp import is rejected and pre-existing disk leftovers are surfaced for cleanup', () async {
    final dir = await Directory.systemTemp.createTemp('scene_test_');
    addTearDown(() => dir.delete(recursive: true));
    final repo = PluginRepository(pluginsDirProvider: () async => dir.path);
    final raw = utf8.encode(jsonEncode(sample(dawn)));
    final bytes = PluginArchive.writeZip({'manifest.json': raw});
    await expectLater(
      repo.importBytes(bytes, {}),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('.mortise'),
        ),
      ),
    );
    expect(await repo.loadDiskPlugins(), isEmpty);

    // Pre-existing v2.0.x legacy folder on disk is never loaded, but listed as deprecated tombstone
    final legacyDir = Directory('${dir.path}/studio.dawn-2027');
    await legacyDir.create(recursive: true);
    await File('${legacyDir.path}/manifest.json').writeAsBytes(raw);
    expect(await repo.loadDiskPlugins(), isEmpty);
    final deprecated = repo.lastDeprecatedLegacyPlugins;
    expect(deprecated, hasLength(1));
    expect(deprecated.single.id, 'studio.dawn-2027');
    expect(
      await repo.removeDiskPlugin(
        deprecated.single.id,
        sourceDir: deprecated.single.sourceDir,
      ),
      isTrue,
    );
    expect(await repo.loadDeprecatedLegacyPlugins(), isEmpty);
  });

  testWidgets(
    'tap emits a finite private KV update and disposal cancels ticks',
    (tester) async {
      final scene = parse(sample())!.extension!;
      dynamic result;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ExtensionSurface(
              scene: scene,
              view: scene.views.single,
              inputs: const {},
              action: (action, key, value) {
                expect(action, 'set');
                expect(key, 'end');
                result = value;
              },
              onFault: () => fail('unexpected fault'),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(ExtensionSurface));
      expect(result, isA<num>());
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'repeated frame stalls switch to reduced motion, a single stall does not',
    (tester) async {
      final m = sample();
      final view = m['extension']['views'][0];
      view['fps'] = 60;
      view['taps'] = [
        {
          'box': [0, 0, 620, 98],
          'action': 'set',
          'key': 'end',
          'value': '@reduce',
        },
      ];
      final scene = parse(m)!.extension!;
      final seen = <dynamic>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: ExtensionSurface(
              scene: scene,
              view: scene.views.single,
              inputs: const {},
              action: (_, _, value) => seen.add(value),
              onFault: () => fail('unexpected fault'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.tap(find.byType(ExtensionSurface));
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await tester.tap(find.byType(ExtensionSurface));
      expect(seen, [0, 1]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'theme animation pauses offstage, resumes and freezes after sustained stalls',
    (tester) async {
      final theme = parse(sample(dawn))!.extension!.theme!;
      final canvas = theme.canvas!;
      Widget board(bool enabled) => MaterialApp(
        theme: AppTheme.forPack(theme),
        home: TickerMode(
          enabled: enabled,
          child: ArtSurface(
            layers: canvas.back,
            view: canvas.size,
            bindings: const {},
          ),
        ),
      );
      await tester.pumpWidget(board(true));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(board(false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(board(true));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      for (var i = 0; i < 23; i++) {
        await tester.pump(const Duration(milliseconds: 160));
      }
      expect(find.byType(ArtSurface), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('bad paint is contained and the native fallback stays visible', (
    tester,
  ) async {
    final m = sample();
    m['extension']['views'][0]['draw'][0]['fill'] = 'invalid';
    final p = parse(m)!;
    final registry = PluginRegistryState(
      plugins: [p],
      settingsMap: {
        p.id: {'__hostPrivilegedVersion': p.approvalKey},
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ExtensionBoard(
          registry: registry,
          controller: PluginController(),
          db: const HomeworkDb(),
          date: '2026-12-31',
          scale: 1,
          open: (_) {},
          readOnly: true,
          fallback: const Text('Board'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Board'), findsOneWidget);
    expect(find.byType(ExtensionSurface), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
