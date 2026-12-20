import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ControlStyle { joystick, tilt }

/// Persistent controller preferences + identity. Each field is its own
/// [ValueNotifier] so UI pieces listen only to what they show.
class ControllerSettings {
  ControllerSettings._(this._prefs);

  final SharedPreferences? _prefs;

  late final String playerId;
  final controlStyle = ValueNotifier<ControlStyle>(ControlStyle.joystick);
  final hapticsOn = ValueNotifier<bool>(true);
  final hapticIntensity = ValueNotifier<double>(1.0);
  final reducedStimulation = ValueNotifier<bool>(false);
  final showDiagnostics = ValueNotifier<bool>(false);

  /// Calibrated neutral orientation (degrees); null until calibrated.
  double? neutralPitch;
  double? neutralSide;

  PairingInfo? lastPairing;

  static Future<ControllerSettings> load() async {
    SharedPreferences? p;
    try {
      p = await SharedPreferences.getInstance();
    } catch (_) {
      p = null; // e.g. unavailable storage: run with defaults.
    }
    final s = ControllerSettings._(p);
    s._read();
    return s;
  }

  /// In-memory settings for tests.
  @visibleForTesting
  factory ControllerSettings.memory() {
    final s = ControllerSettings._(null);
    s.playerId = _uuid();
    return s;
  }

  void _read() {
    final p = _prefs;
    var id = p?.getString('pid');
    if (id == null || id.isEmpty) {
      id = _uuid();
      p?.setString('pid', id);
    }
    playerId = id;
    if (p == null) return;
    controlStyle.value = p.getString('style') == 'tilt'
        ? ControlStyle.tilt
        : ControlStyle.joystick;
    hapticsOn.value = p.getBool('hap') ?? true;
    hapticIntensity.value = p.getDouble('hapI') ?? 1.0;
    reducedStimulation.value = p.getBool('calm') ?? false;
    showDiagnostics.value = p.getBool('diag') ?? false;
    neutralPitch = p.getDouble('nPitch');
    neutralSide = p.getDouble('nSide');
    final host = p.getString('lastHost');
    final code = p.getString('lastCode');
    final port = p.getInt('lastPort') ?? BeejuNet.defaultPort;
    if (host != null && code != null) {
      lastPairing = PairingInfo.manual('$host:$port', code);
    }
    controlStyle.addListener(
      () => p.setString('style', controlStyle.value.name),
    );
    hapticsOn.addListener(() => p.setBool('hap', hapticsOn.value));
    hapticIntensity.addListener(
      () => p.setDouble('hapI', hapticIntensity.value),
    );
    reducedStimulation.addListener(
      () => p.setBool('calm', reducedStimulation.value),
    );
    showDiagnostics.addListener(() => p.setBool('diag', showDiagnostics.value));
  }

  void saveCalibration(double pitch, double side) {
    neutralPitch = pitch;
    neutralSide = side;
    _prefs?.setDouble('nPitch', pitch);
    _prefs?.setDouble('nSide', side);
  }

  void savePairing(PairingInfo info) {
    lastPairing = info;
    _prefs?.setString('lastHost', info.host);
    _prefs?.setInt('lastPort', info.port);
    _prefs?.setString('lastCode', info.code);
  }

  static String _uuid() {
    final r = math.Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }
}
