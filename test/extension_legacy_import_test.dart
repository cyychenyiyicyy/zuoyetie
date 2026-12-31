import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';

// Replay copies of existing user packages without publishing the fixtures.
void main() {
  final legacy = Platform.environment['ZYT_LEGACY_FIXTURES'];
  if (legacy == null) return;

  for (final name in ['newyear-2027-dawn', 'newyear-2027-midnight']) {
    test('v2.0.11 .zytheme still decodes with artwork: $name', () async {
      final bytes = await File('$legacy/$name.zytheme').readAsBytes();
      final pack = await ThemePack.decode(bytes);
      expect(pack.canvas!.back, isNotEmpty);
    });
  }
  test('v2.0.11 .ztp imports and reloads through legacy storage', () async {
    final file = File('$legacy/newyear-2027-board-widget.ztp');
    final dir = await Directory.systemTemp.createTemp('legacy_import_');
    addTearDown(() => dir.delete(recursive: true));
    final repo = PluginRepository(pluginsDirProvider: () async => dir.path);
    final package = await repo.importBytes(await file.readAsBytes(), {});
    expect(package, isNotNull);
    expect(package!.extension, isNull);
    final reloaded = (await repo.loadDiskPlugins()).single;
    expect(reloaded.id, package.id);
    expect(reloaded.extension, isNull);
  });
}
