import 'dart:convert';

import '../constants/net.dart';
import '../models/controller_mode.dart';
import '../models/haptic_pattern.dart';
import '../models/waste.dart';

/// Wire format: one JSON object per WebSocket text frame, with a short type
/// field `t`. Frequent messages use short keys to keep frames tiny.
///
/// [BeejuMessage.decode] never throws: malformed, oversized or out-of-range
/// input yields `null`, so the host can drop it.
sealed class BeejuMessage {
  const BeejuMessage();

  String get type;
  Map<String, Object?> toJson();

  String encode() => jsonEncode(toJson());

  static BeejuMessage? decode(Object? raw) {
    if (raw is! String || raw.length > BeejuNet.maxFrameBytes) return null;
    final Object? obj;
    try {
      obj = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (obj is! Map<String, Object?>) return null;
    try {
      return _fromJson(obj);
    } on _Invalid {
      return null;
    }
  }

  static BeejuMessage? _fromJson(Map<String, Object?> j) {
    switch (j['t']) {
      // ---------------- controller -> host ----------------
      case JoinMsg.kType:
        return JoinMsg(
          version: _int(j['v']),
          token: _str(j['token'], 64),
          playerId: _str(j['pid'], 64),
          name: _str(j['name'], 24, fallback: 'Guardian'),
          caps: ControllerCaps.fromJson(j['caps']),
        );
      case MoveMsg.kType:
        return MoveMsg(
          seq: _int(j['q']),
          x: _unit(j['x']),
          y: _unit(j['y']),
          tilt: j['k'] == 1,
        );
      case ActionMsg.kType:
        final a = ControllerAction.tryParse(j['a']);
        if (a == null) throw const _Invalid();
        return ActionMsg(seq: _int(j['q']), action: a);
      case SortMsg.kType:
        final bin = WasteBin.tryParse(j['bin']);
        if (bin == null) throw const _Invalid();
        return SortMsg(seq: _int(j['q']), itemId: _int(j['id']), bin: bin);
      case ShakeMsg.kType:
        return ShakeMsg(seq: _int(j['q']), tapped: j['tap'] == true);
      case TiltMsg.kType:
        return TiltMsg(
          seq: _int(j['q']),
          pour: _num(j['p']).clamp(0.0, 1.0),
          roll: _num(j['r']).clamp(-3.2, 3.2),
          touch: j['h'] == 1,
        );
      case HoldMsg.kStart:
      case HoldMsg.kEnd:
        final target = HoldTarget.tryParse(j['w']);
        if (target == null) throw const _Invalid();
        return HoldMsg(
          seq: _int(j['q']),
          down: j['t'] == HoldMsg.kStart,
          target: target,
        );
      case CalibrateMsg.kType:
        return CalibrateMsg(seq: _int(j['q']));
      case PingMsg.kType:
        return PingMsg(id: _int(j['id']), sentAtMs: _int(j['ts']));

      // ---------------- host -> controller ----------------
      case ConnectedMsg.kType:
        return ConnectedMsg(
          version: _int(j['v']),
          playerId: _str(j['pid'], 64),
          slot: _int(j['slot']).clamp(0, BeejuNet.maxPlayers - 1),
          session: _str(j['s'], 64),
        );
      case ModeMsg.kType:
        final m = ControllerMode.tryParse(j['m']);
        if (m == null) throw const _Invalid();
        return ModeMsg(
          mode: m,
          prompt: _str(j['prompt'], 80, fallback: ''),
          itemId: j['id'] == null ? null : _int(j['id']),
          itemKind: WasteKind.tryParse(j['kind']),
        );
      case StateMsg.kType:
        return StateMsg(
          phase: _int(j['ph']),
          timeLeft: _num(j['tl']),
          score: _int(j['sc']),
          combo: _int(j['cb']),
          health: _num(j['hp']).clamp(0.0, 1.0),
          water: _num(j['w']).clamp(0.0, 1.0),
          restoration: _num(j['r']).clamp(0.0, 100.0),
          action: ActionKind.tryParse(j['a']),
          carry: Carry.tryParse(j['c']),
          charge: _num(j['ch']).clamp(0.0, 1.0),
          pouring: j['po'] == 1,
        );
      case HapticMsg.kType:
        final p = HapticPattern.tryParse(j['p']);
        if (p == null) throw const _Invalid();
        return HapticMsg(pattern: p, intensity: _num(j['i']).clamp(0.0, 1.0));
      case FeedbackMsg.kType:
        final k = FeedbackKind.tryParse(j['k']);
        if (k == null) throw const _Invalid();
        return FeedbackMsg(
          kind: k,
          text: _str(j['text'], 80, fallback: ''),
          bin: WasteBin.tryParse(j['bin']),
        );
      case PhaseMsg.kType:
        return PhaseMsg(index: _int(j['n']), title: _str(j['title'], 60));
      case VictoryMsg.kType:
        return VictoryMsg(
          score: _int(j['score']),
          rank: _str(j['rank'], 40),
          message: _str(j['msg'], 240, fallback: ''),
          phoneLine: _str(j['line'], 80, fallback: 'Will you save yours?'),
        );
      case GameOverMsg.kType:
        return const GameOverMsg();
      case PongMsg.kType:
        return PongMsg(id: _int(j['id']), sentAtMs: _int(j['ts']));
      case ErrorMsg.kType:
        return ErrorMsg(
          code: _str(j['code'], 32),
          message: _str(j['msg'], 120),
        );
    }
    return null;
  }
}

// ======================================================================
// Controller -> Host
// ======================================================================

class ControllerCaps {
  const ControllerCaps({
    this.tilt = false,
    this.haptics = HapticSupport.none,
    this.platform = 'unknown',
  });

