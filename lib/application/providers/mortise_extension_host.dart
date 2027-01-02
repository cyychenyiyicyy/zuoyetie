import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mortise/mortise.dart';

import '../../core/theme/theme_pack.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/plugin_models.dart';
import 'homework_controller.dart';
import 'plugin_controller.dart';

/// Live Mortise host state projected into Zuoyetie's theme, slot, override & board layers.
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

/// Optional network fetch transport override for deterministic tests.
/// When null (default), [MortiseHostController] creates an anonymous [httpFetch]
/// client strictly gated by per-package `net:fetch` permission and explicit `domains`.
final mortiseFetchProvider = Provider<Fetch?>((_) => null);

/// Optional clipboard writer override for tests.
final mortiseClipboardWriterProvider = Provider<Future<void> Function(String)>(
  (_) => (text) => Clipboard.setData(ClipboardData(text: text)),
);

final mortiseHostProvider =
    NotifierProvider<MortiseHostController, MortiseHostState>(
      MortiseHostController.new,
    );

/// Live toast/SnackBar messages emitted by Mortise extensions granted `ui:notify`.
final mortiseNoticesProvider = StreamProvider<String>(
  (ref) => ref.watch(mortiseHostProvider.notifier).notices,
);

class _ZuoyetieMortiseStore implements MortiseStore {
  _ZuoyetieMortiseStore(this._readCtrl);
  final PluginController Function() _readCtrl;

  @override
  Future<String?> read(String id) async {
    final raw = _readCtrl().readInternalStorage(id, '__hostMortiseStore');
    return raw is String && raw.isNotEmpty ? raw : null;
  }

  @override
  Future<void> write(String id, String? record) async {
    Map<String, dynamic>? kvValues;
    if (record != null) {
      try {
        final decoded = jsonDecode(record);
        if (decoded is Map && decoded['kv'] is Map) {
          kvValues = Map<String, dynamic>.from(decoded['kv'] as Map);
        }
      } catch (_) {
        kvValues = null;
      }
    }
    await _readCtrl().writeMortiseKvStore(id, record, kvValues: kvValues);
  }
}

class _PendingRpc {
  _PendingRpc(this.ownerId, this.completer);
  final String ownerId;
  final Completer<Map<String, dynamic>?> completer;
}

class _RegisteredHandlers {
  final Set<String> actions = <String>{};
  final Set<String> hooks = <String>{};
}

/// Bridges Zuoyetie's unified extension registry to the embedded [MortiseKernel].
/// Exposes full ZTP/ZYP capabilities (reads, mutations, slots, overrides, hooks,
/// sync providers, durable KV, controlled HTTPS fetch, notifications, clipboard,
/// settings & full ThemePack/ThemeCanvas themes) under strict per-digest consent
/// and QuickJS-NG sandbox isolation.
class MortiseHostController extends Notifier<MortiseHostState> {
  late MortiseKernel _kernel;
  http.Client? _ownedHttpClient;
  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;

  final Map<String, String> _activeDigests = <String, String>{};
  final Map<String, ZuoyetiePluginManifest> _activeManifests =
      <String, ZuoyetiePluginManifest>{};
  final Map<String, _RegisteredHandlers> _handlers =
      <String, _RegisteredHandlers>{};
  final Map<String, _PendingRpc> _pendingRpcs = <String, _PendingRpc>{};
  final Map<String, DateTime> _lastNoticeAt = <String, DateTime>{};
  final Set<String> _faulted = <String>{};
  Future<void> _syncChain = Future<void>.value();
  int _rpcSeq = 0;
  bool _disposed = false;
  bool _ready = false;

