import 'dart:math' as math;

/// Detects a deliberate gentle shake from linear (gravity-free) acceleration.
///
/// A shake = at least [peaksNeeded] acceleration peaks above [threshold]
/// m/s², where consecutive peaks point in roughly opposite directions, all
/// within [window]. Peaks closer than [minPeakGap] are treated as the rebound
/// of a single bump and ignored. After a detection the detector is silent
/// for [cooldown].
class ShakeDetector {
  ShakeDetector({
    this.threshold = 11,
    this.window = const Duration(milliseconds: 700),
    this.cooldown = const Duration(milliseconds: 1200),
    this.minPeakGap = const Duration(milliseconds: 90),
    this.peaksNeeded = 2,
  });

  final double threshold;
  final Duration window;
  final Duration cooldown;
  final Duration minPeakGap;
  final int peaksNeeded;

  /// When false, samples are ignored (e.g. while the joystick is dragged).
  bool enabled = true;

  bool _armed = true;
  int _lastPeakMs = -1 << 30;
  int _cooldownUntilMs = -1 << 30;
  int _chainStartMs = 0;
  int _chain = 0;
  double _dx = 0, _dy = 0, _dz = 0; // direction of last counted peak

  // Running maximum of the current excursion above threshold.
  double _peakMag = 0;
  double _px = 0, _py = 0, _pz = 0;
  int _peakMs = 0;

  void reset() {
    _armed = true;
    _chain = 0;
    _peakMag = 0;
  }

  /// Feed one sample. [ms] is a monotonic timestamp in milliseconds.
  /// Returns true exactly when a shake is recognised.
  bool add(int ms, double x, double y, double z) {
    if (!enabled) {
      reset();
      return false;
    }
    final mag = math.sqrt(x * x + y * y + z * z);
    if (mag >= threshold) {
      // Inside an excursion: track its strongest sample.
      if (_armed) {
        _armed = false;
        _peakMag = 0;
      }
      if (mag > _peakMag) {
        _peakMag = mag;
        _px = x;
        _py = y;
        _pz = z;
        _peakMs = ms;
      }
      return false;
    }
    if (_armed || mag > threshold * 0.6) return false;
    // Excursion finished (hysteresis): evaluate the peak.
    _armed = true;
    final peakMag = _peakMag;
    _peakMag = 0;
    return _onPeak(_peakMs, _px / peakMag, _py / peakMag, _pz / peakMag);
  }

  bool _onPeak(int ms, double dx, double dy, double dz) {
    if (ms < _cooldownUntilMs) return false;
    if (ms - _lastPeakMs < minPeakGap.inMilliseconds) {
      // Rebound of the same bump: ignore, keep the chain as it was.
      return false;
    }
    final continues =
        _chain > 0 &&
        ms - _chainStartMs <= window.inMilliseconds &&
        (dx * _dx + dy * _dy + dz * _dz) < -0.3;
    if (continues) {
      _chain++;
    } else {
      _chain = 1;
      _chainStartMs = ms;
    }
    _lastPeakMs = ms;
    _dx = dx;
    _dy = dy;
    _dz = dz;
    if (_chain >= peaksNeeded) {
      _chain = 0;
      _cooldownUntilMs = ms + cooldown.inMilliseconds;
      return true;
    }
    return false;
  }
}
