import 'package:beeju_shared/beeju_shared.dart';

/// Builds controller -> host input messages, stamping each one with a
/// strictly increasing sequence number. One composer lives for the whole app
/// run (it survives reconnects) so the host can always discard stale input.
class InputComposer {
  InputComposer({int start = 0}) : _seq = start;

  int _seq;

  /// The last sequence number handed out.
  int get lastSeq => _seq;

  int _next() => ++_seq;

  MoveMsg move(double x, double y, {bool tilt = false}) =>
      MoveMsg(seq: _next(), x: x, y: y, tilt: tilt);

  ActionMsg action(ControllerAction a) => ActionMsg(seq: _next(), action: a);

  SortMsg sort(int itemId, WasteBin bin) =>
      SortMsg(seq: _next(), itemId: itemId, bin: bin);

  ShakeMsg shake({bool tapped = false}) =>
      ShakeMsg(seq: _next(), tapped: tapped);

  TiltMsg tilt(double pour, {double roll = 0, bool touch = false}) => TiltMsg(
    seq: _next(),
    pour: pour.clamp(0.0, 1.0),
    roll: roll.clamp(-3.2, 3.2),
    touch: touch,
  );

  HoldMsg hold(HoldTarget target, {required bool down}) =>
      HoldMsg(seq: _next(), down: down, target: target);

  CalibrateMsg calibrate() => CalibrateMsg(seq: _next());
}
