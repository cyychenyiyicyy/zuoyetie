import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/application/providers/plugin_services.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/plugins/plugin_worker.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/plugin_settings_section.dart';

class _MemHomeworkRepo implements HomeworkRepository {
  _MemHomeworkRepo(this._db);
  HomeworkDb _db;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async {
    _db = db;
  }

  @override
  Future<String> getDataDirectoryPath() async => '/tmp/zuoyetie-test-mem';

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

class _MemPluginRepo extends PluginRepository {
  final ZuoyetiePluginManifest plugin;
  _MemPluginRepo(this.plugin)
    : super(pluginsDirProvider: () async => '/tmp/zuoyetie-mem');

  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async => [plugin];

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async {
    _state = state;
  }
}

class _Worker implements PluginWorker {
  _Worker(this.publish, this.fail);
  final void Function(Map<String, dynamic>) publish;
  final void Function(String) fail;
  final events = <String>[];
  Map<String, dynamic>? payload;
  bool stopped = false;
  @override
  Future<void> send(String event, Map<String, dynamic> payload) async {
    this.payload = payload;
    events.add(event);
  }

  @override
  Future<void> stop() async {
    stopped = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = Directory('plugins-sdk/examples/study-clock').absolute;
  final raw = jsonDecode(
    File('${dir.path}/manifest.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final plugin = ZuoyetiePluginManifest.fromJson(raw, sourceDir: dir.path)!;
  final key = plugin.fullPageKey('clock');
  late ProviderContainer scope;
  late List<_Worker> workers;
  void prepare() {
    workers = [];
    scope = ProviderContainer(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(
          _MemHomeworkRepo(const HomeworkDb()),
        ),
        pluginRepositoryProvider.overrideWithValue(_MemPluginRepo(plugin)),
        workerLauncherProvider.overrideWithValue((p, s, publish, fail) async {
          final worker = _Worker(publish, fail);
          workers.add(worker);
          return worker;
        }),
      ],
    );
    addTearDown(scope.dispose);
  }

  test('SDK manifest round trips and rejects malformed or unprivileged declarations', () {
    final copy = ZuoyetiePluginManifest.fromJson(plugin.toJson())!;
    expect(copy.settingsPages.single.settingKeys, ['minutes', 'remind']);
    expect(copy.backgroundServices.single.intervalSec, 15);
    for (final perm in [
      'settings:register',
      'timer:schedule',
      'runtime:node',
      'network:fetch',
    ]) {
      expect(
        ZuoyetiePluginManifest.fromJson({
          ...raw,
          'permissions': plugin.permissions.where((p) => p != perm).toList(),
        }),
        isNull,
      );
    }
    for (final bad in [
      [
        {'id': 'clock', 'intervalSec': 2},
      ],
      [
        {'id': 'x'},
        {'id': 'x'},
      ],
      [
        {'id': '../../x'},
      ],
    ]) {
      expect(
        ZuoyetiePluginManifest.fromJson({...raw, 'backgroundServices': bad}),
        isNull,
      );
    }
  });

  testWidgets(
    'plugin destination is live, saves fields, and goes away on disable',
    (tester) async {
      prepare();
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: const Scaffold(body: SettingsDialog(initialTab: 9)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final ctrl = scope.read(pluginControllerProvider.notifier);
      expect(
        scope.read(pluginControllerProvider).settingsPages.single.page.id,
        'focus',
      );
      await tester.tap(find.text('自习时钟').first);
      await tester.pumpAndSettle();
      expect(find.byType(PluginSettingsPage), findsOneWidget);
      expect(find.text('发送测试提醒'), findsOneWidget);
      await tester.tap(find.text('到点提醒休息'));
      await tester.pumpAndSettle();
      expect(
        scope.read(pluginControllerProvider).settingsFor(plugin)['remind'],
        false,
      );
      await ctrl.updatePluginStorage(plugin.id, 'elapsed', '17 分');
      await tester.pump();
      expect(find.textContaining('17 分'), findsOneWidget);
      await ctrl.setPluginEnabled(plugin.id, false);
      await tester.pumpAndSettle();
      expect(find.byType(PluginSettingsPage), findsNothing);
      expect(find.byType(PluginSettingsSection), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'service runs off-page, shuts down on revocation, ignores late results and retries failures',
    (tester) async {
      prepare();
      scope.read(pluginServicesProvider);
      await tester.pump();
      final ctrl = scope.read(pluginControllerProvider.notifier);
      await ctrl.approveNode(plugin, true);
      await tester.pump();
      expect(workers, isEmpty);
      await ctrl.approveServices(plugin, true);
      await tester.pump();
      expect(scope.read(pluginServicesProvider)[key], '运行中');
      final first = workers.single;
      expect(first.events, ['start']);
      final hw = scope.read(homeworkControllerProvider);
      final reply = await ctrl.runAction(
        plugin: plugin,
        actionId: 'serviceCommand',
        params: {'serviceId': 'clock', 'command': 'reset'},
        db: hw.db,
        activeDate: hw.activeDate,
      );
      expect(reply.isError, false);
      expect(first.events.last, 'command');
      expect(first.payload!['params']['command'], 'reset');
      expect(first.payload!['settings'], isNot(contains('__hostNodeVersion')));
      expect(first.payload!.containsKey('homework'), false);
      await tester.pump(const Duration(seconds: 15));
      expect(first.events.last, 'tick');
      await ctrl.updatePluginSetting(plugin.id, 'minutes', 15);
      await tester.pump();
      expect(first.events.last, 'settings');
      expect(first.payload!['settings']['minutes'], 15);
      scope.read(homeworkControllerProvider.notifier).setDate('2025-04-12');
      await tester.pump();
      expect(first.events.last, 'context');
      first.publish({
        'storagePatches': {'elapsed': 'ok'},
        'navigateDate': '2020-01-01',
      });
      await tester.pump();
      expect(scope.read(homeworkControllerProvider).activeDate, '2025-04-12');
      await ctrl.approveServices(plugin, false);
      expect(first.stopped, true);
      first.publish({
        'storagePatches': {'elapsed': 'late'},
      });
      expect(ctrl.currentStorageFor(plugin)['elapsed'], 'ok');
      await ctrl.approveServices(plugin, true);
      await tester.pump();
      workers.last.fail('unexpected exit');
      expect(scope.read(pluginServicesProvider)[key], 'unexpected exit');
      scope.read(pluginServicesProvider.notifier).retry(key);
      await tester.pump();
      expect(workers.length, 3);
      await ctrl.setPluginEnabled(plugin.id, false);
      await tester.pump();
      expect(workers.last.stopped, true);
      expect(scope.read(pluginServicesProvider), isEmpty);
      await ctrl.setPluginEnabled(plugin.id, true);
      await tester.pump();
      expect(workers.length, 4);
      await scope
          .read(homeworkControllerProvider.notifier)
          .updateCentralControlConfig(
            const CentralControlConfig(
              enrolled: true,
              deviceToken: 'test',
              serverUrl: 'https://school.invalid',
              effectivePolicy: CentralPolicy(allowLocalPlugins: false),
            ),
          );
      await tester.pump();
      expect(workers.last.stopped, true);
      expect(scope.read(pluginControllerProvider).settingsPages, isEmpty);
    },
  );

  test(
    'real Node worker handles several UTF-8 exchanges over one connection',
    () async {
      final messages = <Map<String, dynamic>>[], errors = <String>[];
      final process = await NodePluginWorker.launch(
        plugin,
        plugin.backgroundServices.single,
        messages.add,
        errors.add,
      );
      try {
        for (final event in ['start', 'settings', 'tick', 'command']) {
          await process.send(event, {
            'settings': {'minutes': 10},
            'params': {'command': 'reset'},
          });
        }
        expect(messages.length, 4);
        expect(messages.last['storagePatches']['elapsed'], '0 分 0 秒');
      } finally {
        await process.stop();
      }
      expect(errors, isEmpty);
    },
    skip: Platform.environment['TEST_PLUGIN_NODE'] != '1',
  );
}
