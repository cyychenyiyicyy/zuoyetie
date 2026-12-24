import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Pure-Dart ISO/IEC 18004 QR Code encoder (Byte mode, Error Correction Level M,
/// Versions 1-15, supporting up to 412 UTF-8 bytes) with zero external packages.
class QrMatrix {
  const QrMatrix({
    required this.version,
    required this.size,
    required this.maskPattern,
    required this.modules,
  });

  final int version;
  final int size;
  final int maskPattern;

  /// Row-major `size * size` dark-module flags (`true` = dark, `false` = light).
  final List<bool> modules;

  bool isDark(int row, int col) => modules[row * size + col];
}

class QrCodeEncoder {
  const QrCodeEncoder._();

  // ISO/IEC 18004 Table 9 — Error Correction Level M parameters for Versions 1..15:
  // (totalCodewords, ecPerBlock, g1Blocks, g1DataCws, g2Blocks, g2DataCws)
  static const List<(int, int, int, int, int, int)> _ecTableM =
      <(int, int, int, int, int, int)>[
        (0, 0, 0, 0, 0, 0), // unused index 0
        (26, 10, 1, 16, 0, 0), // V1
        (44, 16, 1, 28, 0, 0), // V2
        (70, 26, 1, 44, 0, 0), // V3
        (100, 18, 2, 32, 0, 0), // V4
        (134, 24, 2, 43, 0, 0), // V5
        (172, 16, 4, 27, 0, 0), // V6
        (196, 18, 4, 31, 0, 0), // V7
        (242, 22, 2, 38, 2, 39), // V8
        (292, 22, 3, 36, 2, 37), // V9
        (346, 26, 4, 43, 1, 44), // V10
        (404, 30, 1, 50, 4, 51), // V11
        (466, 22, 6, 36, 2, 37), // V12
        (532, 22, 8, 37, 1, 38), // V13
        (581, 24, 4, 40, 5, 41), // V14
        (655, 24, 5, 41, 5, 42), // V15
      ];

  // ISO/IEC 18004 Annex E Table E.1 — Alignment pattern center coordinates
  static const List<List<int>> _alignmentCoords = <List<int>>[
    <int>[], // unused
    <int>[], // V1
    <int>[6, 18], // V2
    <int>[6, 22], // V3
    <int>[6, 26], // V4
    <int>[6, 30], // V5
    <int>[6, 34], // V6
    <int>[6, 22, 38], // V7
    <int>[6, 24, 42], // V8
    <int>[6, 26, 46], // V9
    <int>[6, 28, 50], // V10
    <int>[6, 30, 54], // V11
    <int>[6, 32, 58], // V12
    <int>[6, 34, 62], // V13
    <int>[6, 26, 46, 66], // V14
    <int>[6, 26, 48, 70], // V15
  ];

  // GF(256) exp/log tables with primitive polynomial 0x11D
  static final Uint8List _gfExp = _buildGfExp();
  static final Uint8List _gfLog = _buildGfLog(_gfExp);

  static Uint8List _buildGfExp() {
    final exp = Uint8List(512);
    var x = 1;
    for (var i = 0; i < 255; i++) {
      exp[i] = x;
      x <<= 1;
      if ((x & 0x100) != 0) x ^= 0x11D;
    }
    for (var i = 255; i < 512; i++) {
      exp[i] = exp[i - 255];
    }
    return exp;
  }

  static Uint8List _buildGfLog(Uint8List exp) {
    final log = Uint8List(256);
    for (var i = 0; i < 255; i++) {
      log[exp[i]] = i;
    }
    return log;
  }

  static int _gfMul(int a, int b) {
    if (a == 0 || b == 0) return 0;
    return _gfExp[_gfLog[a] + _gfLog[b]];
  }

  static List<int> _rsGeneratorPoly(int degree) {
    var poly = <int>[1];
    for (var i = 0; i < degree; i++) {
      final factor = <int>[1, _gfExp[i]];
      final next = List<int>.filled(poly.length + 1, 0);
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= _gfMul(poly[j], factor[0]);
        next[j + 1] ^= _gfMul(poly[j], factor[1]);
      }
      poly = next;
    }
    return poly;
  }

  static List<int> _rsComputeEcc(List<int> data, int ecLen) {
    final gen = _rsGeneratorPoly(ecLen);
    final rem = List<int>.filled(ecLen, 0);
    for (final b in data) {
      final factor = b ^ rem[0];
      for (var i = 0; i < ecLen - 1; i++) {
        rem[i] = rem[i + 1];
      }
      rem[ecLen - 1] = 0;
      if (factor != 0) {
        for (var i = 0; i < ecLen; i++) {
          rem[i] ^= _gfMul(gen[i + 1], factor);
        }
      }
    }
    return rem;
  }

  /// Encodes UTF-8 [text] into a standards-compliant QR Code (EC Level M).
  static QrMatrix encode(String text) {
    final bytes = utf8.encode(text);
    final version = _chooseVersion(bytes.length);
    final spec = _ecTableM[version];
    final ecPerBlock = spec.$2;
    final g1Blocks = spec.$3;
    final g1Data = spec.$4;
    final g2Blocks = spec.$5;
    final g2Data = spec.$6;
    final totalDataCws = g1Blocks * g1Data + g2Blocks * g2Data;

    final dataCws = _encodeByteData(bytes, version, totalDataCws);
    final allCws = _interleaveBlocks(
      dataCws,
      ecPerBlock: ecPerBlock,
      g1Blocks: g1Blocks,
      g1Data: g1Data,
      g2Blocks: g2Blocks,
      g2Data: g2Data,
    );

    final size = 4 * version + 17;
    final baseModules = List<bool>.filled(size * size, false);
    final isFunction = List<bool>.filled(size * size, false);

    _drawFunctionPatterns(version, size, baseModules, isFunction);
    _placeCodewords(size, baseModules, isFunction, allCws);

    var bestMask = 0;
    var bestPenalty = 1 << 30;
    List<bool>? bestModules;

    for (var mask = 0; mask < 8; mask++) {
      final candidate = List<bool>.from(baseModules);
      _applyMask(size, candidate, isFunction, mask);
      _drawFormatInfo(size, candidate, mask);
      if (version >= 7) {
        _drawVersionInfo(version, size, candidate);
      }
      final penalty = _evaluatePenalty(size, candidate);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestMask = mask;
        bestModules = candidate;
      }
    }

    return QrMatrix(
      version: version,
      size: size,
      maskPattern: bestMask,
      modules: bestModules!,
    );
  }

  static int _chooseVersion(int byteCount) {
    for (var v = 1; v <= 15; v++) {
      final spec = _ecTableM[v];
      final dataCws = spec.$3 * spec.$4 + spec.$5 * spec.$6;
      final countBits = v < 10 ? 8 : 16;
      final neededBits = 4 + countBits + byteCount * 8;
      if (neededBits <= dataCws * 8) return v;
    }
    throw ArgumentError('QR payload too large ($byteCount UTF-8 bytes, max 412)');
  }

  static List<int> _encodeByteData(
    List<int> bytes,
    int version,
    int totalDataCws,
  ) {
    final bits = <int>[];
    void appendBits(int value, int length) {
      for (var i = length - 1; i >= 0; i--) {
        bits.add((value >> i) & 1);
      }
    }

    // Mode indicator: Byte mode = 0100
    appendBits(0x4, 4);
    // Character count indicator: 8 bits for V1-9, 16 bits for V10-26
    appendBits(bytes.length, version < 10 ? 8 : 16);
    for (final b in bytes) {
      appendBits(b, 8);
    }

    final maxBits = totalDataCws * 8;
    // Terminator (up to 4 zero bits)
    final termLen = math.min(4, maxBits - bits.length);
    for (var i = 0; i < termLen; i++) {
      bits.add(0);
    }
    // Pad to byte boundary
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final out = <int>[];
    for (var i = 0; i < bits.length; i += 8) {
      var val = 0;
      for (var b = 0; b < 8; b++) {
        val = (val << 1) | bits[i + b];
      }
      out.add(val);
    }
    // Alternating pad bytes 0xEC, 0x11
    var padIdx = 0;
    while (out.length < totalDataCws) {
      out.add((padIdx++ & 1) == 0 ? 0xEC : 0x11);
    }
    return out;
  }

  static List<int> _interleaveBlocks(
    List<int> dataCws, {
    required int ecPerBlock,
    required int g1Blocks,
    required int g1Data,
    required int g2Blocks,
    required int g2Data,
  }) {
    final dataBlocks = <List<int>>[];
    final ecBlocks = <List<int>>[];
    var offset = 0;
    for (var i = 0; i < g1Blocks; i++) {
      final blk = dataCws.sublist(offset, offset + g1Data);
      offset += g1Data;
      dataBlocks.add(blk);
      ecBlocks.add(_rsComputeEcc(blk, ecPerBlock));
    }
    for (var i = 0; i < g2Blocks; i++) {
      final blk = dataCws.sublist(offset, offset + g2Data);
      offset += g2Data;
      dataBlocks.add(blk);
      ecBlocks.add(_rsComputeEcc(blk, ecPerBlock));
    }

    final result = <int>[];
    final maxDataLen = math.max(g1Data, g2Data);
    for (var i = 0; i < maxDataLen; i++) {
      for (final blk in dataBlocks) {
        if (i < blk.length) result.add(blk[i]);
      }
    }
    for (var i = 0; i < ecPerBlock; i++) {
      for (final ec in ecBlocks) {
        result.add(ec[i]);
      }
    }
    return result;
  }

  static void _setFunction(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    int row,
    int col,
    bool dark,
  ) {
    if (row < 0 || col < 0 || row >= size || col >= size) return;
    final idx = row * size + col;
    modules[idx] = dark;
    isFunction[idx] = true;
  }

  static void _drawFinderPattern(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    int top,
    int left,
  ) {
    for (var dr = -1; dr <= 7; dr++) {
      for (var dc = -1; dc <= 7; dc++) {
        final r = top + dr;
        final c = left + dc;
        if (r < 0 || c < 0 || r >= size || c >= size) continue;
        final inOuter = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
        final isBorder = dr == 0 || dr == 6 || dc == 0 || dc == 6;
        final isCenter = dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4;
        _setFunction(
          size,
          modules,
          isFunction,
          r,
          c,
          inOuter && (isBorder || isCenter),
        );
      }
    }
  }

  static void _drawAlignmentPattern(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    int centerRow,
    int centerCol,
  ) {
    for (var dr = -2; dr <= 2; dr++) {
      for (var dc = -2; dc <= 2; dc++) {
        final dist = math.max(dr.abs(), dc.abs());
        _setFunction(
          size,
          modules,
          isFunction,
          centerRow + dr,
          centerCol + dc,
          dist != 1,
        );
      }
    }
  }

  static void _drawFunctionPatterns(
    int version,
    int size,
    List<bool> modules,
    List<bool> isFunction,
  ) {
    // Timing patterns (row 6 and col 6)
    for (var i = 0; i < size; i++) {
      _setFunction(size, modules, isFunction, 6, i, i.isEven);
      _setFunction(size, modules, isFunction, i, 6, i.isEven);
    }

    // Three finder patterns + white separators
    _drawFinderPattern(size, modules, isFunction, 0, 0);
    _drawFinderPattern(size, modules, isFunction, 0, size - 7);
    _drawFinderPattern(size, modules, isFunction, size - 7, 0);

    // Alignment patterns
    final coords = _alignmentCoords[version];
    for (var i = 0; i < coords.length; i++) {
      for (var j = 0; j < coords.length; j++) {
        final isTopLeft = i == 0 && j == 0;
        final isTopRight = i == 0 && j == coords.length - 1;
        final isBottomLeft = i == coords.length - 1 && j == 0;
        if (isTopLeft || isTopRight || isBottomLeft) continue;
        _drawAlignmentPattern(size, modules, isFunction, coords[i], coords[j]);
      }
    }

    // Reserve format info strips & dark module
    for (var i = 0; i <= 8; i++) {
      if (i != 6) {
        _setFunction(size, modules, isFunction, 8, i, false);
        _setFunction(size, modules, isFunction, i, 8, false);
      }
    }
    for (var i = size - 8; i < size; i++) {
      _setFunction(size, modules, isFunction, 8, i, false);
      _setFunction(size, modules, isFunction, i, 8, false);
    }
    // Always-dark module at (4*version + 9, 8)
    _setFunction(size, modules, isFunction, size - 8, 8, true);

    // Reserve version info blocks for V7+
    if (version >= 7) {
      for (var i = 0; i < 18; i++) {
        final a = size - 11 + (i % 3);
        final b = i ~/ 3;
        _setFunction(size, modules, isFunction, b, a, false);
        _setFunction(size, modules, isFunction, a, b, false);
      }
    }
  }

  static void _placeCodewords(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    List<int> codewords,
  ) {
    final totalBits = codewords.length * 8;
    var bitIdx = 0;
    var upward = true;

    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5; // skip vertical timing column
      for (var step = 0; step < size; step++) {
        final row = upward ? (size - 1 - step) : step;
        for (var j = 0; j < 2; j++) {
          final col = right - j;
          final idx = row * size + col;
          if (isFunction[idx]) continue;
          var dark = false;
          if (bitIdx < totalBits) {
            final cw = codewords[bitIdx >> 3];
            dark = ((cw >> (7 - (bitIdx & 7))) & 1) != 0;
            bitIdx++;
          }
          modules[idx] = dark;
        }
      }
      upward = !upward;
    }
  }

  static bool _maskBit(int mask, int row, int col) {
    return switch (mask) {
      0 => (row + col) % 2 == 0,
      1 => row % 2 == 0,
      2 => col % 3 == 0,
      3 => (row + col) % 3 == 0,
      4 => ((row ~/ 2) + (col ~/ 3)) % 2 == 0,
      5 => ((row * col) % 2) + ((row * col) % 3) == 0,
      6 => (((row * col) % 2) + ((row * col) % 3)) % 2 == 0,
      7 => (((row + col) % 2) + ((row * col) % 3)) % 2 == 0,
      _ => false,
    };
  }

  static void _applyMask(
    int size,
    List<bool> modules,
    List<bool> isFunction,
    int mask,
  ) {
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        final idx = r * size + c;
        if (!isFunction[idx] && _maskBit(mask, r, c)) {
          modules[idx] = !modules[idx];
        }
      }
    }
  }

  static int _formatInfoBits(int maskPattern) {
    // EC Level M indicator = 00
    final data = maskPattern & 0x7;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ (((rem >> 9) & 1) * 0x537);
    }
    return ((data << 10) | rem) ^ 0x5412;
  }

  static void _drawFormatInfo(int size, List<bool> modules, int maskPattern) {
    final bits = _formatInfoBits(maskPattern);
    bool bit(int pos) => ((bits >> pos) & 1) != 0;

    // Copy 1 around top-left finder
    for (var i = 0; i <= 5; i++) {
      modules[8 * size + i] = bit(14 - i);
    }
    modules[8 * size + 7] = bit(8);
    modules[8 * size + 8] = bit(7);
    modules[7 * size + 8] = bit(6);
    for (var i = 0; i <= 5; i++) {
      modules[(5 - i) * size + 8] = bit(5 - i);
    }

    // Copy 2 split along bottom-left and top-right
    for (var i = 0; i <= 6; i++) {
      modules[(size - 1 - i) * size + 8] = bit(14 - i);
    }
    modules[(size - 8) * size + 8] = true; // dark module
    for (var i = 0; i <= 7; i++) {
      modules[8 * size + (size - 8 + i)] = bit(7 - i);
    }
  }

  static int _versionInfoBits(int version) {
    var rem = version;
    for (var i = 0; i < 12; i++) {
      rem = (rem << 1) ^ (((rem >> 11) & 1) * 0x1F25);
    }
    return (version << 12) | rem;
  }

  static void _drawVersionInfo(int version, int size, List<bool> modules) {
    final bits = _versionInfoBits(version);
    for (var i = 0; i < 18; i++) {
      final dark = ((bits >> i) & 1) != 0;
      final a = size - 11 + (i % 3);
      final b = i ~/ 3;
      modules[b * size + a] = dark;
      modules[a * size + b] = dark;
    }
  }

  static int _evaluatePenalty(int size, List<bool> modules) {
    var penalty = 0;

    // Rule 1: 5+ consecutive modules of same color in row/col
    for (var r = 0; r < size; r++) {
      var runColor = modules[r * size];
      var runLen = 1;
      for (var c = 1; c < size; c++) {
        final cur = modules[r * size + c];
        if (cur == runColor) {
          runLen++;
        } else {
          if (runLen >= 5) penalty += 3 + (runLen - 5);
          runColor = cur;
          runLen = 1;
        }
      }
      if (runLen >= 5) penalty += 3 + (runLen - 5);
    }
    for (var c = 0; c < size; c++) {
      var runColor = modules[c];
      var runLen = 1;
      for (var r = 1; r < size; r++) {
        final cur = modules[r * size + c];
        if (cur == runColor) {
          runLen++;
        } else {
          if (runLen >= 5) penalty += 3 + (runLen - 5);
          runColor = cur;
          runLen = 1;
        }
      }
      if (runLen >= 5) penalty += 3 + (runLen - 5);
    }

    // Rule 2: 2x2 same-color blocks
    for (var r = 0; r < size - 1; r++) {
      for (var c = 0; c < size - 1; c++) {
        final v = modules[r * size + c];
        if (v == modules[r * size + c + 1] &&
            v == modules[(r + 1) * size + c] &&
            v == modules[(r + 1) * size + c + 1]) {
          penalty += 3;
        }
      }
    }

    // Rule 3: Finder-like 1:1:3:1:1 patterns with 4 light modules on either side
    bool matchFinderRun(bool Function(int) at, int start) {
      const p1 = <bool>[
        true,
        false,
        true,
        true,
        true,
        false,
        true,
        false,
        false,
        false,
        false,
      ];
      const p2 = <bool>[
        false,
        false,
        false,
        false,
        true,
        false,
        true,
        true,
        true,
        false,
        true,
      ];
      var m1 = true;
      var m2 = true;
      for (var i = 0; i < 11; i++) {
        final v = at(start + i);
        if (v != p1[i]) m1 = false;
        if (v != p2[i]) m2 = false;
        if (!m1 && !m2) return false;
      }
      return true;
    }

    for (var r = 0; r < size; r++) {
      for (var c = 0; c <= size - 11; c++) {
        if (matchFinderRun((i) => modules[r * size + i], c)) penalty += 40;
      }
    }
    for (var c = 0; c < size; c++) {
      for (var r = 0; r <= size - 11; r++) {
        if (matchFinderRun((i) => modules[i * size + c], r)) penalty += 40;
      }
    }

    // Rule 4: Balance of dark modules vs 50%
    var darkCount = 0;
    for (final m in modules) {
      if (m) darkCount++;
    }
    final total = size * size;
    final k = ((darkCount * 20 - total * 10).abs() + total - 1) ~/ total - 1;
    penalty += math.max(0, k) * 10;

    return penalty;
  }
}

