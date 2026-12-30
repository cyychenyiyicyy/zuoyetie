import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:zuoyetie/presentation/widgets/board/subject_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/layout/board_lpt_balancer.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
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
  testWidgets('splitFlap handles midnight, hidden resume and stable zero', (tester) async {
    final target=DateTime.parse('2027-01-01T00:00:00+08:00');
    var now=target.subtract(const Duration(milliseconds:800));
    const plugin=ZuoyetiePluginManifest(id:'community.newyear',name:'NY',version:'1.0.0',author:'test',permissions:['timer:schedule']);
    final node=PluginUiNode.fromJson({'type':'countdown','props':{
      'style':'splitFlap','title':'距离 2027','reachedTitle':'2027 元旦快乐',
      'targetDate': target.toIso8601String(),'showSeconds':true,
    }});
    await withClock(Clock(()=>now),() async {
      await tester.pumpWidget(_wrapPluginNode(node,plugin,disableAnimations:true));
      expect(find.text('01'), findsWidgets);
      expect(find.text('天'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now=target;
      await tester.pump(const Duration(milliseconds:800));
      expect(find.text('距离 2027'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('2027 元旦快乐'), findsOneWidget);
      expect(find.text('01'), findsNothing);
      expect(find.text('00'), findsWidgets);
      final rect=tester.getRect(find.text('2027 元旦快乐'));
      now=target.add(const Duration(seconds:5));
      await tester.pump(const Duration(seconds:5));
      expect(tester.getRect(find.text('2027 元旦快乐')), rect);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('empty and one-item carousels have no extra transition', (tester) async {
    const plugin=ZuoyetiePluginManifest(id:'community.carousel',name:'Test',version:'1.0.0',author:'test',permissions:['timer:schedule']);
    for (final items in [<String>[],['新岁如意']]){
      final node=PluginUiNode.fromJson({'type':'carousel','props':{'items':items,'prefix':'愿今年','showIndicators':false}});
      await tester.pumpWidget(_wrapPluginNode(node,plugin));
      await tester.pump(const Duration(seconds:10));
      expect(find.text('新岁如意'), findsNWidgets(items.length));
      expect(tester.takeException(),isNull);
    }
  });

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

  testWidgets(
    'carousel two-phase disjoint transition guarantees ZERO text overlap at every frame and syncs illustration',
    (tester) async {
      // Valid 1x1 transparent PNG data URI for lightweight test image decoding
      const tinyPng =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aN2sAAAAASUVORK5CYII=';
      const plugin = ZuoyetiePluginManifest(
        id: 'community.test-disjoint',
        name: 'Disjoint Test',
        version: '5.0.0',
        author: 'test',
        permissions: ['ui:slots', 'timer:schedule'],
      );
      final node = PluginUiNode.fromJson({
        'type': 'carousel',
        'props': {
          'align': 'center',
          'caption': '2027 我的心愿',
          'prefix': '愿今年',
          'intervalMs': 2000,
          'transitionMs': 500,
          'showIndicators': false,
          'fontSize': 22,
          'imageSize': 120,
          'items': [
            {'text': '所遇皆温柔，所盼皆如期', 'image': tinyPng},
            {'text': '草稿纸算第一遍就对', 'image': tinyPng},
          ],
        },
        'children': [
          {
            'type': 'countdown',
            'props': {
              'style': 'splitFlap',
              'layout': 'stacked',
              'framed': false,
              'title': '距离 2027',
              'fallbackDays': '1',
            },
          },
        ],
      });

      await tester.pumpWidget(_wrapPluginNode(node, plugin));
      await tester.pump();

      expect(find.text('距离 2027'), findsOneWidget);
      expect(find.text('2027 我的心愿'), findsOneWidget);
      expect(find.text('愿今年'), findsOneWidget);
      expect(find.text('所遇皆温柔，所盼皆如期'), findsOneWidget);
      expect(find.text('草稿纸算第一遍就对'), findsNothing);
      expect(find.byKey(const ValueKey<String>('carousel-img-0')), findsOneWidget);
      expect(find.byType(AnimatedContainer), findsNothing);

      final prefixStart = tester.getTopLeft(
        find.byKey(const ValueKey<String>('carousel-fixed-prefix')),
      );

      // Fire timer at 2000ms and sample every 40ms across the 500ms transition
      await tester.pump(const Duration(milliseconds: 2010));
      var sawClearGap = false;
      for (var elapsed = 0; elapsed <= 560; elapsed += 40) {
        final hasOld = find.text('所遇皆温柔，所盼皆如期').evaluate().isNotEmpty;
        final hasNew = find.text('草稿纸算第一遍就对').evaluate().isNotEmpty;
        // CRITICAL INVARIANT: outgoing and incoming texts NEVER coexist!
        expect(hasOld && hasNew, isFalse, reason: 'Overlap detected at +${elapsed}ms');
        if (!hasOld && !hasNew) sawClearGap = true;
        // Prefix MUST stay rock-steady at exact same X,Y at every single frame!
        final prefixNow = tester.getTopLeft(
          find.byKey(const ValueKey<String>('carousel-fixed-prefix')),
        );
        expect(prefixNow, equals(prefixStart));
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(sawClearGap, isTrue);
      expect(find.text('草稿纸算第一遍就对'), findsOneWidget);
      expect(find.text('所遇皆温柔，所盼皆如期'), findsNothing);
      expect(find.byKey(const ValueKey<String>('carousel-img-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'BoardLptBalancer.balanceAroundCenter shrinks center card under heavy homework load or small screens',
    () {
      List<HomeworkItem> makeItems(int count) => List<HomeworkItem>.generate(
        count,
        (i) => HomeworkItem(
          id: 'hw-$i',
          book: '练习册',
          detail: '第 ${i + 1} 页综合习题并订正错题',
          due: '明早交',
          ts: i,
        ),
      );

      final subjects = ['chinese', 'math', 'english', 'physics', 'chemistry', 'biology'];
      final normalMap = <String, List<HomeworkItem>>{
        'chinese': makeItems(2),
        'math': makeItems(2),
        'english': makeItems(2),
        'physics': makeItems(1),
        'chemistry': makeItems(1),
        'biology': makeItems(1),
      };
      final heavyMap = <String, List<HomeworkItem>>{
        for (final s in subjects) s: makeItems(3),
      };

      final relaxed = BoardLptBalancer.balanceAroundCenter(
        dayMap: normalMap,
        subjectOrder: subjects,
        viewportWidth: 1920,
        availableHeight: 960,
        baseFontPx: 18,
      );
      final heavy = BoardLptBalancer.balanceAroundCenter(
        dayMap: heavyMap,
        subjectOrder: subjects,
        viewportWidth: 1920,
        availableHeight: 960,
        baseFontPx: 18,
      );
      final smallScreen = BoardLptBalancer.balanceAroundCenter(
        dayMap: normalMap,
        subjectOrder: subjects,
        viewportWidth: 1366,
        availableHeight: 650,
        baseFontPx: 16,
      );

      expect(relaxed.leftColumn.length, 2);
      expect(relaxed.rightColumn.length, 2);
      expect(relaxed.above.single.items.length, 1);
      expect(relaxed.below.single.items.length, 1);
      for (var count=0; count<=16; count++){
        final ids=List.generate(count,(i)=>'subject-$i');
        final layout=BoardLptBalancer.balanceAroundCenter(
          dayMap:{for(final id in ids) id:makeItems(2)},
          subjectOrder:ids,viewportWidth:1366,availableHeight:580,baseFontPx:16);
        expect([...layout.leftColumn,...layout.rightColumn,...layout.above,...layout.below]
            .map((e)=>e.subjectId),unorderedEquals(ids));
        expect(layout.above.length,layout.below.length);
        if(count>=4) expect(layout.above,isNotEmpty);
      }
      expect(relaxed.tier, 'relaxed');
      expect(relaxed.centerFlex, 36);

      expect(heavy.leftColumn.length, 2);
      expect(heavy.rightColumn.length, 2);
      expect(heavy.tier, 'compact');
      expect(heavy.centerFlex, lessThan(relaxed.centerFlex));
      expect(heavy.sideFlex, greaterThan(relaxed.sideFlex));
      expect(heavy.centerCompactness, lessThan(relaxed.centerCompactness));

      expect(smallScreen.tier, 'compact');
      expect(smallScreen.centerCompactness, lessThan(relaxed.centerCompactness));
    },
  );

  testWidgets(
    'HomeworkBoard board.center keeps showcase card dead-centered and scales down under 18-item stress load',
    (tester) async {
      final base = HomeworkDb.blank();
      List<HomeworkItem> makeItems(String s, int n) => List<HomeworkItem>.generate(
        n,
        (i) => HomeworkItem(
          id: '$s-$i',
          book: '导学案',
          detail: '完成第 ${i + 1} 节巩固练习并红笔订正',
          due: '明早',
          note: '记录 $s-$i',
          ts: i,
        ),
      );
      final subjects = ['chinese', 'math', 'english', 'physics', 'chemistry', 'biology'];
      final normalDb = base.copyWith(
        days: {
          '2026-12-30': {
            'chinese': makeItems('c', 2),
            'math': makeItems('m', 2),
            'english': makeItems('e', 2),
            'physics': makeItems('p', 1),
            'chemistry': makeItems('ch', 1),
            'biology': makeItems('b', 1),
          },
        },
      );
      final heavyDb = base.copyWith(
        days: {
          '2026-12-30': {for (final s in subjects) s: makeItems(s, 3)},
        },
      );

      final manifestJson = jsonEncode({
        'schemaVersion': 3,
        'id': 'community.test-center',
        'name': 'Center Test',
        'version': '5.0.0',
        'author': 'test',
        'permissions': ['ui:slots', 'timer:schedule'],
        'uiSlots': [
          {
            'id': 'center-card',
            'slot': 'board.center',
            'body': {
              'type': 'carousel',
              'props': {
                'align': 'center',
                'caption': '2027 我的心愿',
                'prefix': '愿今年',
                'items': ['所遇皆温柔，所盼皆如期'],
                'showIndicators': false,
              },
              'children': [
                {
                  'type': 'countdown',
                  'props': {
                    'style': 'splitFlap',
                    'layout': 'stacked',
                    'framed': false,
                    'title': '距离 2027',
                    'fallbackDays': '1',
                  },
                },
              ],
            },
          },
        ],
      });
      final plugin = ZuoyetiePluginManifest.tryParseJson(manifestJson)!;
      final slot = RegisteredUiSlot(
        plugin: plugin,
        spec: plugin.uiSlots.first,
        slotKey: plugin.fullSlotKey('center-card'),
      );

      Future<Rect> mountAndMeasure(HomeworkDb db, Size size) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(_MemHwRepo(db)),
              pluginRepositoryProvider.overrideWithValue(_StubPluginRepo()),
            ],
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    final ctrl = ref.read(pluginControllerProvider.notifier);
                    return HomeworkBoard(
                      db: db,
                      activeDate: '2026-12-30',
                      previewScale: 1.0,
                      onOpenSubject: (_) {},
                      onOpenRingPicker: () {},
                      onCopyYesterday: () {},
                      onOpenOverview: () {},
                      pluginCenterSlots: [slot],
                      pluginController: ctrl,
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final cardFinder = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'board-center-card-',
              ),
        );
        expect(cardFinder, findsOneWidget);
        final rect=tester.getRect(cardFinder);
        final cards=find.byType(SubjectCard);
        final subjects=db.dayMap('2026-12-30');
        expect(cards,findsNWidgets(subjects.length));
        expect(find.descendant(of:cards,matching:find.byType(SingleChildScrollView)),findsNothing);
        final boxes=[for(final e in cards.evaluate()) tester.getRect(find.byWidget(e.widget))];
        if(subjects.length>=4){
          final frame=tester.getRect(find.byKey(const ValueKey('board-content-frame')));
          expect((frame.center-rect.center).distance,lessThan(1));
          expect(boxes.any((b)=>b.bottom<rect.top && b.left<rect.center.dx && b.right>rect.center.dx),isTrue);
          expect(boxes.any((b)=>b.top>rect.bottom && b.left<rect.center.dx && b.right>rect.center.dx),isTrue);
          expect(boxes.any((b)=>b.right<rect.left),isTrue);
          expect(boxes.any((b)=>b.left>rect.right),isTrue);
        }
        final all=[rect,...boxes];
        for(var i=0;i<all.length;i++){
          expect(all[i].isEmpty,isFalse);
          expect((Offset.zero & size).contains(all[i].center),isTrue);
          for(final other in all.skip(i+1)){expect(all[i].overlaps(other),isFalse);}
        }
        for(final card in tester.widgetList<SubjectCard>(cards)){
          final box=tester.getRect(find.byWidget(card)).inflate(.5);
          for(final item in card.items){
            final note=find.descendant(of:find.byWidget(card),matching:find.text(item.note,findRichText:true));
            expect(note,findsOneWidget);
            final bounds=tester.getRect(note);
            expect(box.contains(bounds.topLeft) && box.contains(bounds.bottomRight),isTrue);
          }
        }
        return rect;
      }

      final normalRect = await mountAndMeasure(normalDb, const Size(1920, 1080));
      // Card center must sit dead-center horizontally on 1920px board
      expect((normalRect.center.dx - 960.0).abs(), lessThan(6.0));

      final heavyRect = await mountAndMeasure(heavyDb, const Size(1920, 1080));
      expect((heavyRect.center.dx - 960.0).abs(), lessThan(6.0));
      // Under 18-item heavy load, center card MUST shrink narrower automatically
      expect(heavyRect.width, lessThan(normalRect.width - 40.0));

      // Also verify 1366x768 compact screen renders with zero overflow exceptions
      final smallRect = await mountAndMeasure(normalDb, const Size(1366, 768));
      expect((smallRect.center.dx - 683.0).abs(), lessThan(6.0));
      expect(smallRect.width, lessThan(normalRect.width));
      for(final size in [const Size(1920,1080),const Size(1366,768),const Size(1366,686)]){
        await mountAndMeasure(heavyDb,size);
        for(final n in [0,1,2,3,4,5,6,7,8,9,10]){
          final ids=base.allSubjects.take(n).map((s)=>s.id).toList();
          final day={for(var i=0;i<ids.length;i++) ids[i]:makeItems(ids[i],n==6 && i==5 ? 1 : 2)};
          await mountAndMeasure(base.copyWith(days:{'2026-12-30':day}),size);
        }
      }
    },
  );
}
