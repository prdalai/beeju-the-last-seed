import 'dart:async';
import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../../input/tilt_math.dart';
import '../../settings.dart';
import '../clock.dart';
import '../painters/vessel_painter.dart';
import '../theme.dart';
import '../widgets/action_button.dart';
import '../widgets/common.dart';
import '../widgets/hud.dart';
import '../widgets/joystick.dart';
import '../widgets/settings_sheet.dart';

/// The in-play screen for [ControllerMode.move], [ControllerMode.plant] and
/// [ControllerMode.pour]. One widget for all three so the joystick and the
/// water vessel persist across mode switches.
class FieldScreen extends StatefulWidget {
  const FieldScreen({super.key});
  @override
  State<FieldScreen> createState() => _FieldScreenState();
}

class _FieldScreenState extends State<FieldScreen> {
  late AppServices svc;
  bool _init = false;

  final vessel = VesselInputs();
  final orb = SeedOrbState();
  final pourLevel = ValueNotifier<double>(0);

  bool _joyActive = false;
  bool _touchPour = false;
  double _neutralPourPitch = 40;
  Timer? _pourTimer;
  Timer? _burstTimer;
  ControllerMode _mode = ControllerMode.move;
  bool _calibrating = false;
  static bool _calibratedThisRun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    svc = AppServices.of(context);
    svc.session.mode.addListener(_onMode);
    svc.session.state.addListener(_onState);
    svc.motion.addListener(_onMotion);
    svc.motion.onShake = _onShake;
    svc.motion.calibrateRequest.addListener(_startCalibration);
    svc.settings.reducedStimulation.addListener(_onCalm);
    _onCalm();
    _onState();
    _onMode();
    _ready = true;
  }

  bool _ready = false;

  void _rebuild() {
    if (_ready && mounted) setState(() {});
  }

  @override
  void dispose() {
    svc.session.mode.removeListener(_onMode);
    svc.session.state.removeListener(_onState);
    svc.motion.removeListener(_onMotion);
    svc.motion.onShake = null;
    svc.motion.shakeEnabled = false;
    svc.motion.calibrateRequest.removeListener(_startCalibration);
    svc.settings.reducedStimulation.removeListener(_onCalm);
    _stopPour();
    _burstTimer?.cancel();
    svc.session.move.release();
    orb.dispose();
    pourLevel.dispose();
    super.dispose();
  }

  void _onCalm() {
    vessel.calm = svc.settings.reducedStimulation.value;
    orb.calm = vessel.calm;
  }

  // ------------------------------------------------------------------
  // Mode switching
  // ------------------------------------------------------------------

  void _onMode() {
    final m = svc.session.mode.value.mode;
    if (m != ControllerMode.move &&
        m != ControllerMode.plant &&
        m != ControllerMode.pour) {
      return; // the root is about to swap us out.
    }
    final prev = _mode;
    _mode = m;
    svc.motion.shakeEnabled = m == ControllerMode.plant;
    vessel.pourMode = m == ControllerMode.pour;
    _onState();
    if (m == ControllerMode.pour && prev != ControllerMode.pour) _startPour();
    if (m != ControllerMode.pour && prev == ControllerMode.pour) _stopPour();
    if (m == ControllerMode.plant) {
      orb
        ..glow = 0.8
        ..bpm = 60
        ..burst = 0;
    }
    if (m == ControllerMode.move &&
        !_calibratedThisRun &&
        svc.motion.available.value) {
      _calibratedThisRun = true;
      if (svc.settings.neutralPitch == null) {
        _startCalibration();
      } else {
        svc.session.sendCalibrate();
      }
    }
    _rebuild();
  }

  void _onState() {
    final st = svc.session.state.value;
    vessel
      ..water = st.water
      ..hostPouring = st.pouring
      ..visible = st.water > 0.001 || _mode == ControllerMode.pour;
  }

  // ------------------------------------------------------------------
  // Movement: joystick or tilt steering
  // ------------------------------------------------------------------

  void _onJoystick(Offset v) {
    if (_joyActive) {
      svc.session.move.set(v.dx, v.dy);
    }
  }

  void _onJoyActive(bool active) {
    _joyActive = active;
    svc.motion.suppressShake = active;
    if (!active) {
      if (_tiltSteering) {
        _onMotion();
      } else {
        svc.session.move.release();
      }
    }
  }

  bool get _tiltSteering =>
      svc.settings.controlStyle.value == ControlStyle.tilt &&
      svc.motion.available.value &&
      !_calibrating;

  void _onMotion() {
    final m = svc.motion;
    vessel
      ..gx = m.gx
      ..gy = m.gy
      ..gz = m.gz
      ..hasMotion = m.available.value;
    if (_tiltSteering && !_joyActive && _mode != ControllerMode.pour) {
      final v = TiltMath.steer(
        gx: m.gx,
        gy: m.gy,
        gz: m.gz,
        neutralPitch: svc.settings.neutralPitch ?? 40,
        neutralSide: svc.settings.neutralSide ?? 0,
      );
      if (v == Offset.zero) {
        if (svc.session.move.isActive) svc.session.move.release();
      } else {
        svc.session.move.set(v.dx, v.dy, tilt: true);
      }
    }
  }

  // ------------------------------------------------------------------
  // Plant: shake or tap
  // ------------------------------------------------------------------

  void _onShake() => _plant(tapped: false);

  void _plant({required bool tapped}) {
    if (_mode != ControllerMode.plant) return;
    svc.session.sendShake(tapped: tapped);
    svc.haptics.play(HapticPattern.plant);
    _burstTimer?.cancel();
    final start = DateTime.now();
    _burstTimer = Timer.periodic(const Duration(milliseconds: 16), (t) {
      final v = DateTime.now().difference(start).inMilliseconds / 900;
      orb
        ..burst = v.clamp(0.0, 1.0)
        ..glow = 1
        ..crack = v.clamp(0.0, 1.0)
        ..changed();
      if (v >= 1) {
        t.cancel();
        orb
          ..burst = 0
          ..crack = 0
          ..changed();
      }
    });
  }

  // ------------------------------------------------------------------
  // Pour: tilt (or hold) -> TiltMsg at 30 Hz
  // ------------------------------------------------------------------

  void _startPour() {
    final m = svc.motion;
    final calibrated = svc.settings.neutralPitch ?? 40;
    if (m.available.value) {
      final now = m.pitch;
      // If the player is already tipping forward, trust the calibration.
      _neutralPourPitch = (calibrated - now) > 15
          ? calibrated
          : now.clamp(10.0, 85.0).toDouble();
    } else {
      _neutralPourPitch = calibrated;
    }
    _pourTimer?.cancel();
    _pourTimer = Timer.periodic(
      const Duration(milliseconds: 33),
      (_) => _pourTick(),
    );
  }

  void _pourTick() {
    final m = svc.motion;
    double pour;
    double roll = 0;
    if (_touchPour) {
      pour = 1;
    } else if (m.available.value) {
      pour = TiltMath.pourAmount(
        neutralPitch: _neutralPourPitch,
        pitch: m.pitch,
        side: m.side - (svc.settings.neutralSide ?? 0),
      );
      roll = TiltMath.screenGravityAngle(m.gx, m.gy);
    } else {
      pour = 0;
    }
    final water = svc.session.state.value.water;
    vessel.localPour = water > 0.001 ? pour : 0;
    pourLevel.value = pour;
    svc.session.sendTilt(pour, roll: roll, touch: _touchPour);
    if (pour > 0.05 && water > 0.001) {
      svc.haptics.play(HapticPattern.waterFlow, 0.35 + 0.5 * pour);
    }
  }

  void _stopPour() {
    _pourTimer?.cancel();
    _pourTimer = null;
    if (_touchPour) {
      _touchPour = false;
      svc.session.hold(HoldTarget.pour, down: false);
    }
    vessel.localPour = 0;
    pourLevel.value = 0;
    svc.session.sendTilt(0);
  }

  void _holdPour(bool down) {
    if (down == _touchPour) return;
    _touchPour = down;
    svc.session.hold(HoldTarget.pour, down: down);
    if (!down) svc.session.sendTilt(0, touch: true);
  }

  // ------------------------------------------------------------------
  // Calibration
  // ------------------------------------------------------------------

  void _startCalibration() {
    if (!svc.motion.available.value || !mounted) return;
    svc.session.move.release();
    _calibrating = true;
    _rebuild();
  }

  void _endCalibration(double pitch, double side) {
    svc.settings.saveCalibration(pitch, side);
    svc.session.sendCalibrate();
    svc.haptics.play(HapticPattern.correct, 0.6);
    _calibrating = false;
    _rebuild();
  }

  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final h = mq.size.height;
    final joyH = h * 0.45;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ForestBackground(),
        IgnorePointer(
          child: CustomPaint(
            painter: VesselPainter(ClockScope.of(context), vessel),
          ),
        ),
        // Joystick zone: lower ~45%.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: joyH,
          child: FloatingJoystick(
            onChanged: _onJoystick,
            onActive: _onJoyActive,
            enabled: !_calibrating,
          ),
        ),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: HudStrip(onSettings: () => showSettingsSheet(context)),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: joyH - mq.padding.bottom),
                  child: _centre(),
                ),
              ),
            ],
          ),
        ),
        // Action + power buttons, bottom-right (opposite the thumb zone).
        Positioned(
          right: 14,
          bottom: 22 + mq.padding.bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ValueListenableBuilder<int>(
                valueListenable: svc.session.phase,
                builder: (context, phase, _) => phase == 4
                    ? const Padding(
                        padding: EdgeInsets.only(bottom: 12, right: 24),
                        child: PowerButton(),
                      )
                    : const SizedBox.shrink(),
              ),
              const ActionButton(),
            ],
          ),
        ),
        Positioned(
          top: mq.padding.top + 70,
          left: 20,
          right: 20,
          child: const Center(child: PhaseBanner()),
        ),
        Positioned(
          top: h * 0.47,
          left: 20,
          right: 20,
          child: const Center(child: FeedbackToast()),
        ),
        Positioned(
          left: 14,
          bottom: 6 + mq.padding.bottom,
          child: const DiagnosticsCorner(),
        ),
        if (_calibrating)
          Positioned.fill(child: CalibrationOverlay(onDone: _endCalibration)),
      ],
    );
  }

  Widget _centre() {
    final prompt = svc.session.mode.value.prompt;
    final child = switch (_mode) {
      ControllerMode.plant => _plantCentre(prompt),
      ControllerMode.pour => _pourCentre(prompt),
      _ => _moveCentre(prompt),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(a),
          child: c,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(_mode), child: child),
    );
  }

  Widget _moveCentre(String prompt) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ValueListenableBuilder<Carry>(
          valueListenable: svc.session.carry,
          builder: (context, carry, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (carry == Carry.seed)
                SeedOrb(orb: orb, size: 46)
              else
                BeejuView(
                  scale: 1.1,
                  state: carry == Carry.waste ? BeejuState.carry : null,
                ),
              const SizedBox(height: 8),
              PromptText(
                prompt.isNotEmpty
                    ? prompt
                    : switch (carry) {
                        Carry.seed => 'Carry the seed to the soil',
                        Carry.waste => 'Find the bins',
                        Carry.none => 'Move with your thumb',
                      },
                style: BeejuText.body,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _plantCentre(String prompt) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: FittedBox(child: SeedOrb(orb: orb, size: 110)),
        ),
        PromptText(prompt.isNotEmpty ? prompt : 'Shake gently to plant'),
        const SizedBox(height: 14),
        OrganicButton(
          label: 'TAP TO PLANT',
          width: 220,
          height: 58,
          seed: 1.1,
          glyph: ActionKind.takeSeed,
          onTap: () => _plant(tapped: true),
        ),
      ],
    );
  }

  Widget _pourCentre(String prompt) {
    return ValueListenableBuilder<bool>(
      valueListenable: svc.session.hasWater,
      builder: (context, hasWater, _) {
        if (!hasWater) {
          return const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PromptText('The vessel is empty'),
              SizedBox(height: 8),
              PromptText('Fill it at the well', style: BeejuText.body),
            ],
          );
        }
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: 96,
              child: CustomPaint(
                painter: _PourMeter(pourLevel, ClockScope.of(context)),
              ),
            ),
            const SizedBox(height: 10),
            PromptText(prompt.isNotEmpty ? prompt : 'Tilt to pour'),
            const SizedBox(height: 4),
            const PromptText(
              'Tip the top of your phone forward',
              style: BeejuText.small,
            ),
            const SizedBox(height: 14),
            OrganicButton(
              label: 'HOLD TO POUR',
              width: 220,
              height: 58,
              seed: 2.4,
              color: BeejuPalette.waterBlue,
              glyph: ActionKind.fillWater,
              onPressStart: () => _holdPour(true),
              onPressEnd: () => _holdPour(false),
            ),
          ],
        );
      },
    );
  }
}

