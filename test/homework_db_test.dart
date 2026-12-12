import 'package:flutter_test/flutter_test.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/core/utils/detail_parser.dart';
import 'package:zuoyetie/data/repositories/gitee_cloud_sync_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';

void main() {
  group('HomeworkDb compatibility & sanitizer', () {
    test('parses legacy yitie data.json, migrates cardBg art, strips secrets on export', () {
      final legacyJson = <String, dynamic>{
        'version': 1,
        'days': <String, dynamic>{
          '2026-12-12': <String, dynamic>{
            'math': <dynamic>[
              <String, dynamic>{
                'id': 'item-1',
                'book': '练习册',
                'detail': 'P12-14',
                'due': '明天交',
                'note': '第3题不用写',
                'lessonTitle': '',
                'ts': 1760000000000,
                'source': 'ai-lab',
              },
            ],
            'invalid_subject': <dynamic>[
              <String, dynamic>{'id': 'x', 'book': 'ignored'},
            ],
          },
          '9999-99-99': <String, dynamic>{},
        },
        'prefs': <String, dynamic>{
          'theme': 'winter',
          'scale': 2.5, // should clamp to 1.8
          'snow': 1,
        },
        'cardBg': <String, dynamic>{
          'math': <String, dynamic>{'on': 1, 'art': 'cat'}, // legacy -> mint
        },
        'sync': <String, dynamic>{
          'on': 1,
          'owner': 'u',
          'repo': 'r',
          'token': 'secret-token',
        },
        'ai': <String, dynamic>{
          'cloudToken': 'secret-cloud-token',
          'key': 'secret-byok',
        },
      };

      final db = HomeworkDb.fromJson(legacyJson);
      expect(db.days.keys, <String>['2026-12-12']);
      expect(db.days['2026-12-12']!.keys, <String>['math']);
      expect(db.itemsFor('2026-12-12', 'math').single.isFromAiLab, isTrue);
      expect(db.prefs.theme, 'light'); // legacy 'winter' maps cleanly to 'light'
      expect(db.prefs.scale, 1.8);
      expect(db.cardBg['math']?.theme, 'mint');

      final safeExport = db.toSafeExportJson();
      expect(safeExport.containsKey('sync'), isFalse);
      expect(safeExport.containsKey('ai'), isFalse);
    });

    test('Gitee double-Base64 roundtrip and additive mergeRemoteDays', () {
      const remote = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          '2026-12-12': <String, List<HomeworkItem>>{
            'chinese': <HomeworkItem>[
              HomeworkItem(id: 'r1', book: '导学案', detail: '第7课', ts: 1),
            ],
          },
        },
      );
      final encoded =
          GiteeCloudSyncRepository.encodeDoubleBase64(remote.toSafeExportJson());
      final decoded = GiteeCloudSyncRepository.decodeDoubleBase64(encoded);
      final parsedRemote = HomeworkDb.fromJson(decoded);

      const local = HomeworkDb(
        days: <String, Map<String, List<HomeworkItem>>>{
          '2026-12-12': <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[
              HomeworkItem(id: 'l1', book: '校本作业', detail: 'P5', ts: 2),
            ],
          },
        },
      );

      final (merged, added) =
          GiteeCloudSyncRepository.mergeRemoteDays(local, parsedRemote);
      expect(added, 1);
      expect(merged.itemsFor('2026-12-12', 'math').length, 1);
      expect(merged.itemsFor('2026-12-12', 'chinese').length, 1);
    });
  });

  group('DetailParser & DateUtils', () {
    test('classifies due urgency in exact yitie order', () {
      expect(DetailParser.classifyDue('明天不交'), DueUrgency.custom);
      expect(DetailParser.classifyDue('今天放学前交'), DueUrgency.today);
      expect(DetailParser.classifyDue('晚自习下课交'), DueUrgency.night);
      expect(DetailParser.classifyDue('明天交'), DueUrgency.tomorrow);
      expect(DetailParser.classifyDue('下周一交'), DueUrgency.later);
    });

    test('generates smart page & section continuations', () {
      final pageNext = DetailParser.buildNextSuggestions('P12-14');
      expect(pageNext.first.value, 'P15-17');

      final secNext = DetailParser.buildNextSuggestions('4.3.2');
      expect(secNext.first.value, '4.3.3');

      expect(DetailParser.buildNoteClause('不用写', <int>[5, 3]), '第3、5题不用写');
    });

    test('computes Mon-Fri workWeekKeys accurately', () {
      // 2026-12-12 is Saturday -> Monday is 2026-12-07
      final keys = ZuoyetieDateUtils.workWeekKeys('2026-12-12');
      expect(keys, <String>[
        '2026-12-07',
        '2026-12-08',
        '2026-12-09',
        '2026-12-10',
        '2026-12-11',
      ]);
    });
  });
}
