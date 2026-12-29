import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';

import '../../domain/entities/card_style.dart';

const cardImageTypes = XTypeGroup(
  label: '卡片图片',
  extensions: ['png', 'jpg', 'jpeg', 'webp'],
  mimeTypes: ['image/png', 'image/jpeg', 'image/webp'],
);

const _maxInputBytes = 15 * 1024 * 1024;

class CardImageError implements Exception {
  const CardImageError(this.message);
  final String message;
}

typedef CardImage = ({Uint8List bytes, int width, int height});

/// Keep original proportions and alpha. The limits apply to the PNG embedded
/// in the card, independently of the size of the original camera file.
Future<CardImage> readCardImage(XFile file, {required bool sticker}) async {
  const tooLarge = CardImageError('原图超过 15 MB，请先缩小图片');
  final Uint8List bytes;
  try {
    if (await file.length() > _maxInputBytes) throw tooLarge;
    bytes = await file.readAsBytes();
  } on CardImageError {
    rethrow;
  } catch (_) {
    throw const CardImageError('无法读取所选文件，请检查相册权限或换用本地文件');
  }
  if (bytes.length > _maxInputBytes) throw tooLarge;
  if (!CardStyle.isValidImageBytes(bytes)) {
    throw const CardImageError('不支持该图片，请选用 PNG、JPG 或 WebP');
  }

  try {
    // ImageDescriptor.encoded(...).width/height throw on Flutter Web.
    // The codec owns and disposes this buffer on every path.
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (width, height) {
        if (width < 1 || height < 1 || width * height > 40000000) {
          throw const CardImageError('图片尺寸异常或超过 4000 万像素，请先缩小图片');
        }
        final scale = math.min(
          1.0,
          math.min(
            (sticker ? 400 : 800) / width,
            (sticker ? 400 : 1200) / height,
          ),
        );
        return ui.TargetImageSize(
          width: math.max(1, (width * scale).round()),
          height: math.max(1, (height * scale).round()),
        );
      },
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final image = frame.image;
        final limit = sticker ? 750000 : 1800000;
        final result = await _png(image, limit);
        if (result != null) return result;

        // A detailed JPEG may be small on disk but large as lossless PNG.
        // Resample the bounded frame once, without decoding the source again.
        final scale = math.min(
          1.0,
          math.sqrt((limit * .23) / (image.width * image.height)),
        );
        final width = math.max(1, (image.width * scale).floor());
        final height = math.max(1, (image.height * scale).floor());
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawImageRect(
          image,
          ui.Rect.fromLTWH(
            0,
            0,
            image.width.toDouble(),
            image.height.toDouble(),
          ),
          ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          ui.Paint()..filterQuality = ui.FilterQuality.medium,
        );
        final picture = recorder.endRecording();
        try {
          final smaller = await picture.toImage(width, height);
          try {
            return await _png(smaller, limit) ??
                (throw const CardImageError('图片压缩后仍过大，请先裁剪图片'));
          } finally {
            smaller.dispose();
          }
        } finally {
          picture.dispose();
        }
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } on CardImageError {
    rethrow;
  } catch (_) {
    throw const CardImageError('图片解码失败，请检查图片是否损坏或重新导出');
  }
}

Future<CardImage?> _png(ui.Image image, int limit) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw const CardImageError('图片转换失败，请重新选择');
  if (data.lengthInBytes > limit) return null;
  return (
    bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    width: image.width,
    height: image.height,
  );
}
