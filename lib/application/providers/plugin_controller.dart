import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/date_utils.dart';
import '../../data/plugins/builtin_plugins.dart';
import '../../data/plugins/plugin_repository.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/plugin_models.dart';
import 'homework_controller.dart';

class RegisteredDockPage {
  const RegisteredDockPage({
    required this.plugin,
    required this.page,
    required this.pageKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginDockPageSpec page;
  final String pageKey;
}

class RegisteredDockButton {
  const RegisteredDockButton({
    required this.plugin,
    required this.button,
    required this.buttonKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginDockButtonSpec button;
  final String buttonKey;
}

class RegisteredDockCapsule {
  const RegisteredDockCapsule({
    required this.plugin,
    required this.capsule,
    required this.capsuleKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginDockCapsuleSpec capsule;
  final String capsuleKey;
}

class PluginRegistryState {
  const PluginRegistryState({
    this.loaded = false,
    this.plugins = const <ZuoyetiePluginManifest>[],
    this.enabledMap = const <String, bool>{},
    this.settingsMap = const <String, Map<String, dynamic>>{},
    this.activePageKey,
    this.lastError,
  });

  final bool loaded;
  final List<ZuoyetiePluginManifest> plugins;
  final Map<String, bool> enabledMap;
  final Map<String, Map<String, dynamic>> settingsMap;
  final String? activePageKey;
  final String? lastError;

  bool isEnabled(ZuoyetiePluginManifest plugin) =>
      enabledMap[plugin.id] ?? plugin.defaultEnabled;

  Map<String, dynamic> settingsFor(ZuoyetiePluginManifest plugin) =>
      <String, dynamic>{
        ...plugin.defaultSettingsMap(),
        ...?settingsMap[plugin.id],
      };

  List<ZuoyetiePluginManifest> get enabledPlugins =>
      plugins.where(isEnabled).toList();

  List<RegisteredDockPage> get dockPages => <RegisteredDockPage>[
    for (final plugin in enabledPlugins)
      for (final page in plugin.dockPages)
        RegisteredDockPage(
          plugin: plugin,
          page: page,
          pageKey: plugin.fullPageKey(page.id),
        ),
  ];

  List<RegisteredDockButton> get dockButtons => <RegisteredDockButton>[
    for (final plugin in enabledPlugins)
      if (settingsFor(plugin)['enableBanner'] != false)
        for (final btn in plugin.dockButtons)
          RegisteredDockButton(
            plugin: plugin,
            button: btn,
            buttonKey: plugin.fullButtonKey(btn.id),
          ),
  ];

  List<RegisteredDockCapsule> get dockCapsules => <RegisteredDockCapsule>[
    for (final plugin in enabledPlugins)
      for (final cap in plugin.dockCapsules)
        RegisteredDockCapsule(
          plugin: plugin,
          capsule: cap,
          capsuleKey: plugin.fullCapsuleKey(cap.id),
        ),
  ];

  RegisteredDockPage? get activePage {
    final key = activePageKey;
    if (key == null) return null;
    for (final item in dockPages) {
      if (item.pageKey == key) return item;
    }
    return null;
  }

  PluginRegistryState copyWith({
    bool? loaded,
    List<ZuoyetiePluginManifest>? plugins,
    Map<String, bool>? enabledMap,
    Map<String, Map<String, dynamic>>? settingsMap,
    String? activePageKey,
    bool clearActivePage = false,
    String? lastError,
    bool clearError = false,
  }) {
    return PluginRegistryState(
      loaded: loaded ?? this.loaded,
      plugins: plugins ?? this.plugins,
      enabledMap: enabledMap ?? this.enabledMap,
      settingsMap: settingsMap ?? this.settingsMap,
      activePageKey: clearActivePage
          ? null
          : (activePageKey ?? this.activePageKey),
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

final pluginRepositoryProvider = Provider<PluginRepository>((ref) {
  final hwRepo = ref.watch(homeworkRepositoryProvider);
  return PluginRepository(
    pluginsDirProvider: () async {
      final dataDir = await hwRepo.getDataDirectoryPath();
      return p.join(dataDir, 'plugins');
    },
  );
});

final pluginControllerProvider =
    NotifierProvider<PluginController, PluginRegistryState>(
      PluginController.new,
    );

class PluginController extends Notifier<PluginRegistryState> {
  final Set<String> _dirtyEnabledIds = <String>{};
  final Map<String, Set<String>> _dirtySettingKeys = <String, Set<String>>{};
  Future<void> _persistChain = Future<void>.value();

  @override
  PluginRegistryState build() {
    unawaited(reload());
    return PluginRegistryState(
      loaded: false,
      plugins: kBuiltinPlugins,
      enabledMap: <String, bool>{
        for (final plugin in kBuiltinPlugins) plugin.id: plugin.defaultEnabled,
      },
    );
  }

  Future<void> reload() async {
    final repo = ref.read(pluginRepositoryProvider);
    final diskPlugins = await repo.loadDiskPlugins();
    final persisted = await repo.loadState();
    if (!ref.mounted) return;

    final byId = <String, ZuoyetiePluginManifest>{
      for (final b in kBuiltinPlugins) b.id: b,
      for (final d in diskPlugins) d.id: d,
    };
    final merged = byId.values.toList();

    final enabled = <String, bool>{
      for (final plugin in merged)
        plugin.id: _dirtyEnabledIds.contains(plugin.id)
            ? (state.enabledMap[plugin.id] ??
                  persisted.enabledMap[plugin.id] ??
                  plugin.defaultEnabled)
            : (persisted.enabledMap[plugin.id] ?? plugin.defaultEnabled),
    };

    final allSettingPluginIds = <String>{
      ...persisted.settingsMap.keys,
      ...state.settingsMap.keys,
    };
    final settings = <String, Map<String, dynamic>>{};
    for (final id in allSettingPluginIds) {
      final mergedPluginSettings = <String, dynamic>{
        ...?persisted.settingsMap[id],
      };
      final dirtyKeys = _dirtySettingKeys[id];
      final localMap = state.settingsMap[id];
      if (dirtyKeys != null && localMap != null) {
        for (final k in dirtyKeys) {
          if (localMap.containsKey(k)) {
            mergedPluginSettings[k] = localMap[k];
          }
        }
      }
      if (mergedPluginSettings.isNotEmpty) {
        settings[id] = mergedPluginSettings;
      }
    }

    final hadDirty = _dirtyEnabledIds.isNotEmpty || _dirtySettingKeys.isNotEmpty;

    var nextActive = state.activePageKey;
    if (nextActive != null) {
      final stillValid = merged.any(
        (plugin) =>
            (enabled[plugin.id] ?? false) &&
            plugin.dockPages.any(
              (page) => plugin.fullPageKey(page.id) == nextActive,
            ),
      );
      if (!stillValid) nextActive = null;
    }

    state = state.copyWith(
      loaded: true,
      plugins: merged,
      enabledMap: enabled,
      settingsMap: settings,
      activePageKey: nextActive,
      clearActivePage: nextActive == null,
      clearError: true,
    );

    if (hadDirty) {
      await _persist();
    }
  }

  void openPage(String? pageKey) {
    if (pageKey == null) {
      state = state.copyWith(clearActivePage: true);
      return;
    }
    state = state.copyWith(activePageKey: pageKey);
  }

  Future<void> setPluginEnabled(String pluginId, bool enabled) async {
    _dirtyEnabledIds.add(pluginId);
    final nextEnabled = <String, bool>{...state.enabledMap, pluginId: enabled};
    final activeKey = state.activePageKey;
    final clearActive =
        !enabled && activeKey != null && activeKey.startsWith('$pluginId::');

    state = state.copyWith(
      enabledMap: nextEnabled,
      clearActivePage: clearActive,
    );
    if (state.loaded) {
      await _persist();
    }
  }

  Future<void> updatePluginSetting(
    String pluginId,
    String key,
    dynamic value,
  ) async {
    _dirtySettingKeys.putIfAbsent(pluginId, () => <String>{}).add(key);
    final nextSettings = <String, Map<String, dynamic>>{
      for (final e in state.settingsMap.entries)
        e.key: Map<String, dynamic>.from(e.value),
    };
    final current = nextSettings.putIfAbsent(
      pluginId,
      () => <String, dynamic>{},
    );
    current[key] = value;
    state = state.copyWith(settingsMap: nextSettings);
    if (state.loaded) {
      await _persist();
    }
  }

  Future<ZuoyetiePluginManifest?> importFromManifest(
    String manifestPath,
  ) async {
    final repo = ref.read(pluginRepositoryProvider);
    final imported = await repo.importFromManifestFile(manifestPath);
    if (imported == null) return null;
    await reload();
    await setPluginEnabled(imported.id, true);
    return imported;
  }

  Future<bool> removePlugin(String pluginId) async {
    final repo = ref.read(pluginRepositoryProvider);
    String? sourceDir;
    for (final plugin in state.plugins) {
      if (plugin.id == pluginId) {
        sourceDir = plugin.sourceDir;
        break;
      }
    }
    final removed = await repo.removeDiskPlugin(pluginId, sourceDir: sourceDir);
    if (removed) {
      _dirtyEnabledIds.remove(pluginId);
      _dirtySettingKeys.remove(pluginId);
      final nextEnabled = Map<String, bool>.from(state.enabledMap)
        ..remove(pluginId);
      final nextSettings = <String, Map<String, dynamic>>{
        for (final e in state.settingsMap.entries)
          if (e.key != pluginId) e.key: Map<String, dynamic>.from(e.value),
      };
      final activeKey = state.activePageKey;
      final clearActive =
          activeKey != null && activeKey.startsWith('$pluginId::');
      state = state.copyWith(
        enabledMap: nextEnabled,
        settingsMap: nextSettings,
        clearActivePage: clearActive,
      );
      await _persist();
      await reload();
    }
    return removed;
  }

  /// Resolves `{{settings.*}}`, `{{homework.*}}`, and `{{date.*}}` template
  /// placeholders against live homework state and plugin settings.
  String resolveTemplate(
    String template, {
    required ZuoyetiePluginManifest plugin,
    required HomeworkDb db,
    required String activeDate,
  }) {
    if (!template.contains('{{')) return template;
    final settings = state.settingsFor(plugin);
    final dayMap = db.dayMap(activeDate);
    final total = db.totalCountForDate(activeDate);
    final values = <String, String>{
      'date.key': activeDate,
      'date.display': ZuoyetieDateUtils.formatDisplay(activeDate),
      'homework.subjectCount': '${dayMap.length}',
      'homework.totalCount': '$total',
      'plugin.name': plugin.name,
      'plugin.version': plugin.version,
      for (final e in settings.entries) 'settings.${e.key}': '${e.value ?? ''}',
    };
    return template.replaceAllMapped(RegExp(r'\{\{\s*([a-zA-Z0-9_.-]+)\s*\}\}'), (
      m,
    ) {
      final k = m.group(1) ?? '';
      return values[k] ?? '';
    });
  }

  /// Builds a clean shareable plain-text summary of the active day's homework.
  String buildHomeworkSummaryText({
    required ZuoyetiePluginManifest plugin,
    required HomeworkDb db,
    required String activeDate,
  }) {
    final settings = state.settingsFor(plugin);
    final prefix = (settings['headerPrefix'] ?? '今日班级作业清单')
        .toString()
        .trim();
    final dayMap = db.dayMap(activeDate);
    final buf = StringBuffer()
      ..writeln('$prefix（${ZuoyetieDateUtils.formatDisplay(activeDate)}）');
    if (dayMap.isEmpty) {
      buf.writeln('当日暂无布置作业。');
      return buf.toString().trim();
    }
    for (final s in db.allSubjects) {
      final items = dayMap[s.id];
      if (items == null || items.isEmpty) continue;
      buf.writeln('');
      buf.writeln('【${s.name}】');
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        final due = item.due.trim().isNotEmpty ? '（${item.due.trim()}）' : '';
        final parts = <String>[
          if (item.book.trim().isNotEmpty) item.book.trim(),
          if (item.detail.trim().isNotEmpty) item.detail.trim(),
        ].join(' ');
        buf.writeln('${i + 1}. $parts$due');
      }
    }
    return buf.toString().trim();
  }

  /// Executes a plugin action (built-in host action or external Node TS/JS
  /// runtime script when present).
  Future<PluginActionResult> runAction({
    required ZuoyetiePluginManifest plugin,
    required String actionId,
    Map<String, dynamic> params = const <String, dynamic>{},
    required HomeworkDb db,
    required String activeDate,
  }) async {
    final repo = ref.read(pluginRepositoryProvider);
    final external = await repo.invokeExternalRuntime(
      plugin: plugin,
      actionId: actionId,
      payload: <String, dynamic>{
        'params': params,
        'activeDate': activeDate,
        'settings': state.settingsFor(plugin),
        'homeworkCount': db.totalCountForDate(activeDate),
        'subjectCount': db.dayMap(activeDate).length,
      },
    );
    if (external != null) {
      for (final e in external.settingPatches.entries) {
        await updatePluginSetting(plugin.id, e.key, e.value);
      }
      return external;
    }

    switch (actionId) {
      case 'copySummary':
        final text = buildHomeworkSummaryText(
          plugin: plugin,
          db: db,
          activeDate: activeDate,
        );
        return PluginActionResult(
          copyText: text,
          notice: '已复制 ${ZuoyetieDateUtils.formatDisplay(activeDate)} 作业清单到剪贴板',
        );
      case 'notify':
        final rawMsg = (params['message'] ?? '${plugin.name} 提醒已触发').toString();
        final resolved = resolveTemplate(
          rawMsg,
          plugin: plugin,
          db: db,
          activeDate: activeDate,
        );
        return PluginActionResult(notice: resolved);
      case 'openPage':
        final key = (params['pageKey'] ?? '').toString().trim();
        return PluginActionResult(openPageKey: key.isEmpty ? null : key);
      case 'switchToBoard':
        openPage(null);
        return const PluginActionResult();
      default:
        return PluginActionResult(notice: '已执行插件动作：$actionId');
    }
  }

  Future<void> _persist() {
    final snapshot = PersistedPluginState(
      enabledMap: Map<String, bool>.from(state.enabledMap),
      settingsMap: <String, Map<String, dynamic>>{
        for (final e in state.settingsMap.entries)
          e.key: Map<String, dynamic>.from(e.value),
      },
    );
    final repo = ref.read(pluginRepositoryProvider);
    _persistChain = _persistChain.catchError((_) {}).then((_) async {
      await repo.saveState(snapshot);
    });
    return _persistChain;
  }
}
