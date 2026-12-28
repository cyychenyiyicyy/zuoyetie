import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'app.dart';
import 'application/providers/homework_controller.dart';
import 'application/providers/unified_class_session.dart';
import 'core/theme/theme_pack.dart';
import 'data/repositories/local_homework_repository.dart';
import 'domain/entities/homework_db.dart';
import 'presentation/screens/main_board_screen.dart';
import 'presentation/widgets/dialogs/card_studio.dart';

bool get _isProjection =>
    Uri.base.queryParameters['projection'] == 'desktop' &&
    web.window.parent != web.window;

class _BrowserMemoryRepository extends LocalHomeworkRepository {
  @override
  Future<HomeworkDb> load() async {
    if (_isProjection) return HomeworkDb.blank();
    try {
      return HomeworkDb.blank().copyWith(
        prefs: UserPrefs.fromJson(
          jsonDecode(web.window.localStorage.getItem('zyt.prefs') ?? '{}'),
        ),
      );
    } catch (_) {
      return HomeworkDb.blank();
    }
  }

  static Future<void> savePreferences(UserPrefs prefs) async {
    try {
      web.window.localStorage.setItem('zyt.prefs', jsonEncode(prefs.toJson()));
    } catch (_) {
      // Private browsing may disable local storage.
    }
  }

  @override
  Future<void> save(HomeworkDb db) async {}
  @override
  Future<String> getDataDirectoryPath() async => '';
}

@JS('__zytConsumePrefetch')
external JSPromise<JSString> _zytConsumePrefetch(
  JSString kind,
  JSString refKey,
);

