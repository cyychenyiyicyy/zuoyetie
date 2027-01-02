import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mortise/mortise.dart';

import '../../core/theme/theme_pack.dart';
import '../../domain/entities/plugin_models.dart';
import 'homework_controller.dart';
import 'plugin_controller.dart';

/// Read-only Mortise host state projected into Zuoyetie's theme & slot layers.
class MortiseHostState {
  const MortiseHostState({
    required this.kernel,
    this.activeIds = const <String>{},
    this.faultedIds = const <String>{},
    this.themePack,
    this.revision = 0,
  });

  final MortiseKernel kernel;
  final Set<String> activeIds;
  final Set<String> faultedIds;
  final ThemePack? themePack;
  final int revision;

  bool hasSlot(String name) =>
      kernel.slots(name, SlotPosition.before).isNotEmpty ||
      kernel.slots(name, SlotPosition.after).isNotEmpty ||
      kernel.slots(name, SlotPosition.replace).isNotEmpty ||
      kernel.slots(name, SlotPosition.center).isNotEmpty ||
      kernel.slots(name, SlotPosition.background).isNotEmpty ||
      kernel.slots(name, SlotPosition.overlay).isNotEmpty ||
      kernel.slots(name, SlotPosition.foreground).isNotEmpty;

  MortiseHostState copyWith({
    Set<String>? activeIds,
    Set<String>? faultedIds,
    ThemePack? themePack,
    bool clearThemePack = false,
    int? revision,
  }) => MortiseHostState(
    kernel: kernel,
    activeIds: activeIds ?? this.activeIds,
    faultedIds: faultedIds ?? this.faultedIds,
    themePack: clearThemePack ? null : (themePack ?? this.themePack),
    revision: revision ?? this.revision,
  );
}

Color? _parseHexColor(dynamic raw) {
  if (raw is! String) return null;
  final s = raw.trim().replaceFirst('#', '');
  final hex = s.length == 3
      ? 'ff${s[0]}${s[0]}${s[1]}${s[1]}${s[2]}${s[2]}'
      : s.length == 6
      ? 'ff$s'
      : s.length == 8
      ? s
      : null;
  if (hex == null) return null;
  final v = int.tryParse(hex, radix: 16);
  return v == null ? null : Color(v);
}

String _hexRgb(Color c) =>
    '#${(c.toARGB32() & 0x00ffffff).toRadixString(16).padLeft(6, '0')}';

