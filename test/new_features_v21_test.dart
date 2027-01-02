import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/layout/board_lpt_balancer.dart';
import 'package:zuoyetie/application/providers/central_control_controller.dart';
import 'package:zuoyetie/application/providers/device_usage.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_canvas.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/core/theme/zuoyetie_tokens.dart';
import 'package:zuoyetie/core/utils/qr_code_encoder.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/repositories/central_control_repository.dart';
import 'package:zuoyetie/data/repositories/signed_update_repository.dart';
import 'package:zuoyetie/domain/entities/ai_lab_models.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/mobile_access_qr_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/plugin_settings_section.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dock/bottom_dock.dart';
import 'package:zuoyetie/presentation/widgets/plugins/plugin_style_utils.dart';

class _MemHomeworkRepo implements HomeworkRepository {
  _MemHomeworkRepo(this._db);
  HomeworkDb _db;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async => _db = db;

  @override
  Future<String> getDataDirectoryPath() async => '/tmp/zuoyetie-v21-test';

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

class _MemPluginRepo extends PluginRepository {
  _MemPluginRepo(this._diskPlugins)
    : super(pluginsDirProvider: () async => '/tmp/zuoyetie-v21-plugins');

  final List<ZuoyetiePluginManifest> _diskPlugins;
  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async => _diskPlugins;

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async => _state = state;
}

class _FakeCentralRepo extends CentralControlRepository {
  _FakeCentralRepo();

  final List<String> requestedRoles = <String>[];
  final List<(String ticketId, bool revokeSession)> revokedTickets =
      <(String, bool)>[];

  @override
  Future<CentralDeviceStateSnapshot> fetchDeviceState(
    CentralControlConfig config, {
    String machineId = '',
    String macAddress = '',
  }) async {
    return CentralDeviceStateSnapshot(
      config: config,
      pendingCommands: const <CentralCommand>[],
    );
  }

  @override
  Future<Map<String, dynamic>> sendHeartbeat(
    CentralControlConfig config,
    Map<String, dynamic> telemetry, {
    String machineId = '',
    String macAddress = '',
  }) async => <String, dynamic>{'ok': true};

  @override
  Stream<CentralSseEvent> openEventStream(
    CentralControlConfig config,
    http.Client streamClient,
  ) {
    return StreamController<CentralSseEvent>().stream;
  }

  @override
  Future<MobileAccessQrInfo> createMobileAccessQr(
    CentralControlConfig config, {
    String role = 'edit',
    int ttlSec = 120,
  }) async {
    requestedRoles.add(role);
    final now = DateTime.now().millisecondsSinceEpoch;
    return MobileAccessQrInfo(
      ticketId: 'qr_test_${requestedRoles.length}',
      qrUrl: 'https://school.example.edu/m/?class=c1#qr=zt_qr_mock_token_1234567890',
      role: role,
      readOnlyForced: false,
      classId: config.classId,
      className: config.className,
      expiresAt: now + ttlSec * 1000,
      ttlSec: ttlSec,
      serverTime: now,
    );
  }

  @override
  Future<MobileAccessQrStatus> pollMobileAccessQr(
    CentralControlConfig config,
    String ticketId,
  ) async {
    return MobileAccessQrStatus(
      ticketId: ticketId,
      status: 'pending',
      role: requestedRoles.isEmpty ? 'edit' : requestedRoles.last,
      expiresAt: DateTime.now().millisecondsSinceEpoch + 60000,
      claimedAt: 0,
      canRevokeSession: false,
    );
  }