Future<Map<String, dynamic>?> _consumeWebPrefetch(
  String kind,
  String refKey,
) async {
  try {
    final raw = (await _zytConsumePrefetch(kind.toJS, refKey.toJS).toDart)
        .toDart;
    if (raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

http.Client _createBrowserHttpClient() =>
    BrowserClient()..withCredentials = true;

/// Resolves the origin + base path cleanly even when opened at `/`, `/c/:slug`, or `/m/`.
String _resolveServerBaseUrl() {
  final baseEl = web.document.querySelector('base');
  final baseHref = baseEl?.getAttribute('href') ?? '/';
  final resolved = Uri.base.resolve(baseHref);
  final path = resolved.path.replaceAll(RegExp(r'/+$'), '');
  return '${resolved.origin}$path';
}

/// Extracts optional initial class slug/id from `/c/:slug` or `?class=...`.
String _extractInitialClassRef() {
  final qClass = Uri.base.queryParameters['class']?.trim() ?? '';
  if (qClass.isNotEmpty) return qClass;
  final segs = Uri.base.pathSegments;
  final cIdx = segs.indexOf('c');
  if (cIdx >= 0 && cIdx + 1 < segs.length && segs[cIdx + 1].trim().isNotEmpty) {
    return segs[cIdx + 1].trim();
  }
  return '';
}

/// Extracts `#qr=zt_qr_...` single-use ticket and immediately clears it from the URL fragment.
String _consumeQrTicketFromHash() {
  final rawFrag = Uri.base.fragment;
  if (rawFrag.isEmpty) return '';
  final params = Uri.splitQueryString(rawFrag);
  final ticket = (params['qr'] ?? '').trim();
  if (ticket.isEmpty) return '';
  params.remove('qr');
  final nextFrag = params.isEmpty
      ? ''
      : '#${Uri(queryParameters: params).query}';
  final cleanPath =
      '${Uri.base.path}${Uri.base.hasQuery ? '?${Uri.base.query}' : ''}$nextFrag';
  try {
    web.window.history.replaceState(null, '', cleanPath);
  } catch (_) {}
  return ticket;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await ThemePack.loadBundled(rootBundle);
  } catch (_) {}
  runApp(
    ProviderScope(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(
          _BrowserMemoryRepository(),
        ),
        unifiedHttpClientFactoryProvider.overrideWithValue(
          _createBrowserHttpClient,
        ),
        if (!_isProjection)
          unifiedInitialPrefetchProvider.overrideWithValue(_consumeWebPrefetch),
        externalSyncHookProvider.overrideWith((ref) {
          return ExternalBoardSyncHook(
            savePreferences: _isProjection
                ? null
                : _BrowserMemoryRepository.savePreferences,
            isReadOnly: () =>
                _isProjection ||
                !ref.read(unifiedClassSessionProvider).editable,
            onBoardEdited: _isProjection
                ? (_) {}
                : (nextDb) => ref
                      .read(unifiedClassSessionProvider.notifier)
                      .schedulePushBoard(nextDb),
            onRequestAccess: _isProjection
                ? (_) async {}
                : (ctx) => showUnifiedUnlockDialog(ctx as BuildContext),
          );
        }),
        desktopProjectionProvider.overrideWithValue(_isProjection),
        if (!_isProjection)
          unifiedTopBarOverrideProvider.overrideWithValue(
            (context) => const UnifiedClassTopBar(),
          ),
      ],
      child: const _UnifiedWebRoot(),
    ),
  );
}

class _UnifiedWebRoot extends ConsumerStatefulWidget {
  const _UnifiedWebRoot();

  @override
  ConsumerState<_UnifiedWebRoot> createState() => _UnifiedWebRootState();
}

class _UnifiedWebRootState extends ConsumerState<_UnifiedWebRoot> {
  static final Set<int> _coreGlyphs = const String.fromEnvironment(
    'BOARD_COMMON',
  ).runes.toSet();

  Map<int, int>? _shardIndex;
  bool _loadingIndex = false;
  final Set<int> _loadedShards = <int>{};
  final Set<int> _loadingShards = <int>{};

  StreamSubscription<web.MessageEvent>? _messages;
  void _reply(String message) {
    web.window.parent?.postMessage(message.toJS, Uri.base.origin.toJS);
  }

  Future<void> _showFirstBoard() async {
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) web.window.dispatchEvent(web.Event('zyt:board-ready'));
  }

  BuildContext? _boardContext;
  bool _editing = false;

  Future<void> _editCard(String id) async {
    final ctx = _boardContext;
    final subject = ref.read(homeworkControllerProvider).db.subject(id);
    if (_editing || ctx == null || !ctx.mounted || subject == null) {
      _reply('zyt:editor-closed');
      return;
    }
    _editing = true;
    try {
      await showDialog<void>(
        context: ctx,
        barrierDismissible: false,
        builder: (_) => CardStudio(
          subject: subject,
          onDesignSaved: (style, theme) {
            final design = style == null
                ? null
                : {
                    'style': style.toJson()..remove('imageFile'),
                    'theme': theme,
                  };
            _reply('zyt:design:${jsonEncode({id: design})}');
          },
        ),
      );
    } finally {
      _editing = false;
      if (mounted) _reply('zyt:editor-closed');
    }
  }

  Future<void> _project(web.MessageEvent event) async {
    if (!mounted ||
        event.origin != Uri.base.origin ||
        event.source != web.window.parent) {
      return;
    }
    final data = event.data;
    if (data == null || !data.isA<JSString>()) return;
    final raw = (data as JSString).toDart;
    if (raw.startsWith('zyt:edit:')) {
      await _editCard(raw.substring('zyt:edit:'.length));
      return;
    }
    if (!raw.startsWith('zyt:board:')) return;
    try {
      final snapshot = jsonDecode(
        raw.substring('zyt:board:'.length),
      ) as Map<String, dynamic>;
      final ok = await ref
          .read(unifiedClassSessionProvider.notifier)
          .projectDesktop(snapshot, _resolveServerBaseUrl());
      if (!mounted || !ok) return;
      await _showFirstBoard();
      if (mounted) _reply('zyt:painted:${snapshot['serial']}');
    } catch (_) {
      if (mounted) _reply('zyt:failed');
    }
  }

  @override
  void dispose() {
    _messages?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final serverBase = _resolveServerBaseUrl();
      if (_isProjection) {
        _messages = web.window.onMessage.listen(_project);
        _reply('zyt:ready');
        return;
      }
      final preferredClass = _extractInitialClassRef();
      final qrTicket = _consumeQrTicketFromHash();
      unawaited(
        ref
            .read(unifiedClassSessionProvider.notifier)
            .connect(
              serverUrl: serverBase,
              preferredClass: preferredClass,
              qrTicket: qrTicket,
            )
            .whenComplete(_showFirstBoard),
      );
    });
  }

  /// Lazily loads ONLY the tiny ~120KB font shard(s) containing rare CJK glyphs
  /// not already embedded in `core.otf` — never fetching a 16MB full font or external CDN!
  Future<void> _ensureRareGlyphShards(HomeworkState hwState) async {
    if (_coreGlyphs.isEmpty) return;
    final sample = jsonEncode(<dynamic>[
      ...hwState.db.profiles.values.map((s) => s.name),
      ...hwState.db.control.announcements.map((a) => a.text),
      ...hwState.activeDayMap.values
          .expand((items) => items)
          .map((item) => item.toJson()),
    ]);

    final missing = <int>{};
    for (final rune in sample.runes) {
      if (rune >= 0x3400 && rune <= 0x9FFF && !_coreGlyphs.contains(rune)) {
        missing.add(rune);
      }
    }
    if (missing.isEmpty) return;

    if (_shardIndex == null) {
      if (_loadingIndex) return;
      _loadingIndex = true;
      try {
        final base = _resolveServerBaseUrl();
        final raw = await http.read(Uri.parse('$base/fonts/shards/index.json'));
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final parsed = <int, int>{};
          for (final entry in decoded.entries) {
            final shardId = int.tryParse(entry.key);
            if (shardId == null || entry.value is! String) continue;
            for (final cp in (entry.value as String).runes) {
              parsed[cp] = shardId;
            }
          }
          _shardIndex = parsed;
        }
      } catch (_) {
        // Retry transient errors on the next board change.
        _shardIndex = null;
      } finally {
        _loadingIndex = false;
      }
    }

    if (!mounted) return;
    final idx = _shardIndex;
    if (idx == null || idx.isEmpty) return;
    final neededShards = <int>{};
    for (final rune in missing) {
      final shard = idx[rune];
      if (shard != null &&
          !_loadedShards.contains(shard) &&
          !_loadingShards.contains(shard)) {
        neededShards.add(shard);
      }
    }
    for (final shard in neededShards) {
      _loadingShards.add(shard);
      unawaited(_loadSingleShard(shard));
    }
  }

  Future<void> _loadSingleShard(int shard) async {
    try {
      final base = _resolveServerBaseUrl();
      final bytes = await http.readBytes(
        Uri.parse('$base/fonts/shards/s$shard.otf'),
      );
      final loader = FontLoader('Noto Sans CJK SC')
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedShards.add(shard);
      if (mounted) setState(() {});
    } catch (_) {
      // Non-fatal: can retry on next update
    } finally {
      _loadingShards.remove(shard);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<HomeworkState>(homeworkControllerProvider, (prev, next) {
      if (prev?.activeDate != next.activeDate ||
          prev?.db.days != next.db.days ||
          prev?.db.profiles != next.db.profiles ||
          prev?.db.control.announcements != next.db.control.announcements) {
        unawaited(_ensureRareGlyphShards(next));
      }
    });

    final sess = ref.watch(unifiedClassSessionProvider);
    return ZuoyetieApp(
      enableSplash: false,
      overlayBuilder: _isProjection
          ? (ctx) {
              _boardContext = ctx;
              return const SizedBox.shrink();
            }
          : (sess.needsAuth && !sess.loading)
          ? (ctx) => Material(
              color: const Color(0xD8111A15),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Card(
                    margin: const EdgeInsets.all(20),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Image.asset('assets/icons/icon128.png', width: 56),
                          const SizedBox(height: 12),
                          Text(
                            sess.orgName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            sess.error.isNotEmpty
                                ? sess.error
                                : '请输入班级通行码解锁作业看板',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: () => showUnifiedUnlockDialog(ctx),
                            icon: const Icon(Icons.lock_open_rounded),
                            label: const Text('输入班级码解锁'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
    );
  }
}