Color _blend(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

/// Translates Mortise theme tokens (`accent`, `canvas`, `ink`, `base`, `title`,
/// or M3 roles like `primary`/`surface`/`onSurface`) into a transient [ThemePack].
/// Returns null if no valid color tokens exist so Zuoyetie cleanly falls back.
ThemePack? mortiseThemeToPack(Map<String, dynamic> tokens) {
  if (tokens.isEmpty) return null;
  final primary =
      _parseHexColor(tokens['primary']) ?? _parseHexColor(tokens['accent']);
  final surface =
      _parseHexColor(tokens['surface']) ?? _parseHexColor(tokens['canvas']);
  final onSurface =
      _parseHexColor(tokens['onSurface']) ?? _parseHexColor(tokens['ink']);
  if (primary == null && surface == null && onSurface == null) return null;

  final explicitBase = tokens['base']?.toString().trim().toLowerCase();
  final bool isDark = switch (explicitBase) {
    'dark' => true,
    'light' => false,
    _ => surface != null && surface.computeLuminance() < 0.35,
  };

  final resolvedSurface =
      surface ?? (isDark ? const Color(0xFF141816) : const Color(0xFFF6F8F7));
  final resolvedPrimary =
      primary ?? (isDark ? const Color(0xFF7FD7B5) : const Color(0xFF156E55));
  final resolvedOnSurface =
      onSurface ?? (isDark ? const Color(0xFFEDF2EE) : const Color(0xFF18221D));
  final onPrimary = resolvedPrimary.computeLuminance() > 0.55
      ? const Color(0xFF10201A)
      : const Color(0xFFFFFFFF);
  final containerTint = isDark
      ? const Color(0xFFFFFFFF)
      : const Color(0xFF000000);
  final low = _blend(resolvedSurface, containerTint, isDark ? 0.05 : 0.03);
  final mid = _blend(resolvedSurface, containerTint, isDark ? 0.09 : 0.055);
  final high = _blend(resolvedSurface, containerTint, isDark ? 0.13 : 0.08);
  final highest = _blend(resolvedSurface, containerTint, isDark ? 0.18 : 0.11);
  final primaryContainer = _blend(
    resolvedSurface,
    resolvedPrimary,
    isDark ? 0.28 : 0.16,
  );
  final onPrimaryContainer = isDark
      ? _blend(resolvedPrimary, const Color(0xFFFFFFFF), 0.65)
      : _blend(resolvedPrimary, const Color(0xFF000000), 0.45);
  final onSurfaceVariant = _blend(resolvedOnSurface, resolvedSurface, 0.32);
  final outlineVariant = _blend(resolvedSurface, resolvedOnSurface, 0.18);

  final title = (tokens['title'] ?? tokens['name'] ?? 'Mortise 主题')
      .toString()
      .trim();
  final safeName = title.isEmpty
      ? 'Mortise 主题'
      : (title.length > 36 ? title.substring(0, 36) : title);

  try {
    return ThemePack.fromExtension(<String, dynamic>{
      'schema': 1,
      'id': 'mortise-active-theme',
      'name': safeName,
      'base': isDark ? 'dark' : 'light',
      'colors': <String, dynamic>{
        'surface': _hexRgb(resolvedSurface),
        'surfaceContainerLow': _hexRgb(low),
        'surfaceContainer': _hexRgb(mid),
        'surfaceContainerHigh': _hexRgb(high),
        'surfaceContainerHighest': _hexRgb(highest),
        'onSurface': _hexRgb(resolvedOnSurface),
        'onSurfaceVariant': _hexRgb(onSurfaceVariant),
        'primary': _hexRgb(resolvedPrimary),
        'onPrimary': _hexRgb(onPrimary),
        'primaryContainer': _hexRgb(primaryContainer),
        'onPrimaryContainer': _hexRgb(onPrimaryContainer),
        'outlineVariant': _hexRgb(outlineVariant),
      },
    });
  } catch (_) {
    return null;
  }
}

/// Optional factory override for unit/widget tests (defaults to [QuickJsRuntime.new]).
final mortiseRuntimeFactoryProvider = Provider<MortiseRuntime Function()>(
  (_) => QuickJsRuntime.new,
);

final mortiseHostProvider =
    NotifierProvider<MortiseHostController, MortiseHostState>(
      MortiseHostController.new,
    );

/// Bridges Zuoyetie's unified extension registry to the embedded [MortiseKernel].
/// Minimal closed loop: pure themes + read-only slots + read-only host snapshot,
/// with clean fallback to the standard board on disable or runtime fault.
class MortiseHostController extends Notifier<MortiseHostState> {
  late MortiseKernel _kernel;
  final Map<String, String> _activeDigests = <String, String>{};
  final Set<String> _faulted = <String>{};
  Future<void> _syncChain = Future<void>.value();
  bool _disposed = false;
  bool _ready = false;

  @override
  MortiseHostState build() {
    _disposed = false;
    _ready = false;
    final runtimeFactory = ref.read(mortiseRuntimeFactoryProvider);
    _kernel = MortiseKernel(
      runtimeFactory: runtimeFactory,
      // Minimal closed loop: no network egress and no mutating host commands.
      fetch: null,
      command: null,
      read: _handleHostRead,
      onFault: _handleFault,
    );

    final reduceMotion = ref.read(
      homeworkControllerProvider.select((s) => s.db.prefs.reduceMotion),
    );
    // Apply initial visibility BEFORE attaching listener so build() never
    // reads uninitialized `state`.
    _kernel.visibility(reduceMotion: reduceMotion);
    _kernel.addListener(_onKernelChanged);

    ref.onDispose(() {
      _disposed = true;
      _ready = false;
      _kernel.removeListener(_onKernelChanged);
      _kernel.dispose();
    });

    ref.listen<bool>(
      homeworkControllerProvider.select((s) => s.db.prefs.reduceMotion),
      (_, next) {
        if (!_disposed) _kernel.visibility(reduceMotion: next);
      },
    );

    ref.listen<List<ZuoyetiePluginManifest>>(
      pluginControllerProvider.select((s) => s.activeMortiseExtensions),
      (_, next) => _scheduleSync(next),
    );

    final initialActive = ref
        .read(pluginControllerProvider)
        .activeMortiseExtensions;
    _ready = true;
    if (initialActive.isNotEmpty) {
      Future.microtask(() {
        if (!_disposed) _scheduleSync(initialActive);
      });
    }

    return MortiseHostState(kernel: _kernel);
  }

  /// Safe read-only snapshot exposed to Mortise extensions granted `host:read`.
  dynamic _handleHostRead(String pluginId, String name, dynamic value) {
    final hw = ref.read(homeworkControllerProvider);
    final db = hw.db;
    final date = hw.activeDate;
    final dayMap = db.dayMap(date);
    return switch (name) {
      'date' => date,
      'homeworkCount' => db.totalCountForDate(date),
      'subjectCount' => dayMap.length,
      'className' => db.control.className,
      'theme' => db.prefs.theme,
      'subjects' => [
        for (final entry in dayMap.entries)
          <String, dynamic>{
            'id': entry.key,
            'name': db.subject(entry.key)?.name ?? entry.key,
            'count': entry.value.length,
          },
      ],
      _ => null,
    };
  }

  void _handleFault(String id) {
    if (_disposed) return;
    _faulted.add(id);
    _activeDigests.remove(id);
    _emitState();
  }

  void _onKernelChanged() {
    if (_disposed) return;
    _emitState();
  }

  void _emitState() {
    if (_disposed || !_ready || !ref.mounted) return;
    final pack = mortiseThemeToPack(_kernel.theme);
    state = state.copyWith(
      activeIds: Set<String>.unmodifiable(_activeDigests.keys),
      faultedIds: Set<String>.unmodifiable(_faulted),
      themePack: pack,
      clearThemePack: pack == null,
      revision: state.revision + 1,
    );
  }

  void _scheduleSync(List<ZuoyetiePluginManifest> desired) {
    if (desired.isEmpty && _activeDigests.isEmpty) return;
    _syncChain = _syncChain.then((_) => _syncExtensions(desired)).catchError((
      _,
    ) {});
  }

  /// Public hook for tests to await pending kernel mount/unmount syncs.
  Future<void> waitForSync() async {
    await Future<void>.delayed(Duration.zero);
    await _syncChain;
  }

  Future<void> _syncExtensions(List<ZuoyetiePluginManifest> desired) async {
    if (_disposed) return;
    final desiredById = <String, ZuoyetiePluginManifest>{
      for (final p in desired)
        if (p.mortise != null) p.id: p,
    };

    // 1. Disable extensions that were turned off, unapproved, blocked, or removed.
    for (final existingId in _activeDigests.keys.toList()) {
      final target = desiredById[existingId];
      if (target == null || target.mortise!.digest != _activeDigests[existingId]) {
        _kernel.disable(existingId);
        _activeDigests.remove(existingId);
        if (target == null) _faulted.remove(existingId);
      }
    }

    // 2. Install & enable newly active extensions.
    var priority = desired.length;
    for (final plugin in desired) {
      if (_disposed) return;
      final meta = plugin.mortise;
      if (meta == null) continue;
      if (_activeDigests[plugin.id] == meta.digest && _kernel[plugin.id] != null) {
        priority--;
        continue;
      }
      _faulted.remove(plugin.id);
      try {
        await _kernel.install(
          meta.package,
          approve: (_) => true,
          allowDowngrade: true,
        );
        if (_disposed) return;
        await _kernel.enable(plugin.id, priority: priority--);
        if (_disposed) return;
        _activeDigests[plugin.id] = meta.digest;
      } catch (_) {
        _kernel.disable(plugin.id);
        _activeDigests.remove(plugin.id);
        _faulted.add(plugin.id);
      }
    }

    _emitState();
  }
}
