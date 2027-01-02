import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/date_utils.dart';
import '../../data/plugins/builtin_plugins.dart';
import '../../data/plugins/plugin_repository.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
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

class RegisteredBoardCard {
  const RegisteredBoardCard({
    required this.plugin,
    required this.card,
    required this.cardKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginBoardCardSpec card;
  final String cardKey;
}

class RegisteredUiSlot {
  const RegisteredUiSlot({
    required this.plugin,
    required this.spec,
    required this.slotKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginUiSlotSpec spec;
  final String slotKey;
}

class RegisteredUiOverride {
  const RegisteredUiOverride({
    required this.plugin,
    required this.spec,
    required this.overrideKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginUiOverrideSpec spec;
  final String overrideKey;
}

class RegisteredSyncProvider {
  const RegisteredSyncProvider({
    required this.plugin,
    required this.spec,
    required this.providerKey,
  });

  final ZuoyetiePluginManifest plugin;
  final PluginSyncProviderSpec spec;
  final String providerKey;
}

class PluginRegistryState {
  const PluginRegistryState({
    this.loaded = false,
    this.plugins = const <ZuoyetiePluginManifest>[],
    this.deprecatedLegacyPlugins = const <DeprecatedLegacyPlugin>[],
    this.enabledMap = const <String, bool>{},
    this.settingsMap = const <String, Map<String, dynamic>>{},
    this.storageMap = const <String, Map<String, dynamic>>{},
    this.dynamicPageBodies = const <String, PluginUiNode>{},
    this.dynamicBoardCards = const <String, PluginBoardCardSpec?>{},
    this.dynamicUiSlots = const <String, PluginUiSlotSpec?>{},
    this.dynamicUiOverrides = const <String, PluginUiOverrideSpec?>{},
    this.control = const CentralControlConfig(),
    this.allowLocalPlugins = true,
    this.blockedPluginIds = const {},
    this.managedPluginIds = const <String>{},
    this.activePageKey,
    this.lastError,
  });

  final bool loaded;
  final List<ZuoyetiePluginManifest> plugins;
  final List<DeprecatedLegacyPlugin> deprecatedLegacyPlugins;
  final Map<String, bool> enabledMap;
  final Map<String, Map<String, dynamic>> settingsMap;
  final Map<String, Map<String, dynamic>> storageMap;
  final Map<String, PluginUiNode> dynamicPageBodies;
  final Map<String, PluginBoardCardSpec?> dynamicBoardCards;
  final Map<String, PluginUiSlotSpec?> dynamicUiSlots;
  final Map<String, PluginUiOverrideSpec?> dynamicUiOverrides;
  // M5: Runtime enforcement of Central Control `allowLocalPlugins` policy!
  final CentralControlConfig control;
  final bool allowLocalPlugins;
  final Set<String> blockedPluginIds;
  final Set<String> managedPluginIds;
  final String? activePageKey;
  final String? lastError;

  bool isPrivilegedApproved(ZuoyetiePluginManifest plugin) {
    if (plugin.isBuiltin || !plugin.requiresPrivilegedConsent) return true;
    final isUnified = plugin.extension != null || plugin.mortise != null;
    if (control.isManagedDevice || (control.isActive && !isUnified)) {
      return control.managedPlugins.any(
        (m) =>
            m.id == plugin.id &&
            m.mode != 'blocked' &&
            m.version == plugin.version &&
            m.sha256.isNotEmpty &&
            control.installedManagedPluginShas[m.id] == m.sha256 &&
            (!isUnified || plugin.verifiedBundle == m.sha256) &&
            plugin.permissions.every(m.permissions.contains),
      );
    }
    return settingsMap[plugin.id]?['__hostPrivilegedVersion'] == plugin.approvalKey;
  }

  bool isBlockedByPolicy(ZuoyetiePluginManifest plugin) =>
      blockedPluginIds.contains(plugin.id) ||
      !allowLocalPlugins &&
          !plugin.isBuiltin &&
          !managedPluginIds.contains(plugin.id);

  bool isEnabled(ZuoyetiePluginManifest plugin) {
    if (isBlockedByPolicy(plugin)) return false;
    return enabledMap[plugin.id] ?? plugin.defaultEnabled;
  }

  Map<String, dynamic> settingsFor(ZuoyetiePluginManifest plugin) =>
      <String, dynamic>{
        ...plugin.defaultSettingsMap(),
        ...?settingsMap[plugin.id],
      };

  Map<String, dynamic> storageFor(ZuoyetiePluginManifest plugin) {
    final raw = storageMap[plugin.id];
    if (raw == null || raw.isEmpty) return const <String, dynamic>{};
    return Map<String, dynamic>.unmodifiable(<String, dynamic>{
      for (final e in raw.entries)
        if (!e.key.startsWith('__host')) e.key: e.value,
    });
  }

  // v2.1.0: Legacy ExtensionScene (.ztp) runtime is retired in favor of Mortise.
  List<ZuoyetiePluginManifest> get activeExtensions =>
      const <ZuoyetiePluginManifest>[];

  List<ZuoyetiePluginManifest> get activeMortiseExtensions {
    final list = enabledPlugins
        .where((p) => p.mortise != null && isPrivilegedApproved(p))
        .toList();
    list.sort((a, b) => a.id.compareTo(b.id));
    return list.take(4).toList();
  }

  /// Stable change-detection signature for [activeMortiseExtensions] so
  /// Riverpod listeners only re-sync when the active extension set or digest changes.
  String get activeMortiseSignature => activeMortiseExtensions
      .map((p) => '${p.id}:${p.mortise!.digest}')
      .join('|');

  List<ZuoyetiePluginManifest> get enabledPlugins =>
      plugins.where(isEnabled).toList();

  List<RegisteredDockPage> get settingsPages => [
    for (final plugin in enabledPlugins)
      if ((!plugin.isMortise || isPrivilegedApproved(plugin)) &&
          plugin.hasPermission('settings:register'))
        for (final page in plugin.settingsPages)
          RegisteredDockPage(
            plugin: plugin,
            page: page,
            pageKey: plugin.fullPageKey(page.id),
          ),
  ];

  List<RegisteredDockPage> get dockPages => <RegisteredDockPage>[
    for (final plugin in enabledPlugins)
      if ((!plugin.isMortise || isPrivilegedApproved(plugin)) &&
          plugin.hasPermission('dock:page'))
        for (final page in plugin.dockPages)
          RegisteredDockPage(
            plugin: plugin,
            page: dynamicPageBodies.containsKey(plugin.fullPageKey(page.id))
                ? PluginDockPageSpec(
                    id: page.id,
                    label: page.label,
                    icon: page.icon,
                    title: page.title,
                    subtitle: page.subtitle,
                    body: dynamicPageBodies[plugin.fullPageKey(page.id)]!,
                  )
                : page,
            pageKey: plugin.fullPageKey(page.id),
          ),
  ];

  List<RegisteredDockButton> get dockButtons => <RegisteredDockButton>[
    for (final plugin in enabledPlugins)
      if ((!plugin.isMortise || isPrivilegedApproved(plugin)) &&
          plugin.hasPermission('dock:button') &&
          settingsFor(plugin)['enableBanner'] != false)
        for (final btn in plugin.dockButtons)
          RegisteredDockButton(
            plugin: plugin,
            button: btn,
            buttonKey: plugin.fullButtonKey(btn.id),
          ),
  ];

  List<RegisteredDockCapsule> get dockCapsules => <RegisteredDockCapsule>[
    for (final plugin in enabledPlugins)
      if ((!plugin.isMortise || isPrivilegedApproved(plugin)) &&
          plugin.hasPermission('dock:capsule'))
        for (final cap in plugin.dockCapsules)
          RegisteredDockCapsule(
            plugin: plugin,
            capsule: cap,
            capsuleKey: plugin.fullCapsuleKey(cap.id),
          ),
  ];

  List<RegisteredBoardCard> get boardCards {
    final out = <RegisteredBoardCard>[];
    for (final plugin in enabledPlugins) {
      if ((plugin.isMortise && !isPrivilegedApproved(plugin)) ||
          !plugin.hasPermission('board:widget')) {
        continue;
      }
      final seen = <String>{};
      var perPlugin = 0;
      for (final card in plugin.boardCards) {
        final key = plugin.fullBoardCardKey(card.id);
        seen.add(key);
        if (dynamicBoardCards.containsKey(key)) {
          final override = dynamicBoardCards[key];
          if (override == null || !override.visible) continue;
          out.add(
            RegisteredBoardCard(plugin: plugin, card: override, cardKey: key),
          );
          if (++perPlugin >= 8) break;
        } else if (card.visible) {
          out.add(
            RegisteredBoardCard(plugin: plugin, card: card, cardKey: key),
          );
          if (++perPlugin >= 8) break;
        }
      }
      if (perPlugin >= 8) continue;
      final prefix = '${plugin.id}::';
      for (final entry in dynamicBoardCards.entries) {
        if (!entry.key.startsWith(prefix) || seen.contains(entry.key)) continue;
        final spec = entry.value;
        if (spec == null || !spec.visible) continue;
        out.add(
          RegisteredBoardCard(plugin: plugin, card: spec, cardKey: entry.key),
        );
        if (++perPlugin >= 8) break;
      }
    }
    return out;
  }

  List<RegisteredUiSlot> uiSlotsFor(String slotName) {
    final out = <RegisteredUiSlot>[];
    for (final plugin in enabledPlugins) {
      if ((plugin.isMortise && !isPrivilegedApproved(plugin)) ||
          !plugin.hasPermission('ui:slots')) {
        continue;
      }
      final seen = <String>{};
      for (final slot in plugin.uiSlots) {
        final key = plugin.fullSlotKey(slot.id);
        seen.add(key);
        final resolved = dynamicUiSlots.containsKey(key)
            ? dynamicUiSlots[key]
            : slot;
        if (resolved == null ||
            !resolved.visible ||
            resolved.slot != slotName) {
          continue;
        }
        out.add(RegisteredUiSlot(plugin: plugin, spec: resolved, slotKey: key));
      }
      final prefix = '${plugin.id}::';
      for (final entry in dynamicUiSlots.entries) {
        if (!entry.key.startsWith(prefix) || seen.contains(entry.key)) continue;
        final spec = entry.value;
        if (spec == null || !spec.visible || spec.slot != slotName) continue;
        out.add(
          RegisteredUiSlot(plugin: plugin, spec: spec, slotKey: entry.key),
        );
      }
    }
    out.sort((a, b) => a.spec.order.compareTo(b.spec.order));
    return out;
  }

  List<RegisteredUiOverride> get activeUiOverrides {
    final byTarget = <String, RegisteredUiOverride>{};
    for (final plugin in enabledPlugins) {
      if (!plugin.hasPermission('ui:override') ||
          !isPrivilegedApproved(plugin)) {
        continue;
      }
      final seen = <String>{};
      for (final ov in plugin.uiOverrides) {
        final key = plugin.fullOverrideKey(ov.id);
        seen.add(key);
        final resolved = dynamicUiOverrides.containsKey(key)
            ? dynamicUiOverrides[key]
            : ov;
        if (resolved == null || !resolved.visible) continue;
        byTarget[resolved.target] = RegisteredUiOverride(
          plugin: plugin,
          spec: resolved,
          overrideKey: key,
        );
      }
      final prefix = '${plugin.id}::';
      for (final entry in dynamicUiOverrides.entries) {
        if (!entry.key.startsWith(prefix) || seen.contains(entry.key)) continue;
        final spec = entry.value;
        if (spec == null || !spec.visible) continue;
        byTarget[spec.target] = RegisteredUiOverride(
          plugin: plugin,
          spec: spec,
          overrideKey: entry.key,
        );
      }
    }
    return byTarget.values.toList();
  }

  RegisteredUiOverride? uiOverrideFor(String target) {
    for (final item in activeUiOverrides) {
      if (item.spec.target == target) return item;
    }
    return null;
  }

  List<RegisteredSyncProvider> get syncProviders => <RegisteredSyncProvider>[
    for (final plugin in enabledPlugins)
      if (plugin.hasPermission('sync:provider') && isPrivilegedApproved(plugin))
        for (final sp in plugin.syncProviders)
          RegisteredSyncProvider(
            plugin: plugin,
            spec: sp,
            providerKey: plugin.fullSyncProviderKey(sp.id),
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
    List<DeprecatedLegacyPlugin>? deprecatedLegacyPlugins,
    Map<String, bool>? enabledMap,
    Map<String, Map<String, dynamic>>? settingsMap,
    Map<String, Map<String, dynamic>>? storageMap,
    Map<String, PluginUiNode>? dynamicPageBodies,
    Map<String, PluginBoardCardSpec?>? dynamicBoardCards,
    Map<String, PluginUiSlotSpec?>? dynamicUiSlots,
    Map<String, PluginUiOverrideSpec?>? dynamicUiOverrides,
    CentralControlConfig? control,
    bool? allowLocalPlugins,
    Set<String>? blockedPluginIds,
    Set<String>? managedPluginIds,
    String? activePageKey,
    bool clearActivePage = false,
    String? lastError,
    bool clearError = false,
  }) {
    return PluginRegistryState(
      loaded: loaded ?? this.loaded,
      plugins: plugins ?? this.plugins,
      deprecatedLegacyPlugins:
          deprecatedLegacyPlugins ?? this.deprecatedLegacyPlugins,
      enabledMap: enabledMap ?? this.enabledMap,
      settingsMap: settingsMap ?? this.settingsMap,
      storageMap: storageMap ?? this.storageMap,
      dynamicPageBodies: dynamicPageBodies ?? this.dynamicPageBodies,
      dynamicBoardCards: dynamicBoardCards ?? this.dynamicBoardCards,
      dynamicUiSlots: dynamicUiSlots ?? this.dynamicUiSlots,
      dynamicUiOverrides: dynamicUiOverrides ?? this.dynamicUiOverrides,
      control: control ?? this.control,
      allowLocalPlugins: allowLocalPlugins ?? this.allowLocalPlugins,
      blockedPluginIds: blockedPluginIds ?? this.blockedPluginIds,
      managedPluginIds: managedPluginIds ?? this.managedPluginIds,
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
  // The service host subscribes to this registry. Register its command
  // handler here so a UI action does not create a reverse provider dependency.
  Future<PluginActionResult> Function(
    ZuoyetiePluginManifest,
    Map<String, dynamic>,
  )?
  serviceCommand;

  // Registered by MortiseHostController to dispatch actions, hooks, and sync
  // operations into active Mortise QuickJS-NG isolates without circular deps.
  Future<PluginActionResult?> Function(
    ZuoyetiePluginManifest plugin,
    String actionId,
    Map<String, dynamic> payload,
  )?
  mortiseActionRunner;

  Future<PluginActionResult?> Function(
    ZuoyetiePluginManifest plugin,
    PluginHookSpec hook,
    String event,
    Map<String, dynamic> payload,
  )?
  mortiseHookRunner;

  void Function(
    ZuoyetiePluginManifest plugin,
    String event,
    Map<String, dynamic> payload,
  )?
  mortiseAfterHookEmitter;

  final Set<String> _dirtyEnabledIds = <String>{};
  final Map<String, Set<String>> _dirtySettingKeys = <String, Set<String>>{};
  final Map<String, Set<String>> _dirtyStorageKeys = <String, Set<String>>{};
  Future<void> _persistChain = Future<void>.value();

  @override
  PluginRegistryState build() {
    // M5: Reactively enforce `allowLocalPlugins` whenever Central Control policy updates!
    ref.listen<CentralControlConfig>(
      homeworkControllerProvider.select((s) => s.db.control),
      (_, _) => _syncPolicyRestrictions(),
    );
    unawaited(reload());
    final ctrlCfg = ref.read(homeworkControllerProvider).db.control;
    return PluginRegistryState(
      loaded: false,
      plugins: kBuiltinPlugins,
      enabledMap: <String, bool>{
        for (final plugin in kBuiltinPlugins) plugin.id: plugin.defaultEnabled,
      },
      control: ctrlCfg,
      allowLocalPlugins:
          !ctrlCfg.isActive || ctrlCfg.effectivePolicy.allowLocalPlugins,
      blockedPluginIds: {
        if (ctrlCfg.isActive)
          for (final p in ctrlCfg.managedPlugins)
            if (p.mode == 'blocked') p.id,
      },
      managedPluginIds: <String>{
        for (final p in ctrlCfg.managedPlugins)
          if (p.mode != 'blocked') p.id,
      },
    );
  }

  void _syncPolicyRestrictions() {
    final ctrlCfg = ref.read(homeworkControllerProvider).db.control;
    final allowLocal =
        !ctrlCfg.isActive || ctrlCfg.effectivePolicy.allowLocalPlugins;
    final managedIds = <String>{
      for (final p in ctrlCfg.managedPlugins)
        if (p.mode != 'blocked') p.id,
    };
    var clearActive = false;
    final activeKey = state.activePageKey;
    if (activeKey != null && !allowLocal) {
      final pluginId = activeKey.split('::').first;
      final isBuiltin = kBuiltinPlugins.any((b) => b.id == pluginId);
      if (!isBuiltin && !managedIds.contains(pluginId)) {
        clearActive = true;
      }
    }
    state = state.copyWith(
      control: ctrlCfg,
      allowLocalPlugins: allowLocal,
      blockedPluginIds: {
        if (ctrlCfg.isActive)
          for (final p in ctrlCfg.managedPlugins)
            if (p.mode == 'blocked') p.id,
      },
      managedPluginIds: managedIds,
      clearActivePage: clearActive,
    );
  }

  Future<void> reload() async {
    final repo = ref.read(pluginRepositoryProvider);
    final diskPlugins = await repo.loadDiskPlugins();
    final deprecatedLegacy = repo.lastDeprecatedLegacyPlugins;
    final persisted = await repo.loadState();
    if (!ref.mounted) return;

    final byId = <String, ZuoyetiePluginManifest>{
      for (final d in diskPlugins) d.id: d,
      for (final b in kBuiltinPlugins) b.id: b,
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

    Map<String, Map<String, dynamic>> mergeScopedMaps(
      Map<String, Map<String, dynamic>> disk,
      Map<String, Map<String, dynamic>> mem,
      Map<String, Set<String>> dirty,
    ) {
      final out = <String, Map<String, dynamic>>{};
      for (final id in <String>{...disk.keys, ...mem.keys}) {
        final combined = <String, dynamic>{...?disk[id]};
        final dirtyKeys = dirty[id];
        final localMap = mem[id];
        if (dirtyKeys != null && localMap != null) {
          for (final k in dirtyKeys) {
            if (localMap.containsKey(k)) {
              combined[k] = localMap[k];
            } else {
              combined.remove(k);
            }
          }
        }
        if (combined.isNotEmpty) out[id] = combined;
      }
      return out;
    }

    final settings = mergeScopedMaps(
      persisted.settingsMap,
      state.settingsMap,
      _dirtySettingKeys,
    );
    final storage = mergeScopedMaps(
      persisted.storageMap,
      state.storageMap,
      _dirtyStorageKeys,
    );

    final hadDirty =
        _dirtyEnabledIds.isNotEmpty ||
        _dirtySettingKeys.isNotEmpty ||
        _dirtyStorageKeys.isNotEmpty;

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
      deprecatedLegacyPlugins: deprecatedLegacy,
      dynamicPageBodies: const {},
      dynamicBoardCards: const {},
      dynamicUiSlots: const {},
      dynamicUiOverrides: const {},
      enabledMap: enabled,
      settingsMap: settings,
      storageMap: storage,
      activePageKey: nextActive,
      clearActivePage: nextActive == null,
      clearError: true,
    );

    if (hadDirty) {
      await _persist();
    }
  }

  Map<String, dynamic> currentStorageFor(ZuoyetiePluginManifest plugin) =>
      plugin.hasPermission('storage:kv') ? state.storageFor(plugin) : const {};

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
    if (!enabled) {
      clearDynamicStateForPlugin(pluginId);
    }
    if (state.loaded) {
      await _persist();
    }
  }

  /// Clears runtime-injected pages, board cards, slots, and overrides owned by
  /// [pluginId] so disabling or revoking consent restores the standard UI immediately.
  void clearDynamicStateForPlugin(String pluginId) {
    final prefix = '$pluginId::';
    final hasAny =
        state.dynamicPageBodies.keys.any((k) => k.startsWith(prefix)) ||
        state.dynamicBoardCards.keys.any((k) => k.startsWith(prefix)) ||
        state.dynamicUiSlots.keys.any((k) => k.startsWith(prefix)) ||
        state.dynamicUiOverrides.keys.any((k) => k.startsWith(prefix));
    if (!hasAny) return;
    final activeKey = state.activePageKey;
    state = state.copyWith(
      dynamicPageBodies: Map<String, PluginUiNode>.from(
        state.dynamicPageBodies,
      )..removeWhere((k, _) => k.startsWith(prefix)),
      dynamicBoardCards: Map<String, PluginBoardCardSpec?>.from(
        state.dynamicBoardCards,
      )..removeWhere((k, _) => k.startsWith(prefix)),
      dynamicUiSlots: Map<String, PluginUiSlotSpec?>.from(state.dynamicUiSlots)
        ..removeWhere((k, _) => k.startsWith(prefix)),
      dynamicUiOverrides: Map<String, PluginUiOverrideSpec?>.from(
        state.dynamicUiOverrides,
      )..removeWhere((k, _) => k.startsWith(prefix)),
      clearActivePage: activeKey != null && activeKey.startsWith(prefix),
    );
  }

  /// Reads an internal storage value (e.g. Mortise durable KV record) without
  /// exposing `__host*` keys to template interpolation or plugin payloads.
  dynamic readInternalStorage(String pluginId, String key) =>
      state.storageMap[pluginId]?[key];

  /// Persists an internal storage record and mirrors plain KV values for templates.
  Future<void> writeMortiseKvStore(
    String pluginId,
    String? recordJson, {
    Map<String, dynamic>? kvValues,
  }) async {
    final dirty = _dirtyStorageKeys.putIfAbsent(pluginId, () => <String>{});
    final nextStorage = <String, Map<String, dynamic>>{
      for (final e in state.storageMap.entries)
        e.key: Map<String, dynamic>.from(e.value),
    };
    if (recordJson == null) {
      final existing = nextStorage.remove(pluginId);
      if (existing != null) dirty.addAll(existing.keys);
    } else {
      final current = nextStorage.putIfAbsent(
        pluginId,
        () => <String, dynamic>{},
      );
      current['__hostMortiseStore'] = recordJson;
      dirty.add('__hostMortiseStore');
      if (kvValues != null) {
        final oldKeys = current.keys
            .where((k) => !k.startsWith('__host'))
            .toList();
        for (final k in oldKeys) {
          if (!kvValues.containsKey(k)) {
            current.remove(k);
            dirty.add(k);
          }
        }
        for (final e in kvValues.entries) {
          if (e.key.startsWith('__host')) continue;
          current[e.key] = e.value;
          dirty.add(e.key);
        }
      }
    }
    state = state.copyWith(storageMap: nextStorage);
    if (state.loaded) {
      await _persist();
    }
  }

  /// Applies a validated [PluginActionResult] emitted by a Mortise host command.
  Future<PluginActionResult> applyMortiseActionResult(
    ZuoyetiePluginManifest plugin,
    PluginActionResult result,
    String activeDate,
  ) => _applyActionSideEffects(plugin, result, activeDate);

  Future<void> approveServices(ZuoyetiePluginManifest plugin, bool allow) =>
      _writeSetting(
        plugin.id,
        '__hostServiceVersion',
        allow ? plugin.version : null,
      );

  Future<void> approveNode(ZuoyetiePluginManifest plugin, bool allow) =>
      _writeSetting(
        plugin.id,
        '__hostNodeVersion',
        allow ? plugin.version : null,
      );

  /// Explicit per-version local consent for sensitive v3 capabilities
  /// (data writes, interceptor hooks, UI component overrides, custom sync engines).
  Future<void> approvePrivileged(ZuoyetiePluginManifest plugin, bool allow) async {
    await _writeSetting(
      plugin.id,
      '__hostPrivilegedVersion',
      allow ? plugin.approvalKey : null,
    );
    if (!allow) {
      clearDynamicStateForPlugin(plugin.id);
    }
  }

  bool isPrivilegedAllowed(ZuoyetiePluginManifest plugin, HomeworkDb db) {
    return state.isEnabled(plugin) &&
        state.plugins.contains(plugin) &&
        state.control.isActive == db.control.isActive &&
        state.isPrivilegedApproved(plugin);
  }

  bool _canRun(ZuoyetiePluginManifest plugin) =>
      ref.mounted && state.plugins.contains(plugin) && state.isEnabled(plugin);

  void applyServiceUiSlots(
    ZuoyetiePluginManifest plugin,
    Map<String, dynamic> rawUpdates,
  ) {
    if (!state.plugins.contains(plugin) ||
        !state.isEnabled(plugin) ||
        !plugin.hasPermission('ui:slots')) {
      return;
    }
    final parsed = PluginActionResult.parseUiSlotUpdates(rawUpdates);
    if (parsed.isEmpty) return;
    final next = Map<String, PluginUiSlotSpec?>.from(state.dynamicUiSlots);
    for (final e in parsed.entries) {
      next[plugin.fullSlotKey(e.key)] = e.value;
    }
    state = state.copyWith(dynamicUiSlots: next);
  }

  void applyServiceUiOverrides(
    ZuoyetiePluginManifest plugin,
    Map<String, dynamic> rawUpdates,
  ) {
    final hw = ref.read(homeworkControllerProvider);
    if (!state.plugins.contains(plugin) ||
        !state.isEnabled(plugin) ||
        !plugin.hasPermission('ui:override') ||
        !isPrivilegedAllowed(plugin, hw.db)) {
      return;
    }
    final parsed = PluginActionResult.parseUiOverrideUpdates(rawUpdates);
    if (parsed.isEmpty) return;
    final next = Map<String, PluginUiOverrideSpec?>.from(
      state.dynamicUiOverrides,
    );
    for (final e in parsed.entries) {
      next[plugin.fullOverrideKey(e.key)] = e.value;
    }
    state = state.copyWith(dynamicUiOverrides: next);
  }

  Future<void> updatePluginSetting(
    String pluginId,
    String key,
    dynamic value,
  ) async {
    if (key.startsWith('__host')) return;
    await _writeSetting(pluginId, key, value);
  }

  Future<void> _writeSetting(String pluginId, String key, dynamic value) async {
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

  Future<void> applyServiceStorage(
    ZuoyetiePluginManifest plugin,
    Map<String, dynamic> patch,
  ) async {
    if (!state.plugins.contains(plugin) ||
        !state.isEnabled(plugin) ||
        !plugin.hasPermission('storage:kv')) {
      return;
    }
    final id = plugin.id, current = {...state.storageFor(plugin)};
    final dirty = _dirtyStorageKeys.putIfAbsent(id, () => <String>{});
    for (final entry in patch.entries) {
      if (entry.key.startsWith('__host')) continue;
      if (entry.value == null) {
        current.remove(entry.key);
      } else {
        current[entry.key] = entry.value;
      }
      dirty.add(entry.key);
    }
    state = state.copyWith(storageMap: {...state.storageMap, id: current});
    await _persist();
  }

  void applyServiceBoardCards(
    ZuoyetiePluginManifest plugin,
    Map<String, dynamic> rawUpdates,
  ) {
    if (!state.plugins.contains(plugin) ||
        !state.isEnabled(plugin) ||
        !plugin.hasPermission('board:widget')) {
      return;
    }
    final parsed = PluginActionResult.parseBoardCardUpdates(rawUpdates);
    if (parsed.isEmpty) return;
    final next = Map<String, PluginBoardCardSpec?>.from(
      state.dynamicBoardCards,
    );
    for (final e in parsed.entries) {
      next[plugin.fullBoardCardKey(e.key)] = e.value;
    }
    state = state.copyWith(dynamicBoardCards: next);
  }

  Future<void> updatePluginStorage(
    String pluginId,
    String key,
    dynamic value,
  ) async {
    _dirtyStorageKeys.putIfAbsent(pluginId, () => <String>{}).add(key);
    final nextStorage = <String, Map<String, dynamic>>{
      for (final e in state.storageMap.entries)
        e.key: Map<String, dynamic>.from(e.value),
    };
    final current = nextStorage.putIfAbsent(
      pluginId,
      () => <String, dynamic>{},
    );
    if (value == null) {
      current.remove(key);
    } else {
      current[key] = value;
    }
    state = state.copyWith(storageMap: nextStorage);
    if (state.loaded) {
      await _persist();
    }
  }

  Future<void> clearPluginStorage(String pluginId) async {
    final existingKeys = state.storageMap[pluginId]?.keys ?? const <String>[];
    _dirtyStorageKeys
        .putIfAbsent(pluginId, () => <String>{})
        .addAll(existingKeys);
    final nextStorage = <String, Map<String, dynamic>>{
      for (final e in state.storageMap.entries)
        if (e.key != pluginId) e.key: Map<String, dynamic>.from(e.value),
    };
    state = state.copyWith(storageMap: nextStorage);
    if (state.loaded) {
      await _persist();
    }
  }

  Future<ZuoyetiePluginManifest?> importFromManifest(
    String manifestPath, {
    Uint8List? bytes,
  }) async {
    final repo = ref.read(pluginRepositoryProvider);
    if (!state.allowLocalPlugins) {
      state = state.copyWith(lastError: '集控策略已禁止导入本地扩展');
      return null;
    }
    final reserved = {
      for (final p in kBuiltinPlugins) p.id,
      if (state.control.isActive)
        for (final p in state.control.managedPlugins) p.id,
    };
    final ZuoyetiePluginManifest? imported;
    try {
      imported = bytes == null
          ? await repo.importFromManifestFile(
              manifestPath,
              reservedIds: reserved,
            )
          : await repo.importBytes(bytes, reserved);
    } on FormatException catch (e) {
      state = state.copyWith(lastError: e.message);
      return null;
    }
    if (imported == null) {
      state = state.copyWith(
        lastError: '导入失败：请确认 .mortise 扩展包格式与权限声明有效',
      );
      return null;
    }
    state = state.copyWith(clearError: true);
    // A replacement with the same version still requires fresh local consent.
    await approveServices(imported, false);
    await approveNode(imported, false);
    await approvePrivileged(imported, false);
    await reload();
    await setPluginEnabled(imported.id, true);
    return imported;
  }

  Future<bool> removeDeprecatedLegacyPlugin(DeprecatedLegacyPlugin item) async {
    final repo = ref.read(pluginRepositoryProvider);
    final ok = await repo.removeDiskPlugin(item.id, sourceDir: item.sourceDir);
    if (ok) {
      await reload();
    }
    return ok;
  }

  Future<int> removeAllDeprecatedLegacyPlugins() async {
    final items = List<DeprecatedLegacyPlugin>.from(
      state.deprecatedLegacyPlugins,
    );
    var removed = 0;
    for (final item in items) {
      if (await ref
          .read(pluginRepositoryProvider)
          .removeDiskPlugin(item.id, sourceDir: item.sourceDir)) {
        removed++;
      }
    }
    if (removed > 0) await reload();
    return removed;
  }

  Future<bool> exportPluginToZtp(
    ZuoyetiePluginManifest plugin,
    String destPath,
  ) async {
    final dir = plugin.sourceDir;
    if (dir == null || dir.isEmpty) return false;
    return ref.read(pluginRepositoryProvider).exportToZtp(dir, destPath);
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
      _dirtyStorageKeys.remove(pluginId);
      final nextEnabled = Map<String, bool>.from(state.enabledMap)
        ..remove(pluginId);
      final nextSettings = <String, Map<String, dynamic>>{
        for (final e in state.settingsMap.entries)
          if (e.key != pluginId) e.key: Map<String, dynamic>.from(e.value),
      };
      final nextStorage = <String, Map<String, dynamic>>{
        for (final e in state.storageMap.entries)
          if (e.key != pluginId) e.key: Map<String, dynamic>.from(e.value),
      };
      final nextDynamicPages = Map<String, PluginUiNode>.from(
        state.dynamicPageBodies,
      )..removeWhere((k, _) => k.startsWith('$pluginId::'));
      final nextDynamicCards = Map<String, PluginBoardCardSpec?>.from(
        state.dynamicBoardCards,
      )..removeWhere((k, _) => k.startsWith('$pluginId::'));
      final nextDynamicSlots = Map<String, PluginUiSlotSpec?>.from(
        state.dynamicUiSlots,
      )..removeWhere((k, _) => k.startsWith('$pluginId::'));
      final nextDynamicOverrides = Map<String, PluginUiOverrideSpec?>.from(
        state.dynamicUiOverrides,
      )..removeWhere((k, _) => k.startsWith('$pluginId::'));
      final activeKey = state.activePageKey;
      final clearActive =
          activeKey != null && activeKey.startsWith('$pluginId::');
      state = state.copyWith(
        plugins: state.plugins.where((p) => p.id != pluginId).toList(),
        enabledMap: nextEnabled,
        settingsMap: nextSettings,
        storageMap: nextStorage,
        dynamicPageBodies: nextDynamicPages,
        dynamicBoardCards: nextDynamicCards,
        dynamicUiSlots: nextDynamicSlots,
        dynamicUiOverrides: nextDynamicOverrides,
        clearActivePage: clearActive,
      );
      await _persist();
      await reload();
    }
    return removed;
  }

  /// Resolves `{{settings.*}}`, `{{storage.*}}`, `{{homework.*}}`, `{{checkin.*}}`,
  /// `{{date.*}}`, `{{control.*}}`, and `{{theme.*}}` template placeholders
  /// with strict permission enforcement (Section 6: empty permissions = deny!).
  Map<String, String> visibleSlotVars(
    ZuoyetiePluginManifest plugin,
    Map<String, String> vars,
  ) {
    if (plugin.hasPermission('homework:read')) return vars;
    return {
      if (plugin.hasPermission('subjects:read'))
        for (final e in vars.entries)
          if (e.key == 'subjectId' || e.key == 'subjectName') e.key: e.value,
    };
  }

  String resolveTemplate(
    String template, {
    required ZuoyetiePluginManifest plugin,
    required HomeworkDb db,
    required String activeDate,
    Map<String, String> slotVars = const <String, String>{},
  }) {
    if (!template.contains('{{')) return template;
    final settings = state.settingsFor(plugin);
    final storage = state.storageFor(plugin);
    final canReadHw = plugin.hasPermission('homework:read');
    final canReadCheckin = plugin.hasPermission('checkin:read');
    final canReadStorage = plugin.hasPermission('storage:kv');
    final dayMap = db.dayMap(activeDate);
    final total = db.totalCountForDate(activeDate);
    final stats = canReadCheckin ? db.checkinSummary(activeDate) : null;

    final values = <String, String>{
      'date.key': activeDate,
      'date.display': ZuoyetieDateUtils.formatDisplay(activeDate),
      if (canReadHw) ...<String, String>{
        'homework.subjectCount': '${dayMap.length}',
        'homework.totalCount': '$total',
      },
      if (stats != null) ...<String, String>{
        'checkin.leaveCount': '${stats.leave}',
        'checkin.expectedCount': '${stats.expected}',
        'checkin.activeCount': '${stats.active}',
        'checkin.missingCount': '${stats.missingStudents}',
        'checkin.missingSubmissions': '${stats.missingSubmissions}',
        'checkin.seatCount': '${db.checkin.seatConfig.seatCount}',
      },
      if (plugin.hasPermission('theme:read')) ...{
        'control.enrolled': '${db.control.isActive}',
        'control.orgName': db.control.orgName.isNotEmpty
            ? db.control.orgName
            : '作业帖',
        'control.className': db.control.className.isNotEmpty
            ? db.control.className
            : '本机教室',
        'theme.id': db.prefs.theme,
        'theme.scale': '${(db.prefs.scale * 100).round()}%',
      },
      'plugin.name': plugin.name,
      'plugin.version': plugin.version,
      if (plugin.hasPermission('settings:register'))
        for (final e in settings.entries)
          'settings.${e.key}': '${e.value ?? ''}',
      if (canReadStorage)
        for (final e in storage.entries) 'storage.${e.key}': '${e.value ?? ''}',
      for (final e in visibleSlotVars(plugin, slotVars).entries)
        'slot.${e.key}': e.value,
    };
    return template.replaceAllMapped(
      RegExp(r'\{\{\s*([a-zA-Z0-9_.-]+)\s*\}\}'),
      (m) {
        final k = m.group(1) ?? '';
        return values[k] ?? '';
      },
    );
  }

  /// Builds a clean shareable plain-text summary of the active day's homework.
  String buildHomeworkSummaryText({
    required ZuoyetiePluginManifest plugin,
    required HomeworkDb db,
    required String activeDate,
  }) {
    final settings = state.settingsFor(plugin);
    final prefix = (settings['headerPrefix'] ?? '今日班级作业清单').toString().trim();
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

  /// Executes a plugin action (external Node TS/JS runtime when explicitly allowed,
  /// or built-in host actions) with strict v2 permission enforcement (Section 6 + M5).
  Map<String, dynamic> runtimePayloadFor(
    ZuoyetiePluginManifest plugin,
    HomeworkDb db,
    String activeDate,
    Map<String, dynamic> params,
  ) {
    // Section 6: Strict permission checks — empty permissions NEVER grant access!
    final canReadHw = plugin.hasPermission('homework:read');
    final canReadCheckin = plugin.hasPermission('checkin:read');
    final canReadTheme = plugin.hasPermission('theme:read');
    final canUseStorage = plugin.hasPermission('storage:kv');

    final subjectNames = <String, String>{
      for (final s in db.allSubjects) s.id: s.name,
    };

    // Section 6: Multi-date recent homework read-only view (up to 7 latest dates)
    Map<String, dynamic> buildRecentDays() {
      final sortedDates = db.days.keys.toList()..sort((a, b) => b.compareTo(a));
      final out = <String, dynamic>{};
      for (final dk in sortedDates.take(7)) {
        final dm = db.dayMap(dk);
        out[dk] = <String, dynamic>{
          for (final e in dm.entries)
            e.key: <String, dynamic>{
              'subjectName': subjectNames[e.key] ?? e.key,
              'items': e.value.map((it) => it.toJson()).toList(),
            },
        };
      }
      return out;
    }

    final checkinRec = db.checkin.recordFor(activeDate);
    return <String, dynamic>{
      'params': params,
      'activeDate': activeDate,
      if (plugin.hasPermission('settings:register'))
        'settings': (state.settingsFor(plugin)
          ..removeWhere((key, _) => key.startsWith('__host'))),
      if (plugin.hasPermission('subjects:read')) 'subjects': subjectNames,
      if (canUseStorage) 'storage': state.storageFor(plugin),
      'homeworkCount': canReadHw ? db.totalCountForDate(activeDate) : 0,
      'subjectCount': canReadHw ? db.dayMap(activeDate).length : 0,
      if (canReadHw) ...<String, dynamic>{
        'subjectNames': subjectNames,
        'homework': <String, dynamic>{
          for (final e in db.dayMap(activeDate).entries)
            e.key: e.value
                .map(
                  (it) => <String, dynamic>{
                    ...it.toJson(),
                    'subjectName': subjectNames[e.key] ?? e.key,
                  },
                )
                .toList(),
        },
        'recentDays': buildRecentDays(),
      },
      if (canReadCheckin)
        'checkin': <String, dynamic>{
          ...checkinRec.toJson(),
          'seatCount': db.checkin.seatConfig.seatCount,
          'activeSeatCount': db.checkin.seatConfig.activeSeats.length,
        },
      if (canReadTheme)
        'context': <String, dynamic>{
          'theme': db.prefs.theme,
          'scale': db.prefs.scale,
          'orgName': db.control.orgName,
          'className': db.control.className,
          'enrolled': db.control.isActive,
        },
      if (plugin.hasPermission('settings:read')) 'hostPrefs': db.prefs.toJson(),
    };
  }

  /// Runs all registered `before` interceptor hooks for [event] in descending priority order.
  /// Any enabled plugin with `hooks:intercept` and user consent may reject the action
  /// (`allow: false`, with optional custom `rejectTitle`/`rejectMessage` or `modalBody`)
  /// or return `modified` payload fields for the host to apply.
  Future<PluginHookDecision> runBeforeHook({
    required String event,
    required Map<String, dynamic> payload,
    required HomeworkDb db,
    required String activeDate,
  }) async {
    final candidates =
        <({ZuoyetiePluginManifest plugin, PluginHookSpec hook})>[];
    for (final plugin in state.enabledPlugins) {
      if (state.isBlockedByPolicy(plugin)) continue;
      if (event.startsWith('homework.') &&
          !plugin.hasPermission('homework:read')) {
        continue;
      }
      if (event.startsWith('theme.') && !plugin.hasPermission('theme:read')) {
        continue;
      }
      if (!plugin.hasPermission('hooks:intercept')) continue;
      if (!isPrivilegedAllowed(plugin, db)) continue;
      for (final hook in plugin.hooks) {
        if (hook.isBefore && hook.event == event) {
          candidates.add((plugin: plugin, hook: hook));
        }
      }
    }
    if (candidates.isEmpty) return const PluginHookDecision(allow: true);
    candidates.sort((a, b) => b.hook.priority.compareTo(a.hook.priority));

    final repo = ref.read(pluginRepositoryProvider);
    var currentPayload = Map<String, dynamic>.from(payload);
    final mergedModified = <String, dynamic>{};

    for (final entry in candidates) {
      final plugin = entry.plugin;
      final hook = entry.hook;
      final isMortiseHook = plugin.isMortise && plugin.mortise!.hasScript;
      if (!isMortiseHook &&
          (plugin.runtimeScript == null || plugin.runtimeScript!.isEmpty)) {
        continue;
      }
      if (!_canRun(plugin) ||
          !isPrivilegedAllowed(plugin, db) ||
          (!isMortiseHook &&
              nodeDenial(plugin, ref.read(homeworkControllerProvider).db) !=
                  null)) {
        continue;
      }
      final runtimePayload = runtimePayloadFor(
        plugin,
        db,
        activeDate,
        <String, dynamic>{
          'hookId': hook.id,
          'hookEvent': event,
          'data': currentPayload,
        },
      );
      final PluginActionResult? res;
      if (isMortiseHook) {
        final runner = mortiseHookRunner;
        if (runner == null) continue;
        res = await runner(plugin, hook, event, runtimePayload);
      } else {
        res = await repo.invokeExternalRuntime(
          plugin: plugin,
          actionId: 'hook:$event',
          hookEvent: event,
          payload: runtimePayload,
          timeoutMs: hook.timeoutMs,
        );
      }
      if (!_canRun(plugin) ||
          !isPrivilegedAllowed(plugin, db) ||
          (!isMortiseHook &&
              nodeDenial(plugin, ref.read(homeworkControllerProvider).db) !=
                  null)) {
        continue;
      }
      if (res == null || (res.isError && res.allow != false)) {
        return PluginHookDecision(
          allow: false,
          plugin: plugin,
          isError: true,
          rejectMessage: res?.notice ?? '插件校验未完成，未保存更改',
        );
      }
      if (res.allow != false) {
        final applied = await _applyActionSideEffects(plugin, res, activeDate);
        if (applied.isError) {
          return PluginHookDecision(
            allow: false,
            plugin: plugin,
            isError: true,
            rejectMessage: applied.notice,
          );
        }
      }
      if (res.modified.isNotEmpty) {
        mergedModified.addAll(res.modified);
        currentPayload = <String, dynamic>{...currentPayload, ...res.modified};
      }
      if (res.allow == false) {
        return PluginHookDecision(
          allow: false,
          plugin: plugin,
          rejectTitle:
              res.rejectTitle ?? res.modalTitle ?? '${plugin.name} 已拦截此操作',
          rejectMessage: res.rejectMessage ?? res.notice ?? '操作未通过插件校验',
          modalTitle: res.modalTitle,
          modalBody: res.modalBody,
          notice: res.notice,
          isError: true,
          modified: mergedModified,
        );
      }
    }

    return PluginHookDecision(allow: true, modified: mergedModified);
  }

  /// Emits a fire-and-forget lifecycle event to all enabled plugins listening via `after` hooks.
  Future<void> emitAfterHook({
    required String event,
    required Map<String, dynamic> payload,
    required HomeworkDb db,
    required String activeDate,
  }) async {
    final repo = ref.read(pluginRepositoryProvider);
    for (final plugin in state.enabledPlugins) {
      if (!ref.mounted) return;
      if (state.isBlockedByPolicy(plugin)) continue;
      if (!plugin.hasPermission('hooks:listen') &&
          !plugin.hasPermission('hooks:intercept')) {
        continue;
      }
      if (event.startsWith('homework.') &&
          !plugin.hasPermission('homework:read')) {
        continue;
      }
      if (event.startsWith('theme.') && !plugin.hasPermission('theme:read')) {
        continue;
      }
      if (!plugin.hasPermission('hooks:listen') &&
          !isPrivilegedAllowed(plugin, db)) {
        continue;
      }
      final matching = plugin.hooks
          .where((h) => !h.isBefore && h.event == event)
          .toList();
      final isMortiseListener = plugin.isMortise && plugin.mortise!.hasScript;
      if (isMortiseListener) {
        if (!isPrivilegedAllowed(plugin, db)) continue;
        final emitter = mortiseAfterHookEmitter;
        if (emitter == null) continue;
        final runtimePayload = runtimePayloadFor(
          plugin,
          db,
          activeDate,
          <String, dynamic>{
            'hookEvent': event,
            'data': payload,
          },
        );
        emitter(plugin, event, runtimePayload);
        continue;
      }
      if (matching.isEmpty) continue;
      if (plugin.runtimeScript == null || plugin.runtimeScript!.isEmpty) {
        continue;
      }
      if (nodeDenial(plugin, db) != null) continue;
      for (final hook in matching) {
        if (!_canRun(plugin) ||
            nodeDenial(plugin, ref.read(homeworkControllerProvider).db) != null) {
          break;
        }
        final runtimePayload = runtimePayloadFor(
          plugin,
          db,
          activeDate,
          <String, dynamic>{
            'hookId': hook.id,
            'hookEvent': event,
            'data': payload,
          },
        );
        final res = await repo.invokeExternalRuntime(
          plugin: plugin,
          actionId: 'hook:$event',
          hookEvent: event,
          payload: runtimePayload,
          timeoutMs: hook.timeoutMs,
        );
        if (res != null) {
          await _applyActionSideEffects(plugin, res, activeDate);
        }
      }
    }
  }

  /// Executes a custom remote sync provider action (`test` | `push` | `pull`).
  Future<PluginActionResult> runSyncProvider({
    required RegisteredSyncProvider entry,
    required String operation,
    required HomeworkDb db,
    required String activeDate,
  }) async {
    final plugin = entry.plugin;
    if (!plugin.hasPermission('sync:provider') ||
        !isPrivilegedAllowed(plugin, db)) {
      return const PluginActionResult(
        isError: true,
        notice: '请先在插件设置中授予此插件自定义同步权限',
      );
    }
    final hasExecutableRuntime =
        (plugin.runtimeScript != null && plugin.runtimeScript!.isNotEmpty) ||
        (plugin.isMortise && plugin.mortise!.hasScript);
    if (!const {'test', 'push', 'pull'}.contains(operation) ||
        !hasExecutableRuntime ||
        (operation == 'push' && !plugin.hasPermission('homework:read')) ||
        (operation == 'pull' &&
            (!plugin.hasPermission('homework:write') ||
                ref.read(homeworkControllerProvider.notifier).readOnly))) {
      return const PluginActionResult(
        isError: true,
        notice: '同步脚本缺失或没有对应的作业读写权限',
      );
    }
    final eventData = {'providerId': entry.providerKey};
    if (operation == 'push') {
      final decision = await runBeforeHook(
        event: 'sync.beforePush',
        payload: eventData,
        db: db,
        activeDate: activeDate,
      );
      if (!decision.allow ||
          !_canRun(plugin) ||
          !isPrivilegedAllowed(plugin, db)) {
        return PluginActionResult(
          isError: true,
          notice: decision.rejectMessage ?? '同步已取消',
        );
      }
    }
    final actionId = switch (operation) {
      'push' => entry.spec.pushAction,
      'pull' => entry.spec.pullAction,
      _ => entry.spec.testAction,
    };
    if (!ref.mounted || !identical(ref.read(homeworkControllerProvider).db.days, db.days)) {
      return const PluginActionResult(isError: true, notice: '作业已变化，请重试');
    }
    final params = <String, dynamic>{
      'syncProviderId': entry.spec.id,
      'operation': operation,
      if (operation == 'push' && plugin.hasPermission('homework:read'))
        'snapshot': {
          'version': db.version,
          'days': db.toJson(withImages: false)['days'],
          '_exportedAt': DateTime.now().toUtc().toIso8601String(),
        },
    };
    final res = await runAction(
      plugin: plugin,
      actionId: actionId,
      params: params,
      db: db,
      activeDate: activeDate,
    );
    if (res.isError) return res;
    if (!_canRun(plugin) ||
        !isPrivilegedAllowed(plugin, db) ||
        res.syncResult?['ok'] == false) {
      return const PluginActionResult(isError: true, notice: '同步未完成或授权已失效');
    }
    if (operation == 'test') return res;
    var result = res;
    if (operation == 'pull') {
      final days = res.syncResult?['days'];
      if (days is! Map<String, dynamic>) {
        return const PluginActionResult(isError: true, notice: '同步响应缺少有效的作业数据');
      }
      final hw = ref.read(homeworkControllerProvider);
      if (!identical(hw.db.days, db.days)) {
        return const PluginActionResult(
          isError: true,
          notice: '同步期间作业已变化，请重新拉取',
        );
      }
      try {
        final count = await ref
            .read(homeworkControllerProvider.notifier)
            .applyPluginSyncedDays(
              days,
              replaceMatchedDates: res.syncResult!['replaceDates'] != false,
            );
        result = PluginActionResult(
          notice: res.notice ?? '已通过「${entry.spec.name}」同步拉取 $count 条作业',
          storagePatches: res.storagePatches,
          syncResult: res.syncResult,
        );
      } on FormatException catch (e) {
        return PluginActionResult(isError: true, notice: e.message);
      }
    }
    if (ref.mounted) {
      unawaited(
        emitAfterHook(
          event: operation == 'push' ? 'sync.afterPush' : 'sync.onPull',
          payload: eventData,
          db: ref.read(homeworkControllerProvider).db,
          activeDate: activeDate,
        ),
      );
    }
    return result;
  }

  PluginActionResult? nodeDenial(ZuoyetiePluginManifest plugin, HomeworkDb db) {
    // v2.1.0: Legacy Node.js / .ztp runtime is deprecated and unconditionally
    // disabled; all extensions run exclusively inside Mortise QuickJS-NG sandboxes.
    return const PluginActionResult(
      notice: '旧版 .ztp / Node 插件运行时已于 v2.1.0 弃用，请改用 .mortise 扩展包',
      isError: true,
    );
  }

  Future<PluginActionResult> runAction({
    required ZuoyetiePluginManifest plugin,
    required String actionId,
    Map<String, dynamic> params = const <String, dynamic>{},
    required HomeworkDb db,
    required String activeDate,
  }) async {
    if (!_canRun(plugin)) {
      return const PluginActionResult(notice: '集控策略已禁止运行本地插件', isError: true);
    }

    if (actionId == 'serviceCommand' && plugin.backgroundServices.isNotEmpty) {
      final send = serviceCommand;
      if (send == null) {
        return const PluginActionResult(isError: true, notice: '服务管理器未启动');
      }
      return send(plugin, params);
    }
    if (plugin.isMortise && plugin.mortise!.hasScript) {
      if (!isPrivilegedAllowed(plugin, db)) {
        return const PluginActionResult(
          notice: '请先在插件设置中授权运行此 Mortise 扩展',
          isError: true,
        );
      }
      final runner = mortiseActionRunner;
      if (runner != null) {
        final runtimePayload = runtimePayloadFor(
          plugin,
          db,
          activeDate,
          params,
        );
        final handled = await runner(plugin, actionId, runtimePayload);
        if (handled != null) {
          return _applyActionSideEffects(plugin, handled, activeDate);
        }
      }
    }
    final repo = ref.read(pluginRepositoryProvider);
    if (plugin.runtimeScript != null && plugin.runtimeScript!.isNotEmpty) {
      final denied = nodeDenial(plugin, db);
      if (denied != null) return denied;
      final runtimePayload = runtimePayloadFor(plugin, db, activeDate, params);
      final external = await repo.invokeExternalRuntime(
        plugin: plugin,
        actionId: actionId,
        payload: runtimePayload,
      );
      if (external == null) {
        return const PluginActionResult(isError: true, notice: '插件未返回有效结果');
      }
      return _applyActionSideEffects(plugin, external, activeDate);
    }

    switch (actionId) {
      case 'copySummary':
        if (!plugin.hasPermission('clipboard:write')) {
          return const PluginActionResult(isError: true, notice: '未授权剪贴板');
        }
        if (!plugin.hasPermission('homework:read')) {
          return const PluginActionResult(
            notice: '插件缺少 homework:read 权限，已拦截读取作业',
            isError: true,
          );
        }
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
        if (!plugin.hasPermission('ui:notify')) {
          return const PluginActionResult(
            notice: '插件缺少 ui:notify 权限',
            isError: true,
          );
        }
        final rawMsg = (params['message'] ?? '${plugin.name} 提醒已触发').toString();
        final resolved = resolveTemplate(
          rawMsg,
          plugin: plugin,
          db: db,
          activeDate: activeDate,
        );
        return PluginActionResult(notice: resolved);
      case 'setStorage':
        if (!plugin.hasPermission('storage:kv')) {
          return const PluginActionResult(
            notice: '插件缺少 storage:kv 权限',
            isError: true,
          );
        }
        final key = (params['key'] ?? '').toString().trim();
        if (key.isNotEmpty) {
          await updatePluginStorage(plugin.id, key, params['value']);
        }
        return PluginActionResult(notice: params['notice']?.toString());
      case 'incrementStorage':
        if (!plugin.hasPermission('storage:kv')) {
          return const PluginActionResult(
            notice: '插件缺少 storage:kv 权限',
            isError: true,
          );
        }
        final key = (params['key'] ?? 'counter').toString().trim();
        final delta = params['delta'] is num
            ? (params['delta'] as num).toInt()
            : 1;
        final curRaw = state.storageFor(plugin)[key];
        final cur = curRaw is num
            ? curRaw.toInt()
            : int.tryParse('$curRaw') ?? 0;
        await updatePluginStorage(plugin.id, key, cur + delta);
        return PluginActionResult(notice: params['notice']?.toString());
      case 'toggleChecklistItem':
        if (!plugin.hasPermission('storage:kv')) {
          return const PluginActionResult(
            notice: '插件缺少 storage:kv 权限',
            isError: true,
          );
        }
        final listKey = (params['storageKey'] ?? 'checklist').toString();
        final itemId = (params['itemId'] ?? '').toString();
        if (itemId.isNotEmpty) {
          final existing = state.storageFor(plugin)[listKey];
          final checked = existing is List
              ? existing.map((e) => e.toString()).toSet()
              : <String>{};
          if (!checked.remove(itemId)) checked.add(itemId);
          await updatePluginStorage(plugin.id, listKey, checked.toList());
        }
        return const PluginActionResult();
      case 'resetStorage':
        if (!plugin.hasPermission('storage:kv')) {
          return const PluginActionResult(
            notice: '插件缺少 storage:kv 权限',
            isError: true,
          );
        }
        await clearPluginStorage(plugin.id);
        return const PluginActionResult(notice: '已重置插件本地状态');
      case 'addHomework':
        if (!plugin.hasPermission('homework:write') ||
            !isPrivilegedAllowed(plugin, db)) {
          return const PluginActionResult(
            notice: '插件缺少 homework:write 权限或未获得本机高级授权',
            isError: true,
          );
        }
        final subjectId = (params['subjectId'] ?? '').toString().trim();
        final book = (params['book'] ?? '').toString().trim();
        if (subjectId.isEmpty ||
            book.isEmpty ||
            !ZuoyetieDateUtils.isValidDateKey(
              params['date']?.toString() ?? activeDate,
            )) {
          return const PluginActionResult(
            notice: '添加作业参数缺少 subjectId 或 book',
            isError: true,
          );
        }
        await ref
            .read(homeworkControllerProvider.notifier)
            .addHomework(
              subjectId: subjectId,
              book: book,
              detail: (params['detail'] ?? '').toString(),
              due: (params['due'] ?? '').toString(),
              note: (params['note'] ?? '').toString(),
              lessonTitle: (params['lessonTitle'] ?? '').toString(),
              dateKey: params['date']?.toString() ?? activeDate,
              manual: params['manual'] == true,
            );
        return PluginActionResult(
          notice: params['notice']?.toString() ?? '已添加作业：$book',
        );
      case 'navigateDate':
        final target = (params['date'] ?? '').toString().trim();
        if (ZuoyetieDateUtils.isValidDateKey(target)) {
          ref.read(homeworkControllerProvider.notifier).setDate(target);
        }
        return const PluginActionResult();
      case 'openPage':
        final key = (params['pageKey'] ?? '').toString().trim();
        if (!plugin.hasPermission('dock:page') ||
            !key.startsWith('${plugin.id}::')) {
          return const PluginActionResult(isError: true);
        }
        return PluginActionResult(openPageKey: key);
      case 'switchToBoard':
        openPage(null);
        return const PluginActionResult();
      default:
        return PluginActionResult(notice: '已执行插件动作：$actionId');
    }
  }

  Future<PluginActionResult> _applyActionSideEffects(
    ZuoyetiePluginManifest plugin,
    PluginActionResult result,
    String activeDate,
  ) async {
    if (result.isError) return result;
    final db = ref.read(homeworkControllerProvider).db;
    if (!_canRun(plugin) ||
        (plugin.isMortise
            ? !isPrivilegedAllowed(plugin, db)
            : nodeDenial(plugin, db) != null) ||
        result.syncResult?['ok'] == false) {
      return const PluginActionResult(isError: true, notice: '插件操作失败或授权已撤销');
    }
    final privOk = isPrivilegedAllowed(plugin, db);
    if (((result.addHomework != null || result.homeworkMutations.isNotEmpty) &&
            (!privOk ||
                !plugin.hasPermission('homework:write') ||
                ref.read(homeworkControllerProvider.notifier).readOnly)) ||
        (result.checkinMutations.isNotEmpty &&
            (!privOk || !plugin.hasPermission('checkin:write'))) ||
        (result.prefsPatches.isNotEmpty &&
            (!privOk ||
                (db.control.isActive &&
                    db.control.effectivePolicy.lockSettings))) ||
        (result.copyText != null && !plugin.hasPermission('clipboard:write')) ||
        (result.modalBody != null && !plugin.hasPermission('ui:modal')) ||
        (result.notice != null &&
            result.allow != false &&
            !plugin.hasPermission('ui:notify')) ||
        (result.openPageKey != null &&
            (!plugin.hasPermission('dock:page') ||
                !result.openPageKey!.startsWith('${plugin.id}::'))) ||
        (result.pageBodyOverride != null &&
            !plugin.hasPermission('dock:page')) ||
        (result.boardCardUpdates.isNotEmpty &&
            !plugin.hasPermission('board:widget')) ||
        (result.uiSlotUpdates.isNotEmpty &&
            !plugin.hasPermission('ui:slots')) ||
        (result.uiOverrideUpdates.isNotEmpty &&
            (!plugin.hasPermission('ui:override') || !privOk))) {
      return const PluginActionResult(isError: true, notice: '已拦截未授权的插件操作');
    }
    for (final e in result.settingPatches.entries) {
      if (e.key.startsWith('__host') ||
          !plugin.hasPermission('settings:register')) {
        continue;
      }
      await updatePluginSetting(plugin.id, e.key, e.value);
    }
    if (result.storagePatches.isNotEmpty &&
        plugin.hasPermission('storage:kv')) {
      for (final e in result.storagePatches.entries) {
        await updatePluginStorage(plugin.id, e.key, e.value);
      }
    }

    // v3 Open Platform: Apply homework mutations when `homework:write` + privileged consent are granted.
    final hwCtrl = ref.read(homeworkControllerProvider.notifier);
    if (plugin.hasPermission('homework:write') && privOk) {
      if (result.addHomework != null) {
        final m = result.addHomework!;
        final sid = (m['subjectId'] ?? '').toString().trim();
        final book = (m['book'] ?? '').toString().trim();
        if (sid.isNotEmpty &&
            book.isNotEmpty &&
            ZuoyetieDateUtils.isValidDateKey(
              m['date']?.toString() ?? activeDate,
            )) {
          await hwCtrl.addHomework(
            subjectId: sid,
            book: book,
            detail: (m['detail'] ?? '').toString(),
            due: (m['due'] ?? '').toString(),
            note: (m['note'] ?? '').toString(),
            lessonTitle: (m['lessonTitle'] ?? '').toString(),
            dateKey: m['date']?.toString() ?? activeDate,
            manual: m['manual'] == true,
          );
        }
      }
      for (final mut in result.homeworkMutations) {
        final op = (mut['op'] ?? '').toString().trim();
        final date = mut['date']?.toString() ?? activeDate;
        if (!ZuoyetieDateUtils.isValidDateKey(date)) continue;
        final sid = (mut['subjectId'] ?? '').toString().trim();
        switch (op) {
          case 'add':
            final book = (mut['book'] ?? '').toString().trim();
            if (sid.isNotEmpty && book.isNotEmpty) {
              await hwCtrl.addHomework(
                subjectId: sid,
                book: book,
                detail: (mut['detail'] ?? '').toString(),
                due: (mut['due'] ?? '').toString(),
                note: (mut['note'] ?? '').toString(),
                lessonTitle: (mut['lessonTitle'] ?? '').toString(),
                dateKey: date,
                manual: mut['manual'] == true,
              );
            }
          case 'update':
            final itemMap = mut['item'];
            final parsedItem = HomeworkItem.fromJson(itemMap);
            if (sid.isNotEmpty && parsedItem != null) {
              await hwCtrl.updateHomework(
                subjectId: sid,
                updated: parsedItem,
                dateKey: date,
              );
            }
          case 'delete':
            final itemId = (mut['itemId'] ?? '').toString().trim();
            if (sid.isNotEmpty && itemId.isNotEmpty) {
              await hwCtrl.deleteHomework(
                subjectId: sid,
                itemId: itemId,
                dateKey: date,
              );
            }
          case 'clearSubject':
            if (sid.isNotEmpty) {
              await hwCtrl.clearSubject(sid, dateKey: date);
            }
          case 'replaceDays':
            final rawDays = mut['days'];
            if (rawDays is Map) {
              try {
                await hwCtrl.applyPluginSyncedDays(
                  Map<String, dynamic>.from(rawDays),
                  replaceMatchedDates: mut['replaceDates'] != false,
                );
              } on FormatException catch (e) {
                return PluginActionResult(isError: true, notice: e.message);
              }
            }
        }
      }
    }

    // v3 Open Platform: Apply check-in mutations when `checkin:write` + consent are granted.
    if (result.checkinMutations.isNotEmpty &&
        plugin.hasPermission('checkin:write') &&
        privOk) {
      for (final mut in result.checkinMutations) {
        final op = (mut['op'] ?? '').toString().trim();
        final dk = (mut['date'] ?? activeDate).toString().trim();
        if (!ZuoyetieDateUtils.isValidDateKey(dk)) continue;
        final itemId = (mut['itemId'] ?? '').toString().trim();
        final seat = mut['seat'] is num ? (mut['seat'] as num).toInt() : 0;
        switch (op) {
          case 'register':
            if (itemId.isNotEmpty) hwCtrl.registerCheckinItem(dk, itemId);
          case 'unregister':
            if (itemId.isNotEmpty) hwCtrl.unregisterCheckinItem(dk, itemId);
          case 'toggleMissing':
            if (itemId.isNotEmpty && seat > 0) {
              hwCtrl.toggleMissingSeat(dk, itemId, seat);
            }
          case 'toggleLeave':
            if (seat > 0) hwCtrl.toggleLeaveSeat(dk, seat);
        }
      }
    }

    // v3 Open Platform: Apply host preference patches (theme / scale / showAiOrder / notePresets).
    if (result.prefsPatches.isNotEmpty && privOk) {
      final pMap = result.prefsPatches;
      if (pMap['theme'] is String && plugin.hasPermission('theme:write')) {
        await hwCtrl.setTheme((pMap['theme'] as String).trim());
      }
      if (pMap['scale'] is num && plugin.hasPermission('theme:write')) {
        await hwCtrl.setZoomScale((pMap['scale'] as num).toDouble());
      }
      if (pMap['showAiOrder'] is bool &&
          plugin.hasPermission('settings:write')) {
        await hwCtrl.setShowAiOrder(pMap['showAiOrder'] as bool);
      }
      if (pMap['notePresets'] is List &&
          (plugin.hasPermission('subjects:write') ||
              plugin.hasPermission('settings:write'))) {
        await hwCtrl.setNotePresets(
          UserPrefs.normalizeNotePresets(pMap['notePresets'] as List),
        );
      }
    }

    if (result.navigateDate != null &&
        ZuoyetieDateUtils.isValidDateKey(result.navigateDate)) {
      hwCtrl.setDate(result.navigateDate!);
    }
    if (result.pageBodyOverride != null) {
      final pageKey = result.overridePageKey ?? state.activePageKey;
      if (pageKey != null && pageKey.startsWith('${plugin.id}::')) {
        state = state.copyWith(
          dynamicPageBodies: <String, PluginUiNode>{
            ...state.dynamicPageBodies,
            pageKey: result.pageBodyOverride!,
          },
        );
      }
    }
    if (result.boardCardUpdates.isNotEmpty) {
      final next = Map<String, PluginBoardCardSpec?>.from(
        state.dynamicBoardCards,
      );
      for (final e in result.boardCardUpdates.entries) {
        next[plugin.fullBoardCardKey(e.key)] = e.value;
      }
      state = state.copyWith(dynamicBoardCards: next);
    }
    if (result.uiSlotUpdates.isNotEmpty) {
      final next = Map<String, PluginUiSlotSpec?>.from(state.dynamicUiSlots);
      for (final e in result.uiSlotUpdates.entries) {
        next[plugin.fullSlotKey(e.key)] = e.value;
      }
      state = state.copyWith(dynamicUiSlots: next);
    }
    if (result.uiOverrideUpdates.isNotEmpty) {
      final next = Map<String, PluginUiOverrideSpec?>.from(
        state.dynamicUiOverrides,
      );
      for (final e in result.uiOverrideUpdates.entries) {
        next[plugin.fullOverrideKey(e.key)] = e.value;
      }
      state = state.copyWith(dynamicUiOverrides: next);
    }
    return result;
  }

  Future<void> flushWrites() => _persistChain;

  Future<void> _persist() {
    final snapshot = PersistedPluginState(
      enabledMap: Map<String, bool>.from(state.enabledMap),
      settingsMap: <String, Map<String, dynamic>>{
        for (final e in state.settingsMap.entries)
          e.key: Map<String, dynamic>.from(e.value),
      },
      storageMap: <String, Map<String, dynamic>>{
        for (final e in state.storageMap.entries)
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
