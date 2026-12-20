import 'dart:async';

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'haptic_patterns.dart';

/// Plays named haptic patterns on the best available backend:
/// Core Haptics (iOS, native channel), Android vibration waveforms (native
/// channel), Flutter [HapticFeedback] (fallback) or nothing (web).
///
/// Guarantees: per-pattern cooldowns, global intensity + disable switch,
/// reduced-stimulation scaling, and no overlapping uncontrolled playback — a
/// new pattern replaces the running one unless the running one has a higher
/// priority and is still playing.
class HapticDirector {
  HapticDirector({MethodChannel? channel, int Function()? clockMs})
    : _channel = channel ?? const MethodChannel('beeju/haptics'),
      _now = clockMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final MethodChannel _channel;
  final int Function() _now;

  HapticSupport _support = HapticSupport.none;
  HapticSupport get support => _support;

  bool enabled = true;
  double intensity = 1.0;
  bool reducedStimulation = false;

  final Map<HapticPattern, int> _lastPlayed = {};
  int _busyUntilMs = 0;
  int _busyPriority = -1;
  final List<Timer> _fallbackTimers = [];

  /// Queries the native side. Call once at startup.
  Future<HapticSupport> init() async {
    if (kIsWeb) return _support = HapticSupport.none;
    try {
      final caps = await _channel.invokeMapMethod<String, Object?>(
        'capabilities',
      );
      _support = HapticSupport.tryParse(caps?['support']);
      if (_support == HapticSupport.none && caps?['basic'] == true) {
        _support = HapticSupport.basic;
      }
    } on MissingPluginException {
      _support = _mobile ? HapticSupport.basic : HapticSupport.none;
    } on PlatformException {
      _support = _mobile ? HapticSupport.basic : HapticSupport.none;
    }
    debugPrint('haptics support: $_support');
    return _support;
  }

  bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  /// Light local confirmation for every tap.
  void tap() => play(HapticPattern.select, 0.8);

  /// Request [pattern] at [strength] 0..1. Returns true when it played.
  bool play(HapticPattern pattern, [double strength = 1]) {
    if (!enabled || _support == HapticSupport.none) return false;
    final design = HapticPatterns.designs[pattern];
    if (design == null) return false;
    final now = _now();
    final last = _lastPlayed[pattern];
    if (last != null && now - last < design.cooldownMs) return false;
    if (now < _busyUntilMs && design.priority < _busyPriority) return false;
    if (reducedStimulation && pattern == HapticPattern.waterFlow) {
      // Keep the trickle but at half the rate.
      if (last != null && now - last < design.cooldownMs * 2) return false;
    }
    final scale =
        strength.clamp(0.0, 1.0) *
        intensity.clamp(0.0, 1.0) *
        (reducedStimulation ? 0.55 : 1.0);
    if (scale <= 0.01) return false;
    _lastPlayed[pattern] = now;
    _busyUntilMs = now + (design.length * 1000).round();
    _busyPriority = design.priority;
    _dispatch(pattern, design, scale);
    return true;
  }

  void stop() {
    _busyUntilMs = 0;
    _busyPriority = -1;
    _cancelFallback();
    if (_support == HapticSupport.coreHaptics ||
        _support == HapticSupport.android) {
      _channel.invokeMethod<void>('stop').catchError((Object _) {});
    }
  }

  void _dispatch(HapticPattern p, HapticDesign d, double scale) {
    switch (_support) {
      case HapticSupport.coreHaptics:
      case HapticSupport.android:
        _channel
            .invokeMethod<void>('play', {
              'pattern': p.name,
              'intensity': scale,
              'events': [for (final e in d.events) e.toWire(scale)],
            })
            .catchError((Object _) {
              _support = HapticSupport.basic;
              _fallback(d, scale);
            });
      case HapticSupport.basic:
        _fallback(d, scale);
      case HapticSupport.none:
        break;
    }
  }

  /// Approximates a design with Flutter's impact feedback, one call per
  /// event, timer-scheduled so a newer pattern can cancel it.
  void _fallback(HapticDesign d, double scale) {
    _cancelFallback();
    for (final e in d.events) {
      final level = e.intensity * scale;
      void fire() {
        if (level > 0.7) {
          HapticFeedback.heavyImpact();
        } else if (level > 0.4) {
          HapticFeedback.mediumImpact();
        } else if (level > 0.15) {
          HapticFeedback.lightImpact();
        } else {
          HapticFeedback.selectionClick();
        }
      }

      final ms = (e.time * 1000).round();
      if (ms == 0) {
        fire();
      } else {
        _fallbackTimers.add(Timer(Duration(milliseconds: ms), fire));
      }
    }
  }

  void _cancelFallback() {
    for (final t in _fallbackTimers) {
      t.cancel();
    }
    _fallbackTimers.clear();
  }
}
