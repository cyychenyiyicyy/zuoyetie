import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/core/theme/zuoyetie_tokens.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/data/repositories/theme_pack_store.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/presentation/widgets/board/christmas_tree.dart';
import 'package:zuoyetie/presentation/widgets/board/designed_card.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/theme_gallery.dart';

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
          find.byType(ChristmasTree),
          builtIn.tree ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
      final tree = await parse({
        'board': {'layout': 'tree'},
      });
      expect(
        AppTheme.forPack(tree).extension<ZuoyetieTokens>()!.isChristmas,
        isFalse,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: ThemeBoardPreview(pack: tree)),
        ),
      );
      expect(find.byType(ChristmasTree), findsOneWidget);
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
}
