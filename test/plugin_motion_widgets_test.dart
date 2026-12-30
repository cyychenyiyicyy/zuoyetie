import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/plugins/plugin_ui_renderer.dart';

class _MemHwRepo implements HomeworkRepository {
  _MemHwRepo(this._db);
  HomeworkDb _db;
  @override
  Future<HomeworkDb> load() async => _db;
  @override
  Future<void> save(HomeworkDb db) async => _db = db;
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
  _StubPluginRepo() : super(pluginsDirProvider: () async => Directory.systemTemp.path);
  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async => const [];
  @override
  Future<PersistedPluginState> loadState() async => const PersistedPluginState();
  @override
  Future<void> saveState(PersistedPluginState state) async {}
}

Widget _wrapPluginNode(
  PluginUiNode node,
  ZuoyetiePluginManifest plugin, {
  bool disableAnimations = false,
}) {
  final db = HomeworkDb.blank();
  return ProviderScope(
    overrides: [
      homeworkRepositoryProvider.overrideWithValue(_MemHwRepo(db)),
      pluginRepositoryProvider.overrideWithValue(_StubPluginRepo()),
    ],
    child: MaterialApp(
      theme: AppTheme.build('light'),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final ctrl = ref.read(pluginControllerProvider.notifier);
              return SizedBox(
                width: 960,
                child: PluginUiRenderer(
                  node: node,
                  plugin: plugin,
                  controller: ctrl,
                  db: db,
                  activeDate: '2026-12-30',
                  onAction: (_, _) {},
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'countdown style=splitFlap renders title and warm split-flap units cleanly',
    (tester) async {
      final future = DateTime.now().add(
        const Duration(days: 1, hours: 6, minutes: 22, seconds: 15),
      );
      const plugin = ZuoyetiePluginManifest(
        id: 'community.test-motion',
        name: 'Motion Test',
        version: '1.0.0',
        author: 'test',
        permissions: ['ui:slots', 'timer:schedule'],
      );
      final node = PluginUiNode.fromJson({
        'type': 'countdown',
        'props': {
          'style': 'splitFlap',
          'title': '距离 2027',
          'targetDate': future.toIso8601String(),
          'showSeconds': true,
        },
      });

      await tester.pumpWidget(_wrapPluginNode(node, plugin));
      await tester.pump();

      expect(find.text('距离 2027'), findsOneWidget);
      expect(find.text('天'), findsOneWidget);
      expect(find.text('时'), findsOneWidget);
      expect(find.text('分'), findsOneWidget);
      expect(find.text('秒'), findsOneWidget);

      // Advance 1 second to exercise live flip transition without exceptions
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump(const Duration(milliseconds: 260));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'countdown default style preserves legacy rendering when style is omitted',
    (tester) async {
      const plugin = ZuoyetiePluginManifest(
        id: 'community.test-legacy',
        name: 'Legacy Test',
        version: '1.0.0',
        author: 'test',
        permissions: ['timer:schedule'],
      );
      final node = PluginUiNode.fromJson({
        'type': 'countdown',
        'props': {
          'title': '期末考试',
          'subtitle': '稳步冲刺',
          'fallbackDays': '12',
        },
      });

      await tester.pumpWidget(_wrapPluginNode(node, plugin));
      await tester.pump();

      expect(find.text('期末考试'), findsOneWidget);
      expect(find.text('稳步冲刺'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('天'), findsOneWidget);
    },
  );

  testWidgets(
    'carousel keeps prefix fixed while rotating suffix cleanly with zero indicators',
    (tester) async {
      const plugin = ZuoyetiePluginManifest(
        id: 'community.test-carousel',
        name: 'Carousel Test',
        version: '1.0.0',
        author: 'test',
        permissions: ['ui:slots'],
      );
      final node = PluginUiNode.fromJson({
        'type': 'carousel',
        'props': {
          'prefix': '愿今年',
          'items': [
            '草稿纸算第一遍就对',
            '每次晚自习都提前收笔',
            '所遇皆温柔，所盼皆如期',
          ],
          'intervalMs': 2000,
          'transitionMs': 300,
          'showIndicators': false,
          'fontSize': 26,
        },
      });

      await tester.pumpWidget(_wrapPluginNode(node, plugin));
      await tester.pump();

      expect(find.text('愿今年'), findsOneWidget);
      expect(find.text('草稿纸算第一遍就对'), findsOneWidget);
      expect(find.text('每次晚自习都提前收笔'), findsNothing);
      // Verify zero indicator dots rendered when showIndicators is false
      expect(find.byType(AnimatedContainer), findsNothing);

      final prefixPosBefore = tester.getTopLeft(find.text('愿今年'));

      // Advance past one interval and let transition finish
      await tester.pump(const Duration(milliseconds: 2050));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('愿今年'), findsOneWidget);
      expect(find.text('每次晚自习都提前收笔'), findsOneWidget);
      expect(find.text('草稿纸算第一遍就对'), findsNothing);
      // Prefix must never shift position during rotation
      expect(tester.getTopLeft(find.text('愿今年')), equals(prefixPosBefore));
      expect(find.byType(AnimatedContainer), findsNothing);
    },
  );

  testWidgets(
    'countdown style=splitFlap switches to H:M:S within final 24h and honors reduceMotion',
    (tester) async {
      final soon = DateTime.now().add(
        const Duration(hours: 5, minutes: 12, seconds: 40),
      );
      const plugin = ZuoyetiePluginManifest(
        id: 'community.test-final-day',
        name: 'Final Day Test',
        version: '1.0.0',
        author: 'test',
        permissions: ['ui:slots', 'timer:schedule'],
      );
      final node = PluginUiNode.fromJson({
        'type': 'countdown',
        'props': {
          'style': 'splitFlap',
          'title': '距离 2027',
          'targetDate': soon.toIso8601String(),
          'units': 'auto',
          'showSeconds': true,
        },
      });

      await tester.pumpWidget(
        _wrapPluginNode(node, plugin, disableAnimations: true),
      );
      await tester.pump();

      expect(find.text('距离 2027'), findsOneWidget);
      expect(find.text('天'), findsNothing);
      expect(find.text('时'), findsOneWidget);
      expect(find.text('分'), findsOneWidget);
      expect(find.text('秒'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    },
  );
}