  /// Device has usable motion sensors.
  final bool tilt;
  final HapticSupport haptics;

  /// `ios`, `android`, `web`, ...
  final String platform;

  Map<String, Object?> toJson() => {
    'tilt': tilt,
    'hap': haptics.name,
    'pf': platform,
  };

  static ControllerCaps fromJson(Object? j) {
    if (j is! Map) return const ControllerCaps();
    return ControllerCaps(
      tilt: j['tilt'] == true,
      haptics: HapticSupport.tryParse(j['hap']),
      platform: j['pf'] is String
          ? (j['pf'] as String).substring(
              0,
              (j['pf'] as String).length.clamp(0, 16),
            )
          : 'unknown',
    );
  }
}

enum HapticSupport {
  none,
  basic,
  android,
  coreHaptics;

  static HapticSupport tryParse(Object? s) {
    for (final h in values) {
      if (h.name == s) return h;
    }
    return HapticSupport.none;
  }
}

class JoinMsg extends BeejuMessage {
  const JoinMsg({
    this.version = BeejuNet.protocolVersion,
    required this.token,
    required this.playerId,
    this.name = 'Guardian',
    this.caps = const ControllerCaps(),
  });
  static const kType = 'join';
  final int version;
  final String token;

  /// Stable per-install id; lets a reconnecting phone resume its slot.
  final String playerId;
  final String name;
  final ControllerCaps caps;

  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'v': version,
    'token': token,
    'pid': playerId,
    'name': name,
    'caps': caps.toJson(),
  };
}

/// Movement vector in [-1, 1]² (x right, y down on screen). Sent at
/// [BeejuNet.moveHz] while input is active; a zero vector on release.
class MoveMsg extends BeejuMessage {
  const MoveMsg({
    required this.seq,
    required this.x,
    required this.y,
    this.tilt = false,
  });
  static const kType = 'mv';
  final int seq;
  final double x;
  final double y;

  /// True when produced by tilt steering rather than the joystick.
  final bool tilt;

  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'q': seq,
    'x': _round(x),
    'y': _round(y),
    if (tilt) 'k': 1,
  };
}

enum ControllerAction {
  /// The contextual action button.
  primary,

  /// Special power (root shield in the boss phase).
  power,

  /// Skip the cinematic / advance a screen.
  skip,

  /// Play again with the same player.
  replay,

  /// Reset for a new player.
  newPlayer;

  static ControllerAction? tryParse(Object? s) {
    for (final a in values) {
      if (a.name == s) return a;
    }
    return null;
  }
}