/// Arc meter showing the current pour intensity.
class _PourMeter extends CustomPainter {
  _PourMeter(this.level, this.clock)
    : super(repaint: Listenable.merge([level, clock]));
  final ValueNotifier<double> level;
  final FrameClock clock;
  double _shown = 0;

  @override
  void paint(Canvas canvas, Size size) {
    _shown += (level.value - _shown) * 0.25;
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x33FFF5DA);
    const start = math.pi * 0.75, sweep = math.pi * 1.5;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      start,
      sweep,
      false,
      bg,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      start,
      sweep * _shown,
      false,
      bg..color = BeejuPalette.waterBlue,
    );
    // Drop that tips with the pour amount.
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(_shown * 0.9 + math.sin(clock.t * 2) * 0.05);
    final drop = Path()
      ..moveTo(0, -r * 0.5)
      ..quadraticBezierTo(r * 0.45, 0, 0, r * 0.4)
      ..quadraticBezierTo(-r * 0.45, 0, 0, -r * 0.5);
    canvas.drawPath(
      drop,
      Paint()
        ..color = BeejuPalette.waterBlue.withValues(alpha: 0.6 + 0.4 * _shown),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PourMeter old) => old.level != level;
}

/// 1-second neutral-orientation capture.
class CalibrationOverlay extends StatefulWidget {
  const CalibrationOverlay({super.key, required this.onDone});
  final void Function(double pitch, double side) onDone;
  @override
  State<CalibrationOverlay> createState() => _CalibrationOverlayState();
}

