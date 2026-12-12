import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/layout/board_lpt_balancer.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/data/audio/vad_dsp_processor.dart';
import 'package:zuoyetie/data/repositories/tiecloud_ai_repository.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/presentation/widgets/dock/dual_ring_menu.dart';

void main() {
  group('BoardLptBalancer & DualRingGeometry', () {
    test('balances subjects across 3 columns and computes bounded autoFit', () {
      final dayMap = <String, List<HomeworkItem>>{
        'math': List<HomeworkItem>.generate(
          5,
          (i) => HomeworkItem(id: 'm$i', book: '练习册', detail: 'P$i', ts: i),
        ),
        'chinese': List<HomeworkItem>.generate(
          3,
          (i) => HomeworkItem(id: 'c$i', book: '导学案', detail: '第$i课', ts: i),
        ),
        'english': const <HomeworkItem>[
          HomeworkItem(id: 'e1', book: '校本作业', detail: 'P10', ts: 1),
        ],
        'physics': const <HomeworkItem>[
          HomeworkItem(id: 'p1', book: '优化学案', detail: 'P8', ts: 1),
        ],
      };

      final layout = BoardLptBalancer.balance(
        dayMap: dayMap,
        subjectOrder: kSubjects.map((s) => s.id).toList(),
        viewportWidth: 1920,
        availableHeight: 960,
        baseFontPx: 24,
      );

      expect(layout.columns.length, 3);
      expect(layout.autoFitScale, inInclusiveRange(0.75, 1.0));
      final placedIds = layout.columns
          .expand((col) => col.map((m) => m.subjectId))
          .toSet();
      expect(placedIds, <String>{'math', 'chinese', 'english', 'physics'});
    });

    test('places all 10 subjects in 2 concentric non-overlapping arcs inside viewport', () {
      const viewport = Size(1920, 1080);
      const fabCenter = Offset(1820, 1030);
      final layout = DualRingGeometry.solve(
        fabCenter: fabCenter,
        viewport: viewport,
        subjects: kSubjects,
        buttonDiameter: 76,
      );

      expect(layout.placements.length, 10);
      for (final p in layout.placements) {
        expect(p.position.dx, greaterThanOrEqualTo(38));
        expect(p.position.dx, lessThanOrEqualTo(viewport.width - 38));
        expect(p.position.dy, greaterThanOrEqualTo(38));
        expect(p.position.dy, lessThanOrEqualTo(viewport.height - 38));
      }

      // Check zero overlap between any pair of buttons
      for (var i = 0; i < layout.placements.length; i++) {
        for (var j = i + 1; j < layout.placements.length; j++) {
          final dist =
              (layout.placements[i].position - layout.placements[j].position)
                  .distance;
          expect(dist, greaterThan(layout.buttonDiameter - 1));
        }
      }
    });
  });

  group('VadDspProcessor & TieCloud Anti-Hallucination', () {
    test('detects voiced speech segment and emits valid 44-byte RIFF/WAVE clip', () {
      final emitted = <VadSegmentEvent>[];
      final vad = VadDspProcessor(
        inputSampleRate: 16000,
        onSegmentReady: emitted.add,
      );

      // 1. 0.5s silence
      vad.processFloatFrame(Float32List(8000));

      // 2. 1.0s voiced 440Hz sine wave (above 80Hz HPF & noise floor)
      final tone = Float32List(16000);
      for (var i = 0; i < tone.length; i++) {
        tone[i] = 0.25 * math.sin(2 * math.pi * 440 * i / 16000);
      }
      vad.processFloatFrame(tone);

      // 3. 1.6s silence to trigger 1.4s pause-end emit
      vad.processFloatFrame(Float32List(25600));

      expect(emitted.length, 1);
      final wav = emitted.single.wavBytes;
      expect(wav.length, greaterThan(44));
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    });

    test('anti-hallucination accepts grounded homework and rejects logistics/hallucinated pages', () {
      const transcript =
          '同学们，数学作业写练习册十二到十三页明天交。另外物理课代表去办公室拿一下卷子。';
      const llmJson = '''
      {
        "items": [
          {
            "subject": "math",
            "book": "练习册",
            "detail": "P12-13",
            "due": "明天交",
            "note": "",
            "evidence": "数学作业写练习册十二到十三页明天交",
            "uncertain": false
          },
          {
            "subject": "physics",
            "book": "试卷",
            "detail": "去办公室拿一下卷子",
            "due": "",
            "note": "",
            "evidence": "物理课代表去办公室拿一下卷子",
            "uncertain": false
          },
          {
            "subject": "math",
            "book": "练习册",
            "detail": "P99",
            "due": "",
            "note": "",
            "evidence": "数学作业写练习册十二到十三页明天交",
            "uncertain": false
          }
        ]
      }
      ''';

      final items = TieCloudAiRepository.validateAiLabResponse(
        rawJsonText: llmJson,
        transcript: transcript,
      );
      expect(items.length, 1);
      expect(items.single.subjectId, 'math');
      expect(items.single.detail, 'P12-13');
    });
  });
}