  @override
  Future<void> revokeMobileAccessQr(
    CentralControlConfig config,
    String ticketId, {
    bool revokeSession = false,
  }) async {
    revokedTickets.add((ticketId, revokeSession));
  }
}

/// Independent ISO/IEC 18004 QR verification helper (reads format bits, version bits,
/// unmasks data codewords, and decodes Byte-mode UTF-8 payload).
String _decodeQrMatrixBytePayload(QrMatrix qr) {
  final n = qr.size;
  int readBit(int r, int c) => qr.isDark(r, c) ? 1 : 0;

  // Read Format Info Copy 1 & Copy 2 and verify they are identical
  var fmt1 = 0;
  for (var i = 0; i <= 5; i++) {
    fmt1 = (fmt1 << 1) | readBit(8, i);
  }
  fmt1 = (fmt1 << 1) | readBit(8, 7);
  fmt1 = (fmt1 << 1) | readBit(8, 8);
  fmt1 = (fmt1 << 1) | readBit(7, 8);
  for (var i = 5; i >= 0; i--) {
    fmt1 = (fmt1 << 1) | readBit(i, 8);
  }

  var fmt2 = 0;
  for (var i = 0; i <= 6; i++) {
    fmt2 = (fmt2 << 1) | readBit(n - 1 - i, 8);
  }
  for (var i = 0; i <= 7; i++) {
    fmt2 = (fmt2 << 1) | readBit(8, n - 8 + i);
  }
  expect(fmt1, fmt2, reason: 'QR format info copy 1 & copy 2 must match');
  expect(qr.isDark(n - 8, 8), isTrue, reason: 'Dark module must be set');

  final unmaskedFmt = fmt1 ^ 0x5412;
  final ecLevelBits = (unmaskedFmt >> 13) & 0x3;
  final maskPattern = (unmaskedFmt >> 10) & 0x7;
  expect(ecLevelBits, 0, reason: 'EC Level M indicator must be 00');
  expect(maskPattern, qr.maskPattern);

  // Verify Version Info copies for V7+
  if (qr.version >= 7) {
    var v1 = 0;
    var v2 = 0;
    for (var i = 17; i >= 0; i--) {
      final a = n - 11 + (i % 3);
      final b = i ~/ 3;
      v1 = (v1 << 1) | readBit(b, a);
      v2 = (v2 << 1) | readBit(a, b);
    }
    expect(v1, v2, reason: 'Version info copies must match');
    expect((v1 >> 12) & 0x3F, qr.version);
  }

  // Reconstruct function-module mask independently
  final isFunc = List<bool>.filled(n * n, false);
  void mark(int r, int c) {
    if (r >= 0 && c >= 0 && r < n && c < n) isFunc[r * n + c] = true;
  }
  for (var i = 0; i < n; i++) {
    mark(6, i);
    mark(i, 6);
  }
  for (final (tr, tc) in <(int, int)>[(0, 0), (0, n - 7), (n - 7, 0)]) {
    for (var dr = -1; dr <= 7; dr++) {
      for (var dc = -1; dc <= 7; dc++) {
        mark(tr + dr, tc + dc);
      }
    }
  }
  const alignTable = <List<int>>[
    <int>[], <int>[], <int>[6, 18], <int>[6, 22], <int>[6, 26], <int>[6, 30],
    <int>[6, 34], <int>[6, 22, 38], <int>[6, 24, 42], <int>[6, 26, 46],
    <int>[6, 28, 50], <int>[6, 30, 54], <int>[6, 32, 58], <int>[6, 34, 62],
    <int>[6, 26, 46, 66], <int>[6, 26, 48, 70],
  ];
  final coords = alignTable[qr.version];
  for (var i = 0; i < coords.length; i++) {
    for (var j = 0; j < coords.length; j++) {
      if ((i == 0 && j == 0) ||
          (i == 0 && j == coords.length - 1) ||
          (i == coords.length - 1 && j == 0)) {
        continue;
      }
      for (var dr = -2; dr <= 2; dr++) {
        for (var dc = -2; dc <= 2; dc++) {
          mark(coords[i] + dr, coords[j] + dc);
        }
      }
    }
  }
  for (var i = 0; i <= 8; i++) {
    mark(8, i);
    mark(i, 8);
  }
  for (var i = n - 8; i < n; i++) {
    mark(8, i);
    mark(i, 8);
  }
  if (qr.version >= 7) {
    for (var i = 0; i < 18; i++) {
      final a = n - 11 + (i % 3);
      final b = i ~/ 3;
      mark(b, a);
      mark(a, b);
    }
  }

  bool maskBit(int m, int r, int c) => switch (m) {
    0 => (r + c) % 2 == 0,
    1 => r % 2 == 0,
    2 => c % 3 == 0,
    3 => (r + c) % 3 == 0,
    4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
    5 => ((r * c) % 2) + ((r * c) % 3) == 0,
    6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
    7 => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
    _ => false,
  };

  // Extract bit stream in standard zigzag order
  final bits = <int>[];
  var upward = true;
  for (var right = n - 1; right >= 1; right -= 2) {
    if (right == 6) right = 5;
    for (var step = 0; step < n; step++) {
      final r = upward ? (n - 1 - step) : step;
      for (var j = 0; j < 2; j++) {
        final c = right - j;
        if (isFunc[r * n + c]) continue;
        final raw = qr.isDark(r, c);
        final unmasked = maskBit(maskPattern, r, c) ? !raw : raw;
        bits.add(unmasked ? 1 : 0);
      }
    }
    upward = !upward;
  }

  // De-interleave data blocks for Version M
  const blockSpecM = <(int, int, int, int)>[
    (0, 0, 0, 0),
    (1, 16, 0, 0), (1, 28, 0, 0), (1, 44, 0, 0), (2, 32, 0, 0), (2, 43, 0, 0),
    (4, 27, 0, 0), (4, 31, 0, 0), (2, 38, 2, 39), (3, 36, 2, 37), (4, 43, 1, 44),
    (1, 50, 4, 51), (6, 36, 2, 37), (8, 37, 1, 38), (4, 40, 5, 41), (5, 41, 5, 42),
  ];
  final spec = blockSpecM[qr.version];
  final totalDataCws = spec.$1 * spec.$2 + spec.$3 * spec.$4;
  final interleaved = <int>[
    for (var i = 0; i < totalDataCws; i++)
      (() {
        var v = 0;
        for (var b = 0; b < 8; b++) {
          v = (v << 1) | bits[i * 8 + b];
        }
        return v;
      })(),
  ];

  final blocks = <List<int>>[
    for (var i = 0; i < spec.$1; i++) <int>[],
    for (var i = 0; i < spec.$3; i++) <int>[],
  ];
  final lengths = <int>[
    for (var i = 0; i < spec.$1; i++) spec.$2,
    for (var i = 0; i < spec.$3; i++) spec.$4,
  ];
  var cursor = 0;
  final maxLen = spec.$3 > 0 ? spec.$4 : spec.$2;
  for (var col = 0; col < maxLen; col++) {
    for (var b = 0; b < blocks.length; b++) {
      if (col < lengths[b]) {
        blocks[b].add(interleaved[cursor++]);
      }
    }
  }
  final dataCws = <int>[for (final blk in blocks) ...blk];
  final dataBits = <int>[
    for (final cw in dataCws)
      for (var shift = 7; shift >= 0; shift--) (cw >> shift) & 1,
  ];
  int readBits(int start, int count) {
    var v = 0;
    for (var i = 0; i < count; i++) {
      v = (v << 1) | dataBits[start + i];
    }
    return v;
  }

  final mode = readBits(0, 4);
  expect(mode, 4, reason: 'Mode indicator must be Byte mode (0100)');
  final countWidth = qr.version < 10 ? 8 : 16;
  final byteLen = readBits(4, countWidth);
  final payloadBytes = <int>[
    for (var i = 0; i < byteLen; i++) readBits(4 + countWidth + i * 8, 8),
  ];
  return utf8.decode(payloadBytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ThemePack.loadBundled(rootBundle));

  group('AI Order Suggestion Settings Toggle', () {
    test('UserPrefs.showAiOrder defaults true and persists through JSON', () {
      const def = UserPrefs();
      expect(def.showAiOrder, isTrue);
      final off = def.copyWith(showAiOrder: false);
      expect(UserPrefs.fromJson(off.toJson()).showAiOrder, isFalse);
      expect(UserPrefs.fromJson(<String, dynamic>{}).showAiOrder, isTrue);
    });

    testWidgets(
      'HomeworkBoard respects showAiOrder toggle and removes hide-today button',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const date = '2026-12-24';
        HomeworkDb makeDb(bool showAiOrder) => HomeworkDb(
          prefs: UserPrefs(showAiOrder: showAiOrder),
          days: const <String, Map<String, List<HomeworkItem>>>{
            date: <String, List<HomeworkItem>>{
              'math': <HomeworkItem>[
                HomeworkItem(id: 'm1', book: '导学案', detail: 'P10', ts: 1),
              ],
              'chinese': <HomeworkItem>[
                HomeworkItem(id: 'c1', book: '背诵', detail: '古诗', ts: 2),
              ],
            },
          },
          aiOrder: const <String, AiOrderCache>{
            date: AiOrderCache(
              order: <AiOrderStep>[
                AiOrderStep(subject: '数学', why: '先攻克理科'),
                AiOrderStep(subject: '语文', why: '记忆收尾'),
              ],
              tip: '先难后易效率高',
              sig: 'sig1',
              at: 100,
            ),
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: HomeworkBoard(
                db: makeDb(true),
                activeDate: date,
                previewScale: 1.0,
                onOpenSubject: (_) {},
                onOpenRingPicker: () {},
                onCopyYesterday: () {},
                onOpenOverview: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('AI 推荐完成顺序'), findsOneWidget);
        expect(find.text('今天不再显示'), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: HomeworkBoard(
                db: makeDb(false),
                activeDate: date,
                previewScale: 1.0,
                onOpenSubject: (_) {},
                onOpenRingPicker: () {},
                onCopyYesterday: () {},
                onOpenOverview: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('AI 推荐完成顺序'), findsNothing);
      },
    );
  });

  group('Free-Style Plugin Board Cards', () {
    test('manifest enforces board:widget permission and caps at 8 cards', () {
      final rawCard = <String, dynamic>{
        'id': 'hero-card',
        'placement': 'last',
        'weight': 6.0,
        'style': <String, dynamic>{
          'background': '#1E293B',
          'radius': 24,
          'textColor': '#FFFFFF',
        },
        'body': <String, dynamic>{
          'type': 'text',
          'props': <String, dynamic>{'text': '自定义内容'},
        },
      };

      final denied = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'id': 'test.denied-card',
        'name': '无权限插件',
        'version': '1.0.0',
        'permissions': <String>['homework:read'],
        'boardCards': <dynamic>[rawCard],
      });
      expect(denied, isNull);

      final tooMany = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'id': 'test.too-many-cards',
        'name': '超限卡片',
        'version': '1.0.0',
        'permissions': <String>['board:widget'],
        'boardCards': <dynamic>[
          for (var i = 0; i < 9; i++)
            <String, dynamic>{...rawCard, 'id': 'card-$i'},
        ],
      });
      expect(tooMany, isNull);

      final allowed = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
        'schemaVersion': 2,
        'id': 'test.custom-card',
        'name': '自定义卡片',
        'version': '1.0.0',
        'permissions': <String>['board:widget'],
        'boardCards': <dynamic>[
          for (var i = 0; i < 8; i++)
            <String, dynamic>{...rawCard, 'id': 'card-$i'},
        ],
      })!;
      expect(allowed.boardCards, hasLength(8));
      expect(allowed.boardCards.first.placement, 'last');
    });

    test('PluginStyleUtils & ThemeCanvas compile custom-board-card example style and circle art layers', () {
      final rawManifest = jsonDecode(
        File('plugins-sdk/examples/custom-board-card/manifest.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final manifest = ZuoyetiePluginManifest.fromJson(rawManifest);
      expect(manifest, isNotNull);
      expect(manifest!.boardCards, hasLength(1));

      final card = manifest.boardCards.first;
      final layers = ThemeCanvas.tryParseLayers(card.artBack);
      expect(
        layers,
        hasLength(2),
        reason: 'circle shorthand layers in custom-board-card artBack must compile',
      );

      final theme = AppTheme.build('light');
      final tokens = theme.extension<ZuoyetieTokens>()!;
      final deco = PluginStyleUtils.buildBoxDecoration(card.style, tokens);
      expect(
        deco.gradient,
        isA<LinearGradient>(),
        reason: 'Map-form gradient {type, begin, end, colors} must compile',
      );
      expect(
        (deco.gradient! as LinearGradient).colors,
        hasLength(2),
      );
      expect(
        deco.boxShadow,
        isNotEmpty,
        reason: 'Map-form shadow {color, blur, dy} must compile',
      );
    });

    test('BoardLptBalancer places extra plugin cards into balanced columns', () {
      final layout = BoardLptBalancer.balance(
        dayMap: const <String, List<HomeworkItem>>{
          'math': <HomeworkItem>[
            HomeworkItem(id: 'm1', book: '导学案', detail: 'P1', ts: 1),
          ],
        },
        subjectOrder: kSubjects.map((s) => s.id).toList(),
        viewportWidth: 1440,
        availableHeight: 800,
        baseFontPx: 18,
        extraCards: const <BoardExtraCardSpec>[
          BoardExtraCardSpec(weight: 5.5, placement: 'lightest'),
          BoardExtraCardSpec(weight: 4.0, placement: 'first'),
        ],
      );
      expect(layout.columns.length, 3);
      expect(layout.extraCardColumns, hasLength(2));
      expect(layout.extraCardColumns[1], 0);
    });

    testWidgets(
      'HomeworkBoard renders custom-styled plugin board card with art & dynamic updates',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final customPlugin = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 2,
          'id': 'test.free-card',
          'name': '自由看板卡片',
          'version': '1.0.0',
          'permissions': <String>['board:widget', 'homework:read'],
          'boardCards': <dynamic>[
            <String, dynamic>{
              'id': 'custom-banner',
              'placement': 'lightest',
              'style': <String, dynamic>{
                'gradient': <String, dynamic>{
                  'type': 'linear',
                  'colors': <String>['#1E293B', '#0F766E'],
                },
                'radius': 24,
                'textColor': '#FFFFFF',
              },
              'artViewBox': <num>[400, 200],
              'artBack': <dynamic>[
                <String, dynamic>{
                  'type': 'circle',
                  'cx': 320,
                  'cy': 40,
                  'r': 50,
                  'fill': '#5EEAD4',
                  'opacity': 0.2,
                },
              ],
              'body': <String, dynamic>{
                'type': 'vstack',
                'props': <String, dynamic>{'gap': 8},
                'children': <dynamic>[
                  <String, dynamic>{
                    'type': 'hstack',
                    'props': <String, dynamic>{'justify': 'spaceBetween'},
                    'children': <dynamic>[
                      <String, dynamic>{
                        'type': 'text',
                        'props': <String, dynamic>{
                          'text': '自定义卡片标题',
                          'bold': true,
                        },
                      },
                      <String, dynamic>{
                        'type': 'badge',
                        'props': <String, dynamic>{
                          'text': '共 {{homework.totalCount}} 项',
                          'background': '#0D9488',
                          'color': '#FFFFFF',
                        },
                      },
                    ],
                  },
                ],
              },
            },
          ],
        })!;

        const date = '2026-12-24';
        const db = HomeworkDb(
          days: <String, Map<String, List<HomeworkItem>>>{
            date: <String, List<HomeworkItem>>{
              'math': <HomeworkItem>[
                HomeworkItem(id: 'm1', book: '练习册', detail: 'P12', ts: 1),
              ],
            },
          },
        );

        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(
              _MemPluginRepo(<ZuoyetiePluginManifest>[customPlugin]),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(pluginControllerProvider.notifier).reload();
        final pluginCtrl = container.read(pluginControllerProvider.notifier);
        final cards = container.read(pluginControllerProvider).boardCards;
        expect(cards, hasLength(1));

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: HomeworkBoard(
                  db: db,
                  activeDate: date,
                  previewScale: 1.0,
                  onOpenSubject: (_) {},
                  onOpenRingPicker: () {},
                  onCopyYesterday: () {},
                  onOpenOverview: () {},
                  pluginBoardCards: cards,
                  pluginController: pluginCtrl,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('plugin-board-card-test.free-card::custom-banner')),
          findsOneWidget,
        );
        expect(find.text('自定义卡片标题'), findsOneWidget);
        expect(find.text('共 1 项'), findsOneWidget);

        // Runtime dynamic card update via service/action helper
        pluginCtrl.applyServiceBoardCards(customPlugin, <String, dynamic>{
          'custom-banner': <String, dynamic>{
            'id': 'custom-banner',
            'body': <String, dynamic>{
              'type': 'text',
              'props': <String, dynamic>{'text': '动态更新后的新内容'},
            },
          },
        });
        expect(
          container.read(pluginControllerProvider).boardCards.single.card.body?.props['text'],
          '动态更新后的新内容',
        );
      },
    );
  });

  group('Pure-Dart QR Encoder & Mobile Access Dock', () {
    test('QrCodeEncoder produces standards-compliant decodable QR codes across versions', () {
      final payloads = <String>[
        'https://a.cn/m/',
        'https://school.example.edu.cn/m/?class=grade1-c3#qr=zt_qr_AbCdEfGhIjKlMnOpQrStUvWxYz012345',
        'https://campus.example.edu.cn/zuoyetie-central/m/?class=senior-2026-class-12#qr=zt_qr_${'A' * 120}',
        'https://long.example.org/p/m/?class=cls#qr=${'x' * 200}',
      ];

      for (final text in payloads) {
        final matrix = QrCodeEncoder.encode(text);
        expect(matrix.size, 4 * matrix.version + 17);
        expect(matrix.modules.length, matrix.size * matrix.size);
        final decoded = _decodeQrMatrixBytePayload(matrix);
        expect(decoded, text);
      }
    });

    testWidgets(
      'BottomDock shows 手机访问 button only when connected to Central Control',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        Widget buildDock(bool showMobile) => MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: BottomDock(
                fabKey: GlobalKey(),
                onChangeMode: (_) {},
                activeDate: '2026-12-24',
                themeId: 'light',
                zoomPreviewScale: 1.0,
                syncStatus: SyncIndicatorStatus.ok,
                syncStatusText: '已连接集控',
                dockNotice: '',
                aiLabPhase: AiLabPhase.off,
                ringOpen: false,
                zoomPopoverOpen: false,
                isFullScreen: false,
                onPrevDay: () {},
                onTodayOrCal: () {},
                onNextDay: () {},
                onOpenCalendar: () {},
                onOpenSyncSettings: () {},
                onOpenAiLab: () {},
                onCopyYesterday: () {},
                onClearDay: () {},
                onToggleZoomPopover: () {},
                onZoomPreviewChanged: (_) {},
                onZoomCommitted: (_) {},
                onCycleTheme: () {},
                onOpenSettings: () {},
                onToggleFullScreen: () {},
                onOpenOverview: () {},
                onToggleMiniMode: () {},
                onOpenAiSettings: () {},
                onToggleRing: () {},
                showMobileAccess: showMobile,
                onOpenMobileAccess: () {},
              ),
            ),
          ),
        );

        await tester.pumpWidget(buildDock(false));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('dock-mobile-access')), findsNothing);

        await tester.pumpWidget(buildDock(true));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('dock-mobile-access')), findsOneWidget);
        expect(find.text('手机访问'), findsOneWidget);
      },
    );

    testWidgets(
      'MobileAccessQrDialog requests QR ticket, switches role, fits 900x600 without overflow, and revokes unclaimed ticket on close',
      (tester) async {
        tester.view.physicalSize = const Size(900, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeCentral = _FakeCentralRepo();
        const db = HomeworkDb(
          control: CentralControlConfig(
            enrolled: true,
            serverUrl: 'https://school.example.edu',
            deviceId: 'dev_1',
            deviceToken: 'zt_dev_secret',
            orgName: '示例中学',
            classId: 'cls_1',
            className: '高一1班',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
              centralControlRepositoryProvider.overrideWithValue(fakeCentral),
            ],
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: const Scaffold(body: MobileAccessQrDialog()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const ValueKey('mobile-access-qr-view')), findsOneWidget);
        expect(fakeCentral.requestedRoles, <String>['edit']);

        // Switch role to read-only
        await tester.tap(find.byKey(const ValueKey('qr-role-read')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(fakeCentral.requestedRoles, <String>['edit', 'read']);

        // Dispose dialog -> unclaimed ticket auto-revoked
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(fakeCentral.revokedTickets, contains(('qr_test_2', false)));
      },
    );
  });

  group('Gitee Update Channel', () {
    test('UpdatePrefs.source defaults auto and persists through JSON', () {
      const def = UpdatePrefs();
      expect(def.source, 'auto');
      expect(UpdatePrefs.fromJson(<String, dynamic>{'source': 'gitee'}).source, 'gitee');
      expect(UpdatePrefs.fromJson(<String, dynamic>{'source': 'invalid'}).source, 'auto');
    });

    test(
      'checkForUpdates supports Gitee source, auto fallback, and verifies Ed25519 via explicit sigUrl',
      () async {
        final payloadBytes = utf8.encode('signed-gitee-installer-v9.9.9');
        final digestHex = (await Sha256().hash(payloadBytes)).bytes
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
        final ed = Ed25519();
        final kp = await ed.newKeyPair();
        final pubB64 = base64Encode((await kp.extractPublicKey()).bytes);
        final sig = await ed.sign(
          utf8.encode('release:v2:Zuoyetie-9.9.9-windows-x64.zip:$digestHex'),
          keyPair: kp,
        );
        final sigB64 = base64Encode(sig.bytes);

        final requestedUrls = <String>[];
        final client = MockClient((req) async {
          final url = req.url.toString();
          requestedUrls.add(url);
          if (url.startsWith('https://gitee.com/api/v5/repos/x3678/zuoyetie-flutter/releases')) {
            return http.Response(
              jsonEncode(<Map<String, dynamic>>[
                <String, dynamic>{
                  'tag_name': 'v9.9.9',
                  'prerelease': false,
                  'body': 'Gitee v9.9.9',
                  'created_at': '2026-12-24T00:00:00Z',
                  'assets': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': 'Zuoyetie-9.9.9-windows-x64.zip',
                      'browser_download_url':
                          'https://gitee.com/x3678/zuoyetie-flutter/attach_files/101/download/Zuoyetie-9.9.9-windows-x64.zip',
                    },
                    <String, dynamic>{
                      'name': 'Zuoyetie-9.9.9-windows-x64.zip.sha256',
                      'browser_download_url':
                          'https://gitee.com/x3678/zuoyetie-flutter/attach_files/102/download/Zuoyetie-9.9.9-windows-x64.zip.sha256',
                    },
                    <String, dynamic>{
                      'name': 'Zuoyetie-9.9.9-windows-x64.zip.sig',
                      'browser_download_url':
                          'https://gitee.com/x3678/zuoyetie-flutter/attach_files/103/download/Zuoyetie-9.9.9-windows-x64.zip.sig',
                    },
                  ],
                },
              ]),
              200,
            );
          }
          if (url.contains('/attach_files/101/')) {
            return http.Response.bytes(
              payloadBytes,
              200,
              headers: <String, String>{'content-type': 'application/octet-stream'},
            );
          }
          if (url.contains('/attach_files/102/')) {
            return http.Response('$digestHex  Zuoyetie-9.9.9-windows-x64.zip\n', 200);
          }
          if (url.contains('/attach_files/103/')) {
            return http.Response('$sigB64\n', 200);
          }
          return http.Response('not found', 404);
        });

        final repo = SignedUpdateRepository(
          client: client,
          releasePublicKey: pubB64,
        );
        final res = await repo.checkForUpdates(
          source: 'auto',
          targetOs: 'windows',
        );
        expect(res.hasUpdate, isTrue);
        expect(res.sourceLabel, 'Gitee');
        expect(res.recommendedAsset?.sigUrl, contains('/attach_files/103/'));
        expect(res.recommendedAsset?.fallbackDownloadUrls, isNotEmpty);

        final tmpDir = await Directory.systemTemp.createTemp('zyt-gitee-dl-');
        addTearDown(() async => tmpDir.delete(recursive: true));
        final dl = await repo.downloadReleaseAsset(
          asset: res.recommendedAsset!,
          destinationDir: tmpDir.path,
          useMirror: true,
        );
        expect(dl.sha256Verified, isTrue);
        expect(dl.sha256Hex, digestHex);
        expect(dl.sourceLabel, 'Gitee 国内源');
        expect(
          requestedUrls.any((u) => u.contains('gh-proxy.com/https://gitee.com')),
          isFalse,
          reason: 'Gitee URLs must never be wrapped with GitHub proxies',
        );
      },
    );
  });

  group('Rebuilt 6-Pillar Settings Center', () {
    Future<void> pumpSettings(
      WidgetTester tester, {
      HomeworkDb db = const HomeworkDb(),
      int initialTab = 0,
      Size size = const Size(1280, 820),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(
              _MemPluginRepo(const <ZuoyetiePluginManifest>[]),
            ),
            centralControlRepositoryProvider.overrideWithValue(
              _FakeCentralRepo(),
            ),
            deviceUsageProvider.overrideWithValue(
              DeviceUsage.memory(finished: true),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(body: SettingsDialog(initialTab: initialTab)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
    }

    testWidgets(
      'consolidates into 6 pillars, supports instant search jump, and renders cleanly at 900x600',
      (tester) async {
        await pumpSettings(tester, size: const Size(900, 600));

        // Exactly 6 clean top-level navigation pillars
        const navKeys = <String>[
          'settings-nav-appearance',
          'settings-nav-classroom',
          'settings-nav-sync',
          'settings-nav-ai',
          'settings-nav-plugins',
          'settings-nav-system',
        ];
        for (final k in navKeys) {
          expect(find.byKey(ValueKey<String>(k)), findsOneWidget);
        }
        expect(tester.takeException(), isNull);

        // Tap through every pillar at minimum 900x600 window with zero overflow
        for (final k in navKeys) {
          await tester.tap(find.byKey(ValueKey<String>(k)));
          await tester.pump(const Duration(milliseconds: 120));
          expect(tester.takeException(), isNull, reason: 'No overflow on $k');
        }

        // Instant search filters and jumps straight to target section + sub-tab
        await tester.enterText(
          find.byKey(const ValueKey('settings-search-input')),
          '座位',
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('班级座位与缺交登记'), findsOneWidget);
        await tester.tap(find.text('班级座位与缺交登记'));
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.byKey(const ValueKey('seat-count-input')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'preserves backward-compatible initialTab mapping (0..10)',
      (tester) async {
        final expectedMarkers = <int, Finder>{
          0: find.byKey(const ValueKey('settings-ai-order-toggle')),
          1: find.text('新增科目'),
          2: find.textContaining('WebDAV'),
          3: find.text('导出全部作业（JSON 备份）'),
          4: find.byKey(const ValueKey('toggle-multi-subject-style')),
          5: find.text('重新打开使用引导'),
          6: find.byKey(const ValueKey('update-source-auto')),
          7: find.byKey(const ValueKey('ai-settings-order-toggle')),
          8: find.byKey(const ValueKey('seat-count-input')),
          9: find.text('powered by mortise'),
          10: find.text('加入学校 / 组织集控中心'),
        };

        for (final entry in expectedMarkers.entries) {
          await pumpSettings(tester, initialTab: entry.key);
          expect(
            entry.value,
            findsAtLeastNWidgets(1),
            reason: 'initialTab=${entry.key} must open expected view',
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
      },
    );

    testWidgets(
      'enforces Central Control lockSettings while keeping Central Control & About readable',
      (tester) async {
        const lockedDb = HomeworkDb(
          control: CentralControlConfig(
            enrolled: true,
            serverUrl: 'https://school.example.edu',
            deviceId: 'dev_locked',
            deviceToken: 'zt_tok',
            orgName: '示例中学',
            classId: 'cls_1',
            className: '高一1班',
            effectivePolicy: CentralPolicy(lockSettings: true),
          ),
        );

        await pumpSettings(tester, db: lockedDb, initialTab: 0);
        expect(find.text('本机设置已由集控锁定'), findsOneWidget);

        // Central Control (sync subTab 0) stays readable
        await tester.tap(find.byKey(const ValueKey('settings-nav-sync')));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('本机设置已由集控锁定'), findsNothing);

        // Switching to Independent Sync (sync subTab 1) is locked
        await tester.tap(find.text('独立同步'));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('本机设置已由集控锁定'), findsOneWidget);

        // System -> About & Update (subTab 0) stays readable
        await tester.tap(find.byKey(const ValueKey('settings-nav-system')));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('本机设置已由集控锁定'), findsNothing);

        // System -> Data Backup (subTab 1) is locked
        await tester.tap(find.text('数据备份'));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.text('本机设置已由集控锁定'), findsOneWidget);
      },
    );

    testWidgets(
      'plugin custom settings pages live cleanly in left rail without conflict, support search & lockSettings',
      (tester) async {
        final pluginA = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 2,
          'id': 'test.alpha-tool',
          'name': '甲工具插件',
          'version': '1.0.0',
          'permissions': <String>['settings:register'],
          'settings': <dynamic>[
            <String, dynamic>{
              'key': 'enabledFlag',
              'type': 'toggle',
              'label': '启用甲功能',
              'defaultValue': true,
            },
          ],
          'settingsPages': <dynamic>[
            <String, dynamic>{
              'id': 'panel',
              'label': '同名独立页',
              'title': '甲插件独立设置',
              'subtitle': '来自甲工具插件的专属配置',
              'icon': 'timer',
              'settingKeys': <String>['enabledFlag'],
              'body': <String, dynamic>{
                'type': 'text',
                'props': <String, dynamic>{'text': '这是甲插件页面正文'},
              },
            },
          ],
        })!;

        final pluginB = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'schemaVersion': 2,
          'id': 'test.beta-tool',
          'name': '乙工具插件',
          'version': '1.0.0',
          'permissions': <String>['settings:register'],
          'settingsPages': <dynamic>[
            <String, dynamic>{
              'id': 'panel',
              'label': '同名独立页',
              'title': '乙插件独立设置',
              'subtitle': '来自乙工具插件的专属配置',
              'icon': 'star',
              'body': <String, dynamic>{
                'type': 'text',
                'props': <String, dynamic>{'text': '这是乙插件页面正文'},
              },
            },
          ],
        })!;

        tester.view.physicalSize = const Size(900, 600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHomeworkRepo(const HomeworkDb()),
            ),
            pluginRepositoryProvider.overrideWithValue(
              _MemPluginRepo(<ZuoyetiePluginManifest>[pluginA, pluginB]),
            ),
            centralControlRepositoryProvider.overrideWithValue(
              _FakeCentralRepo(),
            ),
            deviceUsageProvider.overrideWithValue(
              DeviceUsage.memory(finished: true),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(pluginControllerProvider.notifier).reload();

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              // Open on default tab 0 (外观与显示) — plugin pages MUST be visible in left rail immediately!
              home: const Scaffold(body: SettingsDialog(initialTab: 0)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('插件页面'), findsOneWidget);
        const keyA = ValueKey<String>(
          'settings-nav-plugin-test.alpha-tool::panel',
        );
        const keyB = ValueKey<String>(
          'settings-nav-plugin-test.beta-tool::panel',
        );
        expect(find.byKey(keyA), findsOneWidget);
        expect(find.byKey(keyB), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tap plugin A page -> opens plugin A without colliding with plugin B or core tabs
        await tester.ensureVisible(find.byKey(keyA));
        await tester.tap(find.byKey(keyA));
        await tester.pumpAndSettle();
        expect(find.byType(PluginSettingsPage), findsOneWidget);
        expect(find.text('甲插件独立设置'), findsOneWidget);
        expect(find.text('这是甲插件页面正文'), findsOneWidget);
        // Subtitle shown once in dialog header, NOT duplicated inside PluginSettingsPage
        expect(find.text('来自甲工具插件的专属配置'), findsOneWidget);

        // Tap plugin B page with identical label & page id -> switches cleanly to plugin B
        await tester.ensureVisible(find.byKey(keyB));
        await tester.tap(find.byKey(keyB));
        await tester.pumpAndSettle();
        expect(find.text('乙插件独立设置'), findsOneWidget);
        expect(find.text('这是乙插件页面正文'), findsOneWidget);

        // Instant search finds plugin custom settings page and jumps straight to it
        await tester.enterText(
          find.byKey(const ValueKey('settings-search-input')),
          '甲工具',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(
            const ValueKey<String>(
              'settings-search-plugin-test.alpha-tool::panel',
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(
            const ValueKey<String>(
              'settings-search-plugin-test.alpha-tool::panel',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('这是甲插件页面正文'), findsOneWidget);

        // Enforce Central Control lockSettings on plugin settings pages too
        await container
            .read(homeworkControllerProvider.notifier)
            .updateCentralControlConfig(
              const CentralControlConfig(
                enrolled: true,
                serverUrl: 'https://school.example.edu',
                deviceId: 'dev_lock_plug',
                deviceToken: 'zt_tok',
                orgName: '示例中学',
                effectivePolicy: CentralPolicy(lockSettings: true),
              ),
            );
        await tester.pumpAndSettle();
        expect(find.text('本机设置已由集控锁定'), findsOneWidget);
        expect(find.byType(PluginSettingsPage), findsNothing);
      },
    );
  });
}