class ActionMsg extends BeejuMessage {
  const ActionMsg({required this.seq, required this.action});
  static const kType = 'act';
  final int seq;
  final ControllerAction action;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType, 'q': seq, 'a': action.name};
}

class SortMsg extends BeejuMessage {
  const SortMsg({required this.seq, required this.itemId, required this.bin});
  static const kType = 'sort';
  final int seq;
  final int itemId;
  final WasteBin bin;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'q': seq,
    'id': itemId,
    'bin': bin.name,
  };
}

/// A detected gentle shake (or the accessible tap alternative).
class ShakeMsg extends BeejuMessage {
  const ShakeMsg({required this.seq, this.tapped = false});
  static const kType = 'shake';
  final int seq;
  final bool tapped;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'q': seq,
    if (tapped) 'tap': true,
  };
}

/// Pour intent while in [ControllerMode.pour], sent at ~30 Hz.
/// [pour] is 0 (level) .. 1 (full flow). The host decides consumption.
class TiltMsg extends BeejuMessage {
  const TiltMsg({
    required this.seq,
    required this.pour,
    this.roll = 0,
    this.touch = false,
  });
  static const kType = 'tilt';
  final int seq;
  final double pour;

  /// Device roll in radians (for mirroring the backpack tilt).
  final double roll;

  /// True when produced by the touch-and-hold fallback.
  final bool touch;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'q': seq,
    'p': _round(pour),
    'r': _round(roll),
    if (touch) 'h': 1,
  };
}

enum HoldTarget {
  /// Opening: the golden seed.
  awaken,

  /// Final attack: the glowing heart.
  heart,

  /// Touch-and-hold pouring fallback.
  pour,

  /// Long-press repair of a tree guard.
  repair;

  static HoldTarget? tryParse(Object? s) {
    for (final h in values) {
      if (h.name == s) return h;
    }
    return null;
  }
}

class HoldMsg extends BeejuMessage {
  const HoldMsg({required this.seq, required this.down, required this.target});
  static const kStart = 'holdStart';
  static const kEnd = 'holdEnd';
  final int seq;
  final bool down;
  final HoldTarget target;
  @override
  String get type => down ? kStart : kEnd;
  @override
  Map<String, Object?> toJson() => {'t': type, 'q': seq, 'w': target.name};
}

class CalibrateMsg extends BeejuMessage {
  const CalibrateMsg({required this.seq});
  static const kType = 'calibrate';
  final int seq;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType, 'q': seq};
}

class PingMsg extends BeejuMessage {
  const PingMsg({required this.id, required this.sentAtMs});
  static const kType = 'ping';
  final int id;
  final int sentAtMs;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType, 'id': id, 'ts': sentAtMs};
}

// ======================================================================
// Host -> Controller
// ======================================================================

class ConnectedMsg extends BeejuMessage {
  const ConnectedMsg({
    this.version = BeejuNet.protocolVersion,
    required this.playerId,
    required this.slot,
    required this.session,
  });
  static const kType = 'connected';
  final int version;
  final String playerId;
  final int slot;
  final String session;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'v': version,
    'pid': playerId,
    'slot': slot,
    's': session,
  };
}

class ModeMsg extends BeejuMessage {
  const ModeMsg({
    required this.mode,
    this.prompt = '',
    this.itemId,
    this.itemKind,
  });
  static const kType = 'mode';
  final ControllerMode mode;

  /// Short on-phone prompt, e.g. "Tilt to pour".
  final String prompt;

  /// For [ControllerMode.sort]: the item in hand.
  final int? itemId;
  final WasteKind? itemKind;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'm': mode.name,
    if (prompt.isNotEmpty) 'prompt': prompt,
    if (itemId != null) 'id': itemId,
    if (itemKind != null) 'kind': itemKind!.name,
  };
}

/// Compact game state, sent when it changes (throttled to ~15 Hz).
class StateMsg extends BeejuMessage {
  const StateMsg({
    this.phase = 0,
    this.timeLeft = 0,
    this.score = 0,
    this.combo = 0,
    this.health = 1,
    this.water = 0,
    this.restoration = 0,
    this.action = ActionKind.none,
    this.carry = Carry.none,
    this.charge = 0,
    this.pouring = false,
  });
  static const kType = 'st';