/// Crisp custom-painted QR Code widget with guaranteed quiet zone.
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    super.key,
    required this.data,
    this.size = 240,
    this.quietZoneModules = 4,
    this.foregroundColor = Colors.black,
    this.backgroundColor = Colors.white,
  });

  final String data;
  final double size;
  final int quietZoneModules;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final matrix = QrCodeEncoder.encode(data);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _QrCodePainter(
          matrix: matrix,
          quietZone: quietZoneModules,
          fg: foregroundColor,
          bg: backgroundColor,
        ),
      ),
    );
  }
}

class _QrCodePainter extends CustomPainter {
  const _QrCodePainter({
    required this.matrix,
    required this.quietZone,
    required this.fg,
    required this.bg,
  });

  final QrMatrix matrix;
  final int quietZone;
  final Color fg;
  final Color bg;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = bg;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final totalModules = matrix.size + quietZone * 2;
    final modulePx = math.min(size.width, size.height) / totalModules;
    final offsetX = (size.width - modulePx * totalModules) / 2;
    final offsetY = (size.height - modulePx * totalModules) / 2;

    final fgPaint = Paint()
      ..color = fg
      ..isAntiAlias = false;

    for (var r = 0; r < matrix.size; r++) {
      for (var c = 0; c < matrix.size; c++) {
        if (!matrix.isDark(r, c)) continue;
        final left = offsetX + (c + quietZone) * modulePx;
        final top = offsetY + (r + quietZone) * modulePx;
        // Slight overlap (+0.35px) prevents hairline anti-alias gaps on fractional DPI
        canvas.drawRect(
          Rect.fromLTWH(left, top, modulePx + 0.35, modulePx + 0.35),
          fgPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) =>
      oldDelegate.matrix != matrix ||
      oldDelegate.quietZone != quietZone ||
      oldDelegate.fg != fg ||
      oldDelegate.bg != bg;
}
