import 'dart:async';

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../haptics/haptic_director.dart';
import '../input/move_sender.dart';
import '../settings.dart';
import 'backoff.dart';
import 'input_composer.dart';

enum LinkStatus { idle, connecting, connected, reconnecting, failed }

/// Live network diagnostics.
class NetStats extends ChangeNotifier {
  double rttMs = -1;
  int outPerSec = 0;
  int inPerSec = 0;
  int _out = 0, _in = 0;

  void _rtt(double rtt) {
    rttMs = rttMs < 0 ? rtt : rttMs * 0.7 + rtt * 0.3;
    notifyListeners();
  }

  void _roll() {
    outPerSec = _out;
    inPerSec = _in;
    _out = 0;
    _in = 0;
    notifyListeners();
  }
}

/// The phone's link to the BEEJU host: connection lifecycle (join, ping,
/// liveness, reconnect with backoff, same playerId), host-driven state as
/// [ValueNotifier]s, and typed input senders that stamp a monotonic seq.
class ControllerSession {
  ControllerSession({
    required this.settings,
    required this.haptics,
    this.platformName = 'unknown',
    this.hasTilt = false,
  }) {
    move = MoveSender((x, y, tilt) => _send(composer.move(x, y, tilt: tilt)));
  }

  final ControllerSettings settings;
  final HapticDirector haptics;
  final String platformName;

  /// Whether motion sensors are usable (reported in the join caps).
  bool hasTilt;

  final composer = InputComposer();
  late final MoveSender move;
  final backoff = Backoff();
  final stats = NetStats();

  // ---- host-driven state (listen; never rebuild per packet) ----
  final status = ValueNotifier<LinkStatus>(LinkStatus.idle);
  final error = ValueNotifier<String?>(null);
  final mode = ValueNotifier<ModeMsg>(
    const ModeMsg(mode: ControllerMode.lobby),
  );
  final state = ValueNotifier<StateMsg>(const StateMsg());
  final action = ValueNotifier<ActionKind>(ActionKind.none);
  final phase = ValueNotifier<int>(0);
  final hasWater = ValueNotifier<bool>(false);
  final carry = ValueNotifier<Carry>(Carry.none);
  final victory = ValueNotifier<VictoryMsg?>(null);
  final phaseTitle = ValueNotifier<PhaseMsg?>(null);
  final _feedback = StreamController<FeedbackMsg>.broadcast();
  Stream<FeedbackMsg> get feedback => _feedback.stream;

  PairingInfo? target;
  int slot = 0;

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _sub;
  Timer? _retryTimer, _joinTimer, _pingTimer, _statsTimer;
  int _gen = 0;
  bool _joined = false;
  bool _joinedOnce = false;
  bool _userClosed = true;
  int _initialFailures = 0;
  int _pingId = 0;
  int _lastRxMs = 0;
  final _activeHolds = <HoldTarget>{};
  final _clock = Stopwatch()..start();

  bool get isConnected => status.value == LinkStatus.connected;

  // ===================================================================
  // Lifecycle
  // ===================================================================