class _CalibrationOverlayState extends State<CalibrationOverlay>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  double _sumPitch = 0, _sumSide = 0;
  int _n = 0;
  late final AppServices svc = AppServices.of(context);

  @override
  void initState() {
    super.initState();
    // 0.6 s to settle, then 1 s of capture.
    _c.addListener(_sample);
    _c.forward().whenComplete(() {
      if (!mounted) return;
      final pitch = _n > 0 ? _sumPitch / _n : svc.motion.pitch;
      final side = _n > 0 ? _sumSide / _n : svc.motion.side;
      widget.onDone(pitch, side);
    });
  }

  void _sample() {
    if (_c.value < 0.375) return;
    _sumPitch += svc.motion.pitch;
    _sumSide += svc.motion.side;
    _n++;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xD9102C24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 140,
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) =>
                    CustomPaint(painter: _CalRing(_c.value)),
              ),
            ),
            const SizedBox(height: 24),
            const PromptText('Hold your phone comfortably'),
            const SizedBox(height: 8),
            const PromptText(
              'Finding your neutral grip',
              style: BeejuText.body,
            ),
          ],
        ),
      ),
    );
  }
}

class _CalRing extends CustomPainter {
  _CalRing(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 8;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x33FFF5DA);
    canvas.drawCircle(c, r, p);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.pi * 2 * v,
      false,
      p..color = BeejuPalette.goldenLife,
    );
    canvas.drawCircle(c, 10 + 6 * v, Paint()..color = BeejuPalette.goldenLife);
  }

  @override
  bool shouldRepaint(_CalRing old) => old.v != v;
}
