import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';

void main() {
  test('subject overlays survive a policy round trip and reveal the original art when cleared', () {
    final local = CardStyle.fromJson({'radius': 18});
    final policy = CentralPolicy.fromJson({
      'subjectCards': {
        'math': {
          'style': {'radius': 28, 'caption': '验算'},
        },
      },
    });
    final control = CentralControlConfig(
      enrolled: true,
      serverUrl: 'https://example.invalid',
      deviceToken: 'web-view',
      effectivePolicy: CentralPolicy.fromJson(
        jsonDecode(jsonEncode(policy.toJson())),
      ),
    );
    final db = HomeworkDb.blank().copyWith(
      styles: {'chinese': local, 'math': local},
      control: control,
    );
    expect(db.displayStyle('math')?.radius, 28);
    expect(db.displayStyle('math')?.caption, '验算');
    expect(db.displayStyle('chinese'), same(local));
    expect(db.hasManagedCard('math'), isTrue);
    expect(db.hasManagedCard('chinese'), isFalse);
    expect(
      db.copyWith(control: const CentralControlConfig()).displayStyle('math'),
      same(local),
    );
  });
  test('appearance contains inline art and only visual preferences', () {
    final image = Uint8List.fromList([
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      0,
      0,
      0,
      0,
    ]);
    final db = HomeworkDb.blank().copyWith(
      styles: {
        'math': CardStyle.fromJson({
          'image': base64Encode(image),
          'imageFile': 'private.img',
        }),
      },
    );
    final data = db.previewAppearance();
    expect(data.keys, unorderedEquals(['prefs', 'cardStyles', 'cardBg']));
    expect(jsonEncode(data), isNot(contains('private.img')));
    expect(jsonEncode(data), isNot(contains('deviceToken')));
    expect(data['cardStyles']['math']['image'], base64Encode(image));
  });
}