  /// 0 = not playing, 1..4 = phases.
  final int phase;
  final double timeLeft;
  final int score;
  final int combo;

  /// Beeju's health 0..1.
  final double health;

  /// Coconut backpack water 0..1 (host authoritative).
  final double water;

  /// Environment restoration 0..100.
  final double restoration;
  final ActionKind action;
  final Carry carry;

  /// Final-attack charge 0..1.
  final double charge;

  /// Host is currently consuming water into a plant.
  final bool pouring;

  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'ph': phase,
    'tl': _round(timeLeft),
    'sc': score,
    'cb': combo,
    'hp': _round(health),
    'w': _round(water),
    'r': _round(restoration),
    'a': action.name,
    'c': carry.name,
    'ch': _round(charge),
    'po': pouring ? 1 : 0,
  };

  @override
  bool operator ==(Object other) =>
      other is StateMsg && other.encode() == encode();
  @override
  int get hashCode => encode().hashCode;
}

class HapticMsg extends BeejuMessage {
  const HapticMsg({required this.pattern, this.intensity = 1});
  static const kType = 'haptic';
  final HapticPattern pattern;
  final double intensity;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'p': pattern.name,
    'i': _round(intensity),
  };
}

enum FeedbackKind {
  correct,
  wrong,
  combo,
  planted,
  watered,
  grown,
  rescued,
  repaired,
  waterEmpty,
  hurt,
  info;

  static FeedbackKind? tryParse(Object? s) {
    for (final k in values) {
      if (k.name == s) return k;
    }
    return null;
  }
}

class FeedbackMsg extends BeejuMessage {
  const FeedbackMsg({required this.kind, this.text = '', this.bin});
  static const kType = 'fb';
  final FeedbackKind kind;
  final String text;

  /// For [FeedbackKind.wrong]: the correct destination, to highlight.
  final WasteBin? bin;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'k': kind.name,
    if (text.isNotEmpty) 'text': text,
    if (bin != null) 'bin': bin!.name,
  };
}

class PhaseMsg extends BeejuMessage {
  const PhaseMsg({required this.index, required this.title});
  static const kType = 'phase';
  final int index;
  final String title;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType, 'n': index, 'title': title};
}

class VictoryMsg extends BeejuMessage {
  const VictoryMsg({
    required this.score,
    required this.rank,
    this.message = '',
    this.phoneLine = 'Will you save yours?',
  });
  static const kType = 'victory';
  final int score;
  final String rank;
  final String message;
  final String phoneLine;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {
    't': kType,
    'score': score,
    'rank': rank,
    'msg': message,
    'line': phoneLine,
  };
}

class GameOverMsg extends BeejuMessage {
  const GameOverMsg();
  static const kType = 'gameOver';
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType};
}

class PongMsg extends BeejuMessage {
  const PongMsg({required this.id, required this.sentAtMs});
  static const kType = 'pong';
  final int id;
  final int sentAtMs;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType, 'id': id, 'ts': sentAtMs};
}

class ErrorMsg extends BeejuMessage {
  const ErrorMsg({required this.code, this.message = ''});
  static const kType = 'error';

  /// `bad_token`, `version`, `full`, ...
  final String code;
  final String message;
  @override
  String get type => kType;
  @override
  Map<String, Object?> toJson() => {'t': kType, 'code': code, 'msg': message};
}

// ======================================================================
// Validation helpers
// ======================================================================

class _Invalid implements Exception {
  const _Invalid();
}

int _int(Object? v) {
  if (v is int) return v;
  if (v is double && v.isFinite && v == v.roundToDouble()) return v.toInt();
  throw const _Invalid();
}

double _num(Object? v) {
  if (v is num && v.isFinite) return v.toDouble();
  throw const _Invalid();
}

double _unit(Object? v) => _num(v).clamp(-1.0, 1.0);

String _str(Object? v, int maxLen, {String? fallback}) {
  if (v is String) return v.length > maxLen ? v.substring(0, maxLen) : v;
  if (fallback != null) return fallback;
  throw const _Invalid();
}

double _round(double v) => (v * 1000).roundToDouble() / 1000;