  @override
  MortiseHostState build() {
    _disposed = false;
    _ready = false;
    final runtimeFactory = ref.read(mortiseRuntimeFactoryProvider);
    final customFetch = ref.read(mortiseFetchProvider);
    if (customFetch == null) {
      _ownedHttpClient = http.Client();
    }
    final transport = customFetch ?? httpFetch(_ownedHttpClient!);
    final store = _ZuoyetieMortiseStore(
      () => ref.read(pluginControllerProvider.notifier),
    );

    _kernel = MortiseKernel(
      runtimeFactory: runtimeFactory,
      fetch: (uri) => _guardedFetch(uri, transport),
      store: store,
      read: _handleHostRead,
      command: _handleHostCommand,
      onFault: _handleFault,
    );

    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    pluginCtrl.mortiseActionRunner = _runMortiseAction;
    pluginCtrl.mortiseHookRunner = _runMortiseBeforeHook;
    pluginCtrl.mortiseAfterHookEmitter = _emitMortiseAfterHook;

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
      if (pluginCtrl.mortiseActionRunner == _runMortiseAction) {
        pluginCtrl.mortiseActionRunner = null;
      }
      if (pluginCtrl.mortiseHookRunner == _runMortiseBeforeHook) {
        pluginCtrl.mortiseHookRunner = null;
      }
      if (pluginCtrl.mortiseAfterHookEmitter == _emitMortiseAfterHook) {
        pluginCtrl.mortiseAfterHookEmitter = null;
      }
      for (final rpc in _pendingRpcs.values) {
        if (!rpc.completer.isCompleted) rpc.completer.complete(null);
      }
      _pendingRpcs.clear();
      _handlers.clear();
      _activeManifests.clear();
      _kernel.removeListener(_onKernelChanged);
      _kernel.dispose();
      _ownedHttpClient?.close();
      _ownedHttpClient = null;
      unawaited(_notices.close());
    });

    ref.listen<bool>(
      homeworkControllerProvider.select((s) => s.db.prefs.reduceMotion),
      (_, next) {
        if (!_disposed) _kernel.visibility(reduceMotion: next);
      },
    );

    ref.listen<String>(
      pluginControllerProvider.select((s) => s.activeMortiseSignature),
      (_, _) {
        if (!_disposed) {
          _scheduleSync(ref.read(pluginControllerProvider).activeMortiseExtensions);
        }
      },
    );

    // Notify active Mortise extensions immediately when their own settings change.
    ref.listen<Map<String, Map<String, dynamic>>>(
      pluginControllerProvider.select((s) => s.settingsMap),
      (prev, next) {
        if (_disposed || prev == null || identical(prev, next)) return;
        for (final entry in _activeManifests.entries) {
          final id = entry.key;
          if (jsonEncode(prev[id]) != jsonEncode(next[id])) {
            final cleanSettings = _sanitizedSettings(entry.value);
            _kernel.emit('zuoyetie:settings:$id', cleanSettings);
          }
        }
      },
    );

    // Notify active Mortise extensions when relevant board/homework context changes.
    ref.listen(homeworkControllerProvider, (prev, next) {
      if (_disposed || prev == null || _activeManifests.isEmpty) return;
      final dateChanged = prev.activeDate != next.activeDate;
      final daysChanged = !identical(prev.db.days, next.db.days);
      final checkinChanged = !identical(prev.db.checkin, next.db.checkin);
      final subjectsChanged = !identical(prev.db.subjects, next.db.subjects);
      final themeChanged = prev.db.prefs.theme != next.db.prefs.theme;
      if (!dateChanged &&
          !daysChanged &&
          !checkinChanged &&
          !subjectsChanged &&
          !themeChanged) {
        return;
      }
      for (final plugin in _activeManifests.values) {
        if (!plugin.hasPermission('host:read')) continue;
        final relevant =
            dateChanged ||
            (daysChanged && plugin.hasPermission('homework:read')) ||
            (checkinChanged && plugin.hasPermission('checkin:read')) ||
            (subjectsChanged && plugin.hasPermission('subjects:read')) ||
            (themeChanged && plugin.hasPermission('theme:read'));
        if (!relevant) continue;
        _kernel.emit('zuoyetie:context:${plugin.id}', <String, dynamic>{
          'activeDate': next.activeDate,
          'homeworkCount': next.db.totalCountForDate(next.activeDate),
          'subjectCount': next.db.dayMap(next.activeDate).length,
          if (plugin.hasPermission('theme:read')) 'theme': next.db.prefs.theme,
        });
      }
    });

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

  /// Strictly enforces explicit non-empty domain allowlists on top of
  /// MortiseKernel's HTTPS 443 + no-redirect + 256 KiB fetch sandbox.
  Future<({int status, String body})> _guardedFetch(
    Uri uri,
    Fetch transport,
  ) async {
    final allowed = _activeManifests.values.any((plugin) {
      if (!plugin.hasPermission('net:fetch')) return false;
      final domains = plugin.mortise?.package.domains;
      return domains != null && domains.isNotEmpty && domains.contains(uri.host);
    });
    if (!allowed) {
      throw StateError('Fetch denied: domain not declared in manifest.domains');
    }
    return transport(uri);
  }

  Map<String, dynamic> _sanitizedSettings(ZuoyetiePluginManifest plugin) {
    final reg = ref.read(pluginControllerProvider);
    final raw = reg.settingsFor(plugin);
    return <String, dynamic>{
      for (final e in raw.entries)
        if (!e.key.startsWith('__host')) e.key: e.value,
    };
  }

  /// Permission-gated host read API exposed to Mortise extensions granted `host:read`.
  dynamic _handleHostRead(String pluginId, String name, dynamic value) {
    final plugin = _activeManifests[pluginId];
    if (plugin == null) return null;
    final hw = ref.read(homeworkControllerProvider);
    final db = hw.db;
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    if (!pluginCtrl.isPrivilegedAllowed(plugin, db)) return null;
    final date = hw.activeDate;
    final dayMap = db.dayMap(date);
    final subjectNames = <String, String>{
      for (final s in db.allSubjects) s.id: s.name,
    };

    switch (name) {
      case 'date':
        return date;
      case 'homeworkCount':
        return db.totalCountForDate(date);
      case 'subjectCount':
        return dayMap.length;
      case 'className':
        return db.control.className;
      case 'theme':
        return db.prefs.theme;
      case 'settings':
        return _sanitizedSettings(plugin);
      case 'subjects':
        return [
          for (final entry in dayMap.entries)
            <String, dynamic>{
              'id': entry.key,
              'name': subjectNames[entry.key] ?? entry.key,
              'count': entry.value.length,
            },
        ];
      case 'subjectsDetail':
        if (!plugin.hasPermission('subjects:read')) {
          throw StateError('Denied: missing permission subjects:read');
        }
        return <String, dynamic>{
          'subjects': [
            for (final s in db.allSubjects)
              <String, dynamic>{
                'id': s.id,
                'name': s.name,
                'books': db.booksOf(s.id).map((b) => b.toJson()).toList(),
                'words': db.wordsOf(s.id),
              },
          ],
          'notePresets': db.prefs.effectiveNotePresets,
        };
      case 'homework':
        if (!plugin.hasPermission('homework:read')) {
          throw StateError('Denied: missing permission homework:read');
        }
        return <String, dynamic>{
          for (final e in dayMap.entries)
            e.key: e.value
                .map(
                  (it) => <String, dynamic>{
                    ...it.toJson(),
                    'subjectName': subjectNames[e.key] ?? e.key,
                  },
                )
                .toList(),
        };
      case 'recentDays':
        if (!plugin.hasPermission('homework:read')) {
          throw StateError('Denied: missing permission homework:read');
        }
        final sortedDates = db.days.keys.toList()
          ..sort((a, b) => b.compareTo(a));
        return <String, dynamic>{
          for (final dk in sortedDates.take(7))
            dk: <String, dynamic>{
              for (final e in db.dayMap(dk).entries)
                e.key: <String, dynamic>{
                  'subjectName': subjectNames[e.key] ?? e.key,
                  'items': e.value.map((it) => it.toJson()).toList(),
                },
            },
        };
      case 'checkin':
        if (!plugin.hasPermission('checkin:read')) {
          throw StateError('Denied: missing permission checkin:read');
        }
        final rec = db.checkin.recordFor(date);
        return <String, dynamic>{
          ...rec.toJson(),
          'seatCount': db.checkin.seatConfig.seatCount,
          'activeSeatCount': db.checkin.seatConfig.activeSeats.length,
        };
      case 'context':
        if (!plugin.hasPermission('theme:read')) {
          throw StateError('Denied: missing permission theme:read');
        }
        return <String, dynamic>{
          'theme': db.prefs.theme,
          'scale': db.prefs.scale,
          'orgName': db.control.orgName,
          'className': db.control.className,
          'enrolled': db.control.isActive,
        };
      case 'hostPrefs':
        if (!plugin.hasPermission('settings:read')) {
          throw StateError('Denied: missing permission settings:read');
        }
        return db.prefs.toJson();
      case 'storage':
        if (!plugin.hasPermission('storage:kv')) {
          throw StateError('Denied: missing permission storage:kv');
        }
        return ref.read(pluginControllerProvider).storageFor(plugin);
      case 'all':
        return pluginCtrl.runtimePayloadFor(plugin, db, date, const {});
      default:
        return null;
    }
  }

  /// Permission-gated host command API exposed to Mortise extensions granted `host:command`.
  Future<dynamic> _handleHostCommand(
    String pluginId,
    String name,
    dynamic value,
  ) async {
    final plugin = _activeManifests[pluginId];
    if (plugin == null) throw StateError('Extension not active');
    final hwState = ref.read(homeworkControllerProvider);
    final db = hwState.db;
    final activeDate = hwState.activeDate;
    final hwCtrl = ref.read(homeworkControllerProvider.notifier);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    if (!pluginCtrl.isPrivilegedAllowed(plugin, db)) {
      throw StateError('Denied: extension approval revoked');
    }

    Map<String, dynamic> asMap(dynamic raw) =>
        raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};

    switch (name) {
      case 'zuoyetie.reply':
        final m = asMap(value);
        final reqId = m['requestId']?.toString();
        if (reqId == null) return false;
        final pending = _pendingRpcs[reqId];
        if (pending == null || pending.ownerId != pluginId) return false;
        _pendingRpcs.remove(reqId);
        if (!pending.completer.isCompleted) {
          final res = m['result'];
          pending.completer.complete(
            res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{},
          );
        }
        return true;

      case 'zuoyetie.registerHandlers':
        final m = asMap(value);
        final reg = _handlers.putIfAbsent(pluginId, _RegisteredHandlers.new);
        if (m['actions'] is List) {
          reg.actions
            ..clear()
            ..addAll((m['actions'] as List).map((e) => e.toString()));
        }
        if (m['hooks'] is List) {
          reg.hooks
            ..clear()
            ..addAll((m['hooks'] as List).map((e) => e.toString()));
        }
        return true;

      case 'ui.notify':
        if (!plugin.hasPermission('ui:notify')) {
          throw StateError('Denied: missing permission ui:notify');
        }
        final msg = (value is Map ? value['message'] : value)
            ?.toString()
            .trim();
        if (msg == null || msg.isEmpty) return false;
        final clipped = msg.length > 300 ? msg.substring(0, 300) : msg;
        final now = DateTime.now();
        final last = _lastNoticeAt[pluginId];
        if (last != null && now.difference(last).inMilliseconds < 500) {
          return false;
        }
        _lastNoticeAt[pluginId] = now;
        if (!_disposed && !_notices.isClosed) {
          _notices.add('${plugin.name} · $clipped');
        }
        return true;

      case 'clipboard.write':
        if (!plugin.hasPermission('clipboard:write')) {
          throw StateError('Denied: missing permission clipboard:write');
        }
        final text = (value is Map ? value['text'] : value)?.toString() ?? '';
        if (text.length > 262144) throw StateError('Clipboard payload too large');
        await ref.read(mortiseClipboardWriterProvider)(text);
        return true;

      case 'board.navigateDate':
        final target = (value is Map ? value['date'] : value)?.toString().trim();
        if (target == null || !ZuoyetieDateUtils.isValidDateKey(target)) {
          throw StateError('Invalid date key');
        }
        hwCtrl.setDate(target);
        return true;

      case 'board.switchMode':
        final modeStr = (value is Map ? value['mode'] : value)?.toString().trim();
        if (modeStr == 'checkin') {
          pluginCtrl.openPage(null);
          hwCtrl.setMode(BoardMode.checkin);
          return true;
        }
        if (modeStr == 'board') {
          pluginCtrl.openPage(null);
          hwCtrl.setMode(BoardMode.board);
          return true;
        }
        throw StateError('Unknown board mode: $modeStr');

      case 'page.open':
        if (!plugin.hasPermission('dock:page')) {
          throw StateError('Denied: missing permission dock:page');
        }
        final rawKey = (value is Map ? value['pageKey'] ?? value['id'] : value)
            ?.toString()
            .trim();
        if (rawKey == null || rawKey.isEmpty) {
          throw StateError('Missing page key');
        }
        final fullKey = rawKey.contains('::')
            ? rawKey
            : plugin.fullPageKey(rawKey);
        if (!fullKey.startsWith('${plugin.id}::')) {
          throw StateError('Cannot open another plugin page');
        }
        pluginCtrl.openPage(fullKey);
        return true;

      case 'page.close':
        if (!plugin.hasPermission('dock:page')) {
          throw StateError('Denied: missing permission dock:page');
        }
        pluginCtrl.openPage(null);
        return true;

      case 'page.override':
        if (!plugin.hasPermission('dock:page')) {
          throw StateError('Denied: missing permission dock:page');
        }
        final m = asMap(value);
        final pageId = (m['pageKey'] ?? m['id'] ?? '').toString().trim();
        if (pageId.isEmpty || m['body'] is! Map) {
          throw StateError('Invalid page override');
        }
        final fullKey = pageId.contains('::')
            ? pageId
            : plugin.fullPageKey(pageId);
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(
            overridePageKey: fullKey,
            pageBodyOverride: PluginUiNode.fromJson(m['body']),
          ),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'Page override denied');
        return true;

      case 'settings.set':
        if (!plugin.hasPermission('settings:register')) {
          throw StateError('Denied: missing permission settings:register');
        }
        final m = asMap(value);
        final key = (m['key'] ?? '').toString().trim();
        if (key.isEmpty || key.startsWith('__host')) {
          throw StateError('Invalid setting key');
        }
        await pluginCtrl.updatePluginSetting(plugin.id, key, m['value']);
        return true;

      case 'theme.set':
        if (!plugin.hasPermission('theme:write')) {
          throw StateError('Denied: missing permission theme:write');
        }
        if (db.control.isActive && db.control.effectivePolicy.lockTheme) {
          throw StateError('Theme locked by Central Control');
        }
        final themeId = (value is Map ? value['theme'] : value)
            ?.toString()
            .trim();
        if (themeId == null || themeId.isEmpty) {
          throw StateError('Missing theme id');
        }
        await hwCtrl.setTheme(themeId);
        return true;

      case 'theme.setScale':
        if (!plugin.hasPermission('theme:write')) {
          throw StateError('Denied: missing permission theme:write');
        }
        if (db.control.isActive && db.control.effectivePolicy.lockScale) {
          throw StateError('Scale locked by Central Control');
        }
        final rawScale = value is Map ? value['scale'] : value;
        if (rawScale is! num || !rawScale.isFinite) {
          throw StateError('Invalid scale');
        }
        await hwCtrl.setZoomScale(rawScale.toDouble());
        return true;

      case 'prefs.patch':
        final m = asMap(value);
        if (m.isEmpty) return false;
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(prefsPatches: m),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'Prefs patch denied');
        return true;

      case 'homework.add':
      case 'homework.update':
      case 'homework.delete':
      case 'homework.clearSubject':
      case 'homework.replaceDays':
        if (!plugin.hasPermission('homework:write')) {
          throw StateError('Denied: missing permission homework:write');
        }
        if (db.control.isManagedDevice) {
          throw StateError('homework:write is disallowed on managed devices');
        }
        final m = asMap(value);
        final op = name.split('.').last;
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(
            homeworkMutations: <Map<String, dynamic>>[
              <String, dynamic>{...m, 'op': op},
            ],
          ),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'Homework write denied');
        return true;

      case 'checkin.mutate':
        if (!plugin.hasPermission('checkin:write')) {
          throw StateError('Denied: missing permission checkin:write');
        }
        if (db.control.isManagedDevice) {
          throw StateError('checkin:write is disallowed on managed devices');
        }
        final list = value is List
            ? value
                .whereType<Map<dynamic, dynamic>>()
                .map(Map<String, dynamic>.from)
                .toList()
            : <Map<String, dynamic>>[asMap(value)];
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(checkinMutations: list),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'Checkin write denied');
        return true;

      case 'boardCard.set':
      case 'boardCard.remove':
        if (!plugin.hasPermission('board:widget')) {
          throw StateError('Denied: missing permission board:widget');
        }
        final m = asMap(value);
        final id = (m['id'] ?? '').toString().trim();
        if (id.isEmpty) throw StateError('Missing boardCard id');
        final updates = <String, dynamic>{
          id: name == 'boardCard.remove' ? null : m,
        };
        final parsed = PluginActionResult.parseBoardCardUpdates(updates);
        if (parsed.isEmpty) throw StateError('Invalid boardCard spec');
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(boardCardUpdates: parsed),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'Board card update denied');
        return true;

      case 'uiSlot.set':
      case 'uiSlot.remove':
        if (!plugin.hasPermission('ui:slots')) {
          throw StateError('Denied: missing permission ui:slots');
        }
        final m = asMap(value);
        final id = (m['id'] ?? '').toString().trim();
        if (id.isEmpty) throw StateError('Missing uiSlot id');
        final updates = <String, dynamic>{
          id: name == 'uiSlot.remove' ? null : m,
        };
        final parsed = PluginActionResult.parseUiSlotUpdates(updates);
        if (parsed.isEmpty) throw StateError('Invalid uiSlot spec');
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(uiSlotUpdates: parsed),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'UI slot update denied');
        return true;

      case 'uiOverride.set':
      case 'uiOverride.remove':
        if (!plugin.hasPermission('ui:override')) {
          throw StateError('Denied: missing permission ui:override');
        }
        final m = asMap(value);
        final id = (m['id'] ?? '').toString().trim();
        if (id.isEmpty) throw StateError('Missing uiOverride id');
        final updates = <String, dynamic>{
          id: name == 'uiOverride.remove' ? null : m,
        };
        final parsed = PluginActionResult.parseUiOverrideUpdates(updates);
        if (parsed.isEmpty) throw StateError('Invalid uiOverride spec');
        final res = await pluginCtrl.applyMortiseActionResult(
          plugin,
          PluginActionResult(uiOverrideUpdates: parsed),
          activeDate,
        );
        if (res.isError) throw StateError(res.notice ?? 'UI override update denied');
        return true;

      default:
        throw UnsupportedError('Unknown host command: $name');
    }
  }

  /// Dispatches an RPC request to a specific active Mortise plugin and awaits its reply.
  Future<Map<String, dynamic>?> _callMortiseRpc({
    required String pluginId,
    required Map<String, dynamic> message,
    required Duration timeout,
  }) async {
    if (_disposed || _kernel[pluginId] == null) return null;
    final reqId = 'rpc-${++_rpcSeq}';
    final completer = Completer<Map<String, dynamic>?>();
    _pendingRpcs[reqId] = _PendingRpc(pluginId, completer);
    _kernel.emit('zuoyetie:request:$pluginId', <String, dynamic>{
      ...message,
      'requestId': reqId,
    });
    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      _pendingRpcs.remove(reqId);
      return null;
    }
  }

  Future<PluginActionResult?> _runMortiseAction(
    ZuoyetiePluginManifest plugin,
    String actionId,
    Map<String, dynamic> payload,
  ) async {
    if (_disposed || _kernel[plugin.id] == null) return null;
    final reg = _handlers[plugin.id];
    final handlesAction =
        reg != null &&
        (reg.actions.contains(actionId) || reg.actions.contains('*'));
    if (!handlesAction) return null;
    final raw = await _callMortiseRpc(
      pluginId: plugin.id,
      message: <String, dynamic>{
        'kind': 'action',
        'actionId': actionId,
        'payload': payload,
      },
      timeout: const Duration(seconds: 6),
    );
    if (raw == null) {
      return const PluginActionResult(
        isError: true,
        notice: 'Mortise 扩展响应超时或未返回结果',
      );
    }
    return PluginActionResult.fromJson(raw);
  }

  Future<PluginActionResult?> _runMortiseBeforeHook(
    ZuoyetiePluginManifest plugin,
    PluginHookSpec hook,
    String event,
    Map<String, dynamic> payload,
  ) async {
    if (_disposed || _kernel[plugin.id] == null) {
      return const PluginActionResult(
        isError: true,
        notice: 'Mortise 拦截扩展未就绪，已取消操作',
      );
    }
    final raw = await _callMortiseRpc(
      pluginId: plugin.id,
      message: <String, dynamic>{
        'kind': 'hook:before',
        'hookId': hook.id,
        'event': event,
        'payload': payload,
      },
      timeout: Duration(milliseconds: hook.timeoutMs),
    );
    if (raw == null) {
      return const PluginActionResult(
        isError: true,
        notice: 'Mortise 拦截校验超时，未保存更改',
      );
    }
    return PluginActionResult.fromJson(raw);
  }

  void _emitMortiseAfterHook(
    ZuoyetiePluginManifest plugin,
    String event,
    Map<String, dynamic> payload,
  ) {
    if (_disposed || _kernel[plugin.id] == null) return;
    _kernel.emit('zuoyetie:hook:after:${plugin.id}', <String, dynamic>{
      'event': event,
      'payload': payload,
    });
  }

  void _clearPluginRuntimeState(String id) {
    _activeDigests.remove(id);
    _activeManifests.remove(id);
    _handlers.remove(id);
    _lastNoticeAt.remove(id);
    for (final key in _pendingRpcs.keys.toList()) {
      final rpc = _pendingRpcs[key];
      if (rpc != null && rpc.ownerId == id) {
        _pendingRpcs.remove(key);
        if (!rpc.completer.isCompleted) rpc.completer.complete(null);
      }
    }
  }

  void _handleFault(String id) {
    if (_disposed) return;
    _faulted.add(id);
    _clearPluginRuntimeState(id);
    if (ref.mounted) {
      ref.read(pluginControllerProvider.notifier).clearDynamicStateForPlugin(id);
    }
    _emitState();
  }

  void _onKernelChanged() {
    if (_disposed) return;
    _emitState();
  }

  ThemePack? _resolveActiveThemePack() {
    // Prefer full schema-1 ThemePack (with ThemeCanvas) from active Mortise packages
    // in kernel priority order; otherwise fall back to scalar Mortise theme tokens.
    for (final ctx in _kernel.contexts) {
      final plugin = _activeManifests[ctx.id];
      final richPack = plugin?.mortise?.themePack;
      if (richPack != null && plugin!.hasPermission('theme:write')) {
        return richPack;
      }
    }
    return mortiseThemeToPack(_kernel.theme);
  }

  void _emitState() {
    if (_disposed || !_ready || !ref.mounted) return;
    final pack = _resolveActiveThemePack();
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
    final installedIds = ref.mounted
        ? ref.read(pluginControllerProvider).plugins.map((p) => p.id).toSet()
        : const <String>{};
    for (final existingId in _activeDigests.keys.toList()) {
      final target = desiredById[existingId];
      if (target == null ||
          target.mortise!.digest != _activeDigests[existingId]) {
        if (target == null && !installedIds.contains(existingId)) {
          await _kernel.uninstall(existingId, eraseStorage: true);
        } else {
          _kernel.disable(existingId);
        }
        _clearPluginRuntimeState(existingId);
        if (ref.mounted) {
          ref
              .read(pluginControllerProvider.notifier)
              .clearDynamicStateForPlugin(existingId);
        }
        if (target == null) _faulted.remove(existingId);
      }
    }

    // 2. Install & enable newly active extensions.
    var priority = desired.length;
    for (final plugin in desired) {
      if (_disposed) return;
      final meta = plugin.mortise;
      if (meta == null) continue;
      if (_activeDigests[plugin.id] == meta.digest &&
          _kernel[plugin.id] != null) {
        _activeManifests[plugin.id] = plugin;
        priority--;
        continue;
      }
      _faulted.remove(plugin.id);
      _activeManifests[plugin.id] = plugin;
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
        _clearPluginRuntimeState(plugin.id);
        _faulted.add(plugin.id);
      }
    }

    _emitState();
  }
}