  Future<void> connect(PairingInfo info) async {
    target = info;
    _userClosed = false;
    _joinedOnce = false;
    _initialFailures = 0;
    backoff.reset();
    error.value = null;
    status.value = LinkStatus.connecting;
    _statsTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => stats._roll(),
    );
    await _open();
  }

  /// User-initiated leave: stop retrying.
  void disconnect() {
    releaseAll();
    _userClosed = true;
    _gen++;
    _teardown();
    status.value = LinkStatus.idle;
  }

  /// App resumed: reconnect immediately if the link died while away.
  void resume() {
    if (_userClosed || target == null) return;
    if (status.value == LinkStatus.reconnecting ||
        status.value == LinkStatus.connecting) {
      _retryTimer?.cancel();
      backoff.reset();
      _open();
    }
  }

  Future<void> _open() async {
    final info = target;
    if (info == null) return;
    final gen = ++_gen;
    _teardown();
    WebSocketChannel ch;
    try {
      ch = WebSocketChannel.connect(info.webSocketUri);
      await ch.ready.timeout(const Duration(seconds: 4));
    } catch (_) {
      if (gen == _gen) _linkFailed('Could not reach the big screen');
      return;
    }
    if (gen != _gen) {
      ch.sink.close();
      return;
    }
    _channel = ch;
    _lastRxMs = _ms;
    _sub = ch.stream.listen(
      _onData,
      onDone: () => _onClosed(gen),
      onError: (Object _) => _onClosed(gen),
      cancelOnError: true,
    );
    _sendRaw(
      JoinMsg(
        token: info.code,
        playerId: settings.playerId,
        name: 'Guardian',
        caps: ControllerCaps(
          tilt: hasTilt,
          haptics: haptics.support,
          platform: platformName,
        ),
      ),
    );
    _joinTimer = Timer(const Duration(seconds: 4), () {
      if (gen == _gen && !_joined) _linkFailed('No answer from the big screen');
    });
  }

  void _teardown() {
    _joined = false;
    _joinTimer?.cancel();
    _pingTimer?.cancel();
    _retryTimer?.cancel();
    _sub?.cancel();
    _sub = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        ch.sink.close();
      } catch (_) {}
    }
  }

  void _onClosed(int gen) {
    if (gen != _gen) return;
    _linkFailed('Connection lost');
  }

  void _linkFailed(String why, {bool fatal = false}) {
    _gen++;
    _teardown();
    // Movement can no longer reach the host; keep local state neutral.
    move.dispose();
    move.set(0, 0);
    if (_userClosed) return;
    if (fatal) {
      error.value = why;
      status.value = LinkStatus.failed;
      _userClosed = true;
      return;
    }
    if (!_joinedOnce) {
      _initialFailures++;
      // Generous: on iOS the first attempts can fail while the Local
      // Network permission prompt is still on screen.
      if (_initialFailures >= 7) {
        error.value = why;
        status.value = LinkStatus.failed;
        _userClosed = true;
        return;
      }
      status.value = LinkStatus.connecting;
    } else {
      status.value = LinkStatus.reconnecting;
    }
    _retryTimer = Timer(backoff.next(), _open);
  }

  // ===================================================================
  // Incoming
  // ===================================================================

  void _onData(Object? raw) {
    _lastRxMs = _ms;
    stats._in++;
    final msg = BeejuMessage.decode(raw);
    if (msg == null) return;
    switch (msg) {
      case ConnectedMsg():
        _onJoined(msg);
      case ErrorMsg():
        _onError(msg);
      case ModeMsg():
        _onMode(msg);
      case StateMsg():
        state.value = msg;
        action.value = msg.action;
        phase.value = msg.phase;
        hasWater.value = msg.water > 0.001;
        carry.value = msg.carry;
      case HapticMsg():
        haptics.play(msg.pattern, msg.intensity);
      case FeedbackMsg():
        _feedback.add(msg);
      case PhaseMsg():
        phaseTitle.value = msg;
      case VictoryMsg():
        victory.value = msg;
      case GameOverMsg():
        mode.value = const ModeMsg(mode: ControllerMode.gameOver);
      case PongMsg():
        final rtt = (_ms - msg.sentAtMs).toDouble();
        if (rtt >= 0 && rtt < 10000) stats._rtt(rtt);
      default:
        break; // controller->host types are ignored.
    }
  }

  void _onJoined(ConnectedMsg m) {
    _joined = true;
    _joinedOnce = true;
    _joinTimer?.cancel();
    backoff.reset();
    slot = m.slot;
    error.value = null;
    final t = target;
    if (t != null) settings.savePairing(t);
    status.value = LinkStatus.connected;
    // Never resume with stale movement.
    _send(composer.move(0, 0));
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(BeejuNet.pingInterval, (_) => _tickPing());
  }

  void _tickPing() {
    if (_ms - _lastRxMs > BeejuNet.clientTimeout.inMilliseconds) {
      _linkFailed('The big screen went quiet');
      return;
    }
    _sendRaw(PingMsg(id: ++_pingId, sentAtMs: _ms));
  }

  void _onError(ErrorMsg e) {
    final text = switch (e.code) {
      'bad_token' =>
        'That code has changed. Scan the code on the big screen again.',
      'version' => 'This controller needs an update to match the game.',
      'full' => 'All four guardian spots are taken.',
      _ =>
        e.message.isNotEmpty
            ? e.message
            : 'The big screen said no (${e.code}).',
    };
    _linkFailed(text, fatal: true);
  }

  void _onMode(ModeMsg m) {
    final prev = mode.value.mode;
    mode.value = m;
    if (prev != m.mode) {
      // Leaving a hold-driven screen: make sure the host sees the hold end.
      for (final h in _activeHolds.toList()) {
        final keep =
            (h == HoldTarget.awaken && m.mode == ControllerMode.awaken) ||
            (h == HoldTarget.heart && m.mode == ControllerMode.charge) ||
            (h == HoldTarget.pour && m.mode == ControllerMode.pour) ||
            (h == HoldTarget.repair && m.mode == ControllerMode.move);
        if (!keep) hold(h, down: false);
      }
      if (m.mode == ControllerMode.lobby || m.mode == ControllerMode.awaken) {
        victory.value = null;
      }
    }
  }

  // ===================================================================
  // Outgoing
  // ===================================================================

  int get _ms => _clock.elapsedMilliseconds;

  void _sendRaw(BeejuMessage m) {
    final ch = _channel;
    if (ch == null) return;
    try {
      ch.sink.add(m.encode());
      stats._out++;
    } catch (_) {}
  }

  /// Input messages are only meaningful once joined.
  void _send(BeejuMessage m) {
    if (_joined) _sendRaw(m);
  }

  void sendAction(ControllerAction a) => _send(composer.action(a));
  void sendSort(int itemId, WasteBin bin) => _send(composer.sort(itemId, bin));
  void sendShake({bool tapped = false}) =>
      _send(composer.shake(tapped: tapped));
  void sendTilt(double pour, {double roll = 0, bool touch = false}) =>
      _send(composer.tilt(pour, roll: roll, touch: touch));
  void sendCalibrate() => _send(composer.calibrate());

  void hold(HoldTarget target, {required bool down}) {
    if (down) {
      _activeHolds.add(target);
    } else if (!_activeHolds.remove(target)) {
      return; // no matching start: nothing to end.
    }
    _send(composer.hold(target, down: down));
  }

  bool isHolding(HoldTarget t) => _activeHolds.contains(t);

  /// App backgrounded / screen torn down: neutral input everywhere.
  void releaseAll() {
    move.release();
    for (final h in _activeHolds.toList()) {
      hold(h, down: false);
    }
    if (mode.value.mode == ControllerMode.pour) sendTilt(0);
    haptics.stop();
  }

  void dispose() {
    disconnect();
    _statsTimer?.cancel();
    _feedback.close();
  }
}
