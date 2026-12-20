/// Exponential reconnect backoff: 0.5 s, 1 s, 2 s, 4 s, 4 s, ...
class Backoff {
  Backoff({
    this.initial = const Duration(milliseconds: 500),
    this.max = const Duration(seconds: 4),
  });

  final Duration initial;
  final Duration max;
  int _attempt = 0;

  /// Number of delays handed out since the last [reset].
  int get attempts => _attempt;

  /// The delay before the next attempt; advances the sequence.
  Duration next() {
    final ms = initial.inMilliseconds * (1 << _attempt.clamp(0, 16));
    if (ms < max.inMilliseconds) _attempt++;
    return Duration(milliseconds: ms.clamp(0, max.inMilliseconds));
  }

  void reset() => _attempt = 0;
}
