import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuoyetie/core/utils/card_image.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';

Future<XFile> sample(int w, int h, {bool noise = false}) async {
  final pixels = Uint8List(w * h * 4);
  if (noise) {
    var n = 151;
    for (var i = 0; i < pixels.length; i++) {
      n = (1664525 * n + 1013904223) & 0xffffffff;
      pixels[i] = n >> 24;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final frame = await codec.getNextFrame();
  try {
    final data = (await frame.image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!;
    return XFile.fromData(Uint8List.sublistView(data), name: '相册');
  } finally {
    frame.image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'anonymous Android files are identified by content, not suffix',
    () async {
      for (final (w, h) in [(100, 200), (810, 1620), (800, 200)]) {
        final image = await readCardImage(await sample(w, h), sticker: true);
        expect(image.width, lessThanOrEqualTo(400));
        expect(image.height, lessThanOrEqualTo(400));
        expect(image.width, lessThanOrEqualTo(w));
        expect(image.width / image.height, closeTo(w / h, .01));
        final sticker = CardSticker.read(
          CardSticker.photo(image.bytes).toJson(),
        );
        expect(sticker?.bytes, image.bytes);
      }
    },
  );
  test(
    'large portrait backgrounds fit the policy after PNG conversion',
    () async {
      final file = await sample(800, 1200, noise: true);
      expect(await file.length(), greaterThan(1800000));
      final image = await readCardImage(file, sticker: false);
      expect(image.width, lessThan(800));
      expect(image.width / image.height, closeTo(2 / 3, .005));
      expect(base64Encode(image.bytes).length, lessThanOrEqualTo(2400000));
      expect(CardStyle.isValidImageBytes(image.bytes), isTrue);
    },
  );
  test('both import paths reject oversized and disguised input', () async {
    for (final sticker in [false, true]) {
      for (final (bytes, message) in [
        (Uint8List(15 * 1024 * 1024 + 1), '15 MB'),
        (Uint8List.fromList(utf8.encode('<svg>wrong</svg>')), '不支持'),
        (
          Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, ...List.filled(32, 0)]),
          '解码',
        ),
      ]) {
        await expectLater(
          readCardImage(
            XFile.fromData(bytes, name: 'fake.png'),
            sticker: sticker,
          ),
          throwsA(
            isA<CardImageError>().having(
              (e) => e.message,
              'message',
              contains(message),
            ),
          ),
        );
      }
    }
  });
}
