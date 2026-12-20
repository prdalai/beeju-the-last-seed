import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'shake_detector.dart';
import 'tilt_math.dart';

/// Owns the (single) accelerometer and user-accelerometer subscriptions.
///
/// Exposes a low-passed gravity vector (notifies at sensor rate — listen
/// from painters / input logic only, never to rebuild widgets) and fires
/// [onShake] when the shake detector is enabled and recognises a shake.
class MotionService extends ChangeNotifier {
  MotionService();

  /// Low-passed gravity in device coordinates (m/s²).
  double gx = 0, gy = TiltMath.g * 0.7, gz = TiltMath.g * 0.7;

  /// True once at least one real accelerometer sample arrived.
  final available = ValueNotifier<bool>(false);

  final shake = ShakeDetector();

  /// Bumped to ask the UI to run the neutral-orientation calibration.
  final calibrateRequest = ValueNotifier<int>(0);
  void Function()? onShake;

  /// Enable shake detection (plant mode). Off by default.
  bool get shakeEnabled => _shakeEnabled;
  bool _shakeEnabled = false;
  set shakeEnabled(bool v) {
    if (v == _shakeEnabled) return;
    _shakeEnabled = v;
    shake.reset();
    _syncUserAccel();
  }

  /// Temporarily ignore shakes (joystick being dragged).
  set suppressShake(bool v) => shake.enabled = !v;

  StreamSubscription<AccelerometerEvent>? _accSub;
  StreamSubscription<UserAccelerometerEvent>? _userSub;
  bool _running = false;
  int _lastUs = 0;
  final _sw = Stopwatch()..start();

  void start() {
    if (_running) return;
    _running = true;
    // On web the plugin's streams are single-subscription: subscribe once
    // and keep it for the app's lifetime.
    if (_accSub == null) {
      try {
        _accSub = accelerometerEventStream(
          samplingPeriod: SensorInterval.gameInterval,
        ).listen(_onAccel, onError: (Object _) {}, cancelOnError: false);
      } catch (_) {
        // No sensor support on this platform.
      }
    }
    _syncUserAccel();
  }

  /// Background: release native sensors (kept alive on web, see [start]).
  void stop() {
    if (!_running) return;
    _running = false;
    if (!kIsWeb) {
      _accSub?.cancel();
      _accSub = null;
      _userSub?.cancel();
      _userSub = null;
    }
  }

  void _syncUserAccel() {
    final want = _running && _shakeEnabled;
    if (want && _userSub == null) {
      try {
        _userSub = userAccelerometerEventStream(
          samplingPeriod: SensorInterval.gameInterval,
        ).listen(_onUser, onError: (Object _) {}, cancelOnError: false);
      } catch (_) {}
    } else if (!want && _userSub != null && !kIsWeb) {
      _userSub?.cancel();
      _userSub = null;
    }
  }

  void _onAccel(AccelerometerEvent e) {
    if (!_running) return;
    final us = _sw.elapsedMicroseconds;
    final dt = _lastUs == 0 ? 0.02 : (us - _lastUs) / 1e6;
    _lastUs = us;
    final first = !available.value;
    if (first) {
      gx = e.x;
      gy = e.y;
      gz = e.z;
      available.value = true;
    } else {
      final a = TiltMath.lowPassAlpha(dt.clamp(0.0, 0.2), 0.06);
      gx += (e.x - gx) * a;
      gy += (e.y - gy) * a;
      gz += (e.z - gz) * a;
    }
    notifyListeners();
  }

  void _onUser(UserAccelerometerEvent e) {
    if (!_running || !_shakeEnabled) return;
    if (shake.add(_sw.elapsedMilliseconds, e.x, e.y, e.z)) onShake?.call();
  }

  double get pitch => TiltMath.pitchDeg(gx, gy, gz);
  double get side => TiltMath.sideDeg(gx, gy, gz);

  @override
  void dispose() {
    _accSub?.cancel();
    _userSub?.cancel();
    available.dispose();
    super.dispose();
  }
}
