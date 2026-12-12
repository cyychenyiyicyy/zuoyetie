import 'dart:math';

/// Generates unique item IDs compatible with yitie's `ts36-seq36-rand5` format.
class IdGenerator {
  IdGenerator._();

  static int _seq = 0;
  static final Random _rand = Random();

  static String next() {
    _seq = (_seq + 1) & 0xFFFFF;
    final tsPart = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final seqPart = _seq.toRadixString(36);
    final randPart = _rand.nextInt(36 * 36 * 36 * 36 * 36).toRadixString(36).padLeft(5, '0');
    return '$tsPart-$seqPart-$randPart';
  }
}
