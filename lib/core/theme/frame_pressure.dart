/// Per-surface pressure signal. Count Flutter frame intervals, not paint calls,
/// so an overloaded compositor is visible even when Dart paint is cheap.
final class FramePressure {
  Duration? _previous;
  int _frames = 0, _stalled = 0;
  void reset() {
    _previous = null;
    _frames = _stalled = 0;
  }

  bool sample(Duration elapsed) {
    final previous = _previous;
    _previous = elapsed;
    if (previous == null) return false;
    if ((elapsed - previous).inMilliseconds >= 85) _stalled++;
    if (++_frames < 20) return false;
    final reduce = _stalled >= 12;
    _frames = _stalled = 0;
    return reduce;
  }
}
