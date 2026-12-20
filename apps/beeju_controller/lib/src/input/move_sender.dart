import 'dart:async';

/// Coalesces high-rate movement input into at most one `mv` per tick
/// (33 ms ≈ 30 Hz): sends the latest vector when it changed, a keepalive
/// every [keepalive] while non-zero, and always an explicit zero on release.
class MoveSender {
  MoveSender(
    this._emit, {
    this.tick = const Duration(milliseconds: 33),
    this.keepalive = const Duration(milliseconds: 100),
    int Function()? clockMs,
  }) : _now = clockMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final void Function(double x, double y, bool tilt) _emit;
  final Duration tick;
  final Duration keepalive;
  final int Function() _now;

  double _x = 0, _y = 0;
  bool _tilt = false;
  double _sentX = 0, _sentY = 0;
  int _lastSentMs = 0;
  Timer? _timer;

  double get x => _x;
  double get y => _y;
  bool get isActive => _x != 0 || _y != 0;

  /// Update the desired vector; it is sent on the next tick.
  void set(double x, double y, {bool tilt = false}) {
    _x = x;
    _y = y;
    _tilt = tilt;
    if (isActive) _timer ??= Timer.periodic(tick, (_) => flush());
  }

  /// Release: zero immediately (not waiting for the tick) and stop.
  void release() {
    _x = 0;
    _y = 0;
    _timer?.cancel();
    _timer = null;
    _send();
  }

  /// One tick. Public for tests.
  void flush() {
    final changed =
        (_x - _sentX).abs() > 0.004 ||
        (_y - _sentY).abs() > 0.004 ||
        ((_x == 0 && _y == 0) != (_sentX == 0 && _sentY == 0));
    final stale = _now() - _lastSentMs >= keepalive.inMilliseconds;
    if (changed || (isActive && stale)) _send();
    if (!isActive) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _send() {
    _sentX = _x;
    _sentY = _y;
    _lastSentMs = _now();
    _emit(_x, _y, _tilt);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
