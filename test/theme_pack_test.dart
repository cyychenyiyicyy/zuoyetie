import 'package:flutter/services.dart' show rootBundle;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/data/repositories/theme_pack_store.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/presentation/widgets/board/canvas_board.dart';
import 'package:zuoyetie/presentation/widgets/board/designed_card.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/theme_gallery.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/theme_preview.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/theme_studio.dart';

Future<ThemePack> parse([Map<String, Object> values = const {}]) =>
    ThemePack.decode(
      utf8.encode(
        jsonEncode({'schema': 1, 'id': 'fog', 'name': '雾凇', ...values}),
      ),
    );

class _Repo extends LocalHomeworkRepository {
  _Repo(this.db);
  HomeworkDb db;
  @override
  Future<HomeworkDb> load() async => db;
  @override
  Future<void> save(HomeworkDb value) async {
    db = value;
  }
}

Future<ProviderContainer> _start(_Repo repo, ThemePackStore store) async {
  final container = ProviderContainer(
    overrides: [
      homeworkRepositoryProvider.overrideWithValue(repo),
      themeStoreProvider.overrideWithValue(store),
      initialThemesProvider.overrideWithValue(await store.load()),
    ],
  );
  addTearDown(container.dispose);
  container.read(homeworkControllerProvider);
  await Future<void>.delayed(Duration.zero);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ThemePack.loadBundled(rootBundle));

  test('documented sample can be imported and edited', () async {
    final guide = await File('docs/theme-packs.md').readAsString();
    final sample = guide.split('```json').last.split('```').first;
    final pack = await ThemePack.decode(utf8.encode(sample));
    expect(pack.canvas!.slots.length, 3);
    expect(pack.canvas!.back.last.animated, isTrue);
    expect(ThemePack.builtIns.map((p) => p.id), contains('christmas'));
  });

  test('portable PNG survives an export and re-import', () async {
    final bytes = await File('assets/icons/icon32.png').readAsBytes();
    final pack = await parse({
      'board': {'png': base64Encode(bytes), 'opacity': 0.7},
    });
    final copy = await ThemePack.decode(pack.encode());
    expect(copy.background, orderedEquals(bytes));
    final tooWide = Uint8List.fromList(bytes);
    ByteData.sublistView(tooWide).setUint32(16, 4097);
    await expectLater(
      parse({
        'board': {'png': base64Encode(tooWide)},
      }),
      throwsFormatException,
    );
  });

  test('invalid packages never silently degrade into other themes', () async {
    for (final bad in <Map<String, Object>>[
      {'id': 'christmas'},
      {'id': '../trash'},
      {'id': 'winter'},
      {'schema': 2},
      {'name': ''},
      {
        'colors': {'primary': 'red'},
      },
      {
        'colors': {'primray': '#123456'},
      },
      {
        'board': {'png': 'aW1hZ2U='},
      },
      {
        'board': {'layout': 'script'},
      },
      {
        'parts': {
          'title': {'size': 5},
        },
      },
      {
        'card': {'radius': -1},
      },
      {
        'subjects': {
          'math': {'fill': true},
        },
      },
      {'path': 'https://invalid.example/'},
    ]) {
      await expectLater(
        parse(bad),
        throwsFormatException,
        reason: bad.toString(),
      );
    }
    await expectLater(
      ThemePack.decode(Uint8List(ThemePack.maxBytes + 1)),
      throwsFormatException,
    );
    await expectLater(
      ThemePack.decode(utf8.encode('{')),
      throwsFormatException,
    );
  });

  test(
    'sample resolves subject > card > studio and preserves personal settings',
    () async {
      final pack = await ThemePack.decode(
        await File('docs/sea-glass.zytheme').readAsBytes(),
      );
      final style = CardStyle.defaultStyle.change('radius', 2);
      final math = pack.styleFor('math', style);
      expect(math.radius, 24);
      expect(math.accent, 0xff225b96);
      expect(pack.styleFor('other', style).accent, 0xff006978);
      expect(math.elements[CardPart.title]!.size, 1.28);
      expect(style.radius, 2);
      expect(
        UserPrefs.fromJson(UserPrefs(theme: pack.id).toJson()).theme,
        pack.id,
      );
      expect(
        AppTheme.forPack(pack).colorScheme.primary,
        const Color(0xff006978),
      );
    },
  );

  test('install, replace in place, restart, cycle and uninstall', () async {
    final dir = await Directory.systemTemp.createTemp('zytheme');
    final store = ThemePackStore(dir.path);
    final repo = _Repo(const HomeworkDb(prefs: UserPrefs(theme: 'missing')));
    final container = await _start(repo, store);
    expect(container.read(homeworkControllerProvider).db.prefs.theme, 'light');
    final ctrl = container.read(homeworkControllerProvider.notifier);
    final pack = await parse();
    await ctrl.manageTheme(pack);
    expect(repo.db.prefs.theme, 'fog');
    final replacement = await parse({'base': 'dark', 'version': '2'});
    await ctrl.manageTheme(replacement);
    expect(container.read(themeLibraryProvider).length, 4);
    expect(AppTheme.forPack(replacement).brightness, Brightness.dark);
    expect(AppTheme.forPack(pack).brightness, Brightness.light);
    final broken = File('${store.directory.path}/theme-bad.zytheme');
    await broken.writeAsString('[');
    final next = await _start(repo, store);
    expect(next.read(themeLibraryProvider).last.version, '2');
    expect(next.read(homeworkControllerProvider).db.prefs.theme, 'fog');
    final actions = next.read(homeworkControllerProvider.notifier);
    await actions.cycleTheme();
    expect(repo.db.prefs.theme, 'light');
    await actions.setTheme('christmas');
    await actions.cycleTheme();
    expect(repo.db.prefs.theme, 'fog');
    await actions.manageTheme(replacement, remove: true);
    expect(repo.db.prefs.theme, 'light');
    expect(await store.load(), isEmpty);
    await broken.delete();
  });

  test('central lock blocks install, removal and cycling', () async {
    final store = ThemePackStore(
      (await Directory.systemTemp.createTemp('zylock')).path,
    );
    final repo = _Repo(
      const HomeworkDb(
        control: CentralControlConfig(
          enrolled: true,
          deviceToken: 'test',
          serverUrl: 'https://invalid.example',
          effectivePolicy: CentralPolicy(lockTheme: true),
        ),
      ),
    );
    final container = await _start(repo, store);
    final ctrl = container.read(homeworkControllerProvider.notifier);
    final pack = await parse();
    await expectLater(ctrl.manageTheme(pack), throwsFormatException);
    await expectLater(
      ctrl.manageTheme(pack, remove: true),
      throwsFormatException,
    );
    await ctrl.cycleTheme();
    expect(container.read(homeworkControllerProvider).db.prefs.theme, 'light');
    expect(await store.load(), isEmpty);
  });

  testWidgets(
    'built-in exports use the same renderer with independent layout and chrome',
    (tester) async {
      for (final builtIn in ThemePack.builtIns) {
        final copy = await ThemePack.decode(builtIn.encode(editableCopy: true));
        expect(copy.id, 'my-${builtIn.id}');
        expect(
          AppTheme.forPack(copy).colorScheme,
          AppTheme.build(builtIn.id).colorScheme,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Center(child: ThemeBoardPreview(pack: copy)),
          ),
        );
        expect(
          find.byType(CanvasBoard),
          builtIn.canvas?.placesCards == true ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
      final custom = await tester.runAsync(
        () async =>
            ThemePack.decode(await File('docs/orbital.zytheme').readAsBytes()),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: ThemeBoardPreview(pack: custom!)),
        ),
      );
      expect(find.byType(CanvasBoard), findsOneWidget);
      expect(find.text('数学'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final pack = await tester.runAsync(
        () async => ThemePack.decode(
          await File('docs/sea-glass.zytheme').readAsBytes(),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: ThemeBoardPreview(pack: pack!)),
        ),
      );
      expect(find.byType(DesignedCard), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'gallery wraps on narrow windows and disables changes under policy',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 320,
                  child: ThemeGallery(locked: true, active: 'christmas'),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('暖冬圣诞'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '导入主题包'))
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'freeform art has no holiday vocabulary, rejects unsafe geometry',
    () async {
      final bundled = ThemePack.builtIns.singleWhere(
        (p) => p.id == 'christmas',
      );
      final source = jsonDecode(
        utf8.decode(bundled.encode(editableCopy: true)),
      ) as Map<String, dynamic>;
      expect(source, isNot(contains('tree')));
      final canvas = source['canvas'] as Map<String, dynamic>;
      expect(canvas['back'], isNotEmpty);
      final cardOnly = await parse({
        'canvas': {'slots': canvas['slots']},
      });
      expect(cardOnly.canvas!.back, isEmpty);
      expect(cardOnly.canvas!.placesCards, isTrue);
      final illustrationOnly = await parse({
        'canvas': {'back': canvas['back']},
      });
      expect(illustrationOnly.canvas!.placesCards, isFalse);
      expect(illustrationOnly.canvas!.back.any((l) => l.animated), isTrue);
      for (final bad in [
        {
          'back': [
            {'type': 'tree'},
          ],
        },
        {
          'front': [
            {'type': 'path', 'd': 'M0 0 Q 1 2'},
          ],
        },
        {
          'paper': [
            {
              'type': 'group',
              'repeat': 100,
              'children': [
                {'type': 'rect', 'repeat': 32},
              ],
            },
          ],
        },
        {
          'slots': [
            {'x': 1500, 'width': 500},
          ],
        },
        {
          'overlay': [
            {'type': 'text', 'text': 'ok', 'duration': .1},
          ],
        },
      ]) {
        await expectLater(parse({'canvas': bad}), throwsFormatException);
      }
    },
  );

  testWidgets('studio turns drawn strokes and moved cards into portable data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1150, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final draft = await parse();
    await tester.pumpWidget(MaterialApp(home: ThemeStudio(draft: draft)));
    final brush = find.byKey(const ValueKey('theme-brush'));
    final stroke = await tester.startGesture(tester.getCenter(brush));
    await stroke.moveBy(const Offset(32, 2));
    await stroke.moveBy(const Offset(50, 20));
    await stroke.moveBy(const Offset(22, 41));
    await stroke.up();
    await tester.pumpAndSettle();
    ThemePack current() =>
        tester.widget<ThemeBoardPreview>(find.byType(ThemeBoardPreview)).pack;
    expect(
      current().canvas!.back.single.shape!.getBounds().width,
      greaterThan(0),
    );
    await tester.tap(find.text('卡位'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加卡位'));
    await tester.pumpAndSettle();
    final original = current().canvas!.slots.first;
    await tester.drag(
      find.byKey(const ValueKey('slot-0')),
      const Offset(140, 80),
    );
    await tester.pumpAndSettle();
    final restored = await ThemePack.decode(current().encode());
    expect(restored.canvas!.slots.first.left, greaterThan(original.left));
    expect(restored.canvas!.back.single.shape, isNotNull);
    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    expect(current().canvas!.slots.single, original);
    expect(tester.takeException(), isNull);
  });
}
