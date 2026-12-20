import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../../net/controller_session.dart';
import '../clock.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hud.dart';
import '../widgets/settings_sheet.dart';

/// Shared frame for the quieter full-screen states: background, gear,
/// diagnostics corner.
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({
    super.key,
    required this.child,
    this.gear = true,
    this.tint,
  });
  final Widget child;
  final bool gear;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ForestBackground(tint: tint),
        SafeArea(child: child),
        if (gear)
          Positioned(
            top: mq.padding.top + 4,
            right: 8,
            child: GearButton(onTap: () => showSettingsSheet(context)),
          ),
        Positioned(
          left: 14,
          bottom: 6 + mq.padding.bottom,
          child: const DiagnosticsCorner(),
        ),
      ],
    );
  }
}

// =====================================================================
// Lobby
// =====================================================================

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context).session;
    final prompt = s.mode.value.prompt;
    return ScreenFrame(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const BeejuView(
            scale: 2.0,
            state: BeejuState.wave,
            repeatSeconds: 4.5,
          ),
          const SizedBox(height: 18),
          PromptText(prompt.isNotEmpty ? prompt : 'Look at the big screen'),
          const SizedBox(height: 10),
          Text(
            'Connected as Guardian ${s.slot + 1}',
            style: BeejuText.small.copyWith(color: BeejuPalette.leafGreen),
          ),
        ],
      ),
    );
  }
}

// =====================================================================
// Awaken: hold the seed to give life
// =====================================================================

class AwakenScreen extends StatefulWidget {
  const AwakenScreen({super.key});
  @override
  State<AwakenScreen> createState() => _AwakenScreenState();
}

class _AwakenScreenState extends State<AwakenScreen> {
  final orb = SeedOrbState()
    ..glow = 0.35
    ..bpm = 42;
  final holding = ValueNotifier<bool>(false);
  late AppServices svc;
  FrameClock? _clock;
  double _charge = 0; // local 0..1 build-up while held
  double _beatPhase = 0;
  double _lastT = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    svc = AppServices.of(context);
    if (_clock == null) {
      _clock = ClockScope.of(context)..addListener(_tick);
      orb.calm = svc.settings.reducedStimulation.value;
    }
  }

  @override
  void dispose() {
    _clock?.removeListener(_tick);
    if (holding.value) svc.session.hold(HoldTarget.awaken, down: false);
    orb.dispose();
    holding.dispose();
    super.dispose();
  }

  void _tick() {
    final t = _clock!.t;
    final dt = _lastT < 0 ? 0.0 : (t - _lastT).clamp(0.0, 0.1);
    _lastT = t;
    final target = holding.value ? 1.0 : 0.0;
    _charge += (target - _charge) * dt * (holding.value ? 0.45 : 1.5);
    orb
      ..glow = 0.35 + 0.65 * _charge
      ..bpm = 42 + 100 * _charge
      ..crack = (_charge - 0.6).clamp(0.0, 0.4) * 2.5
      ..changed();
    if (holding.value) {
      _beatPhase += dt * orb.bpm / 60;
      if (_beatPhase >= 1) {
        _beatPhase -= 1;
        svc.haptics.play(HapticPattern.heartbeat, 0.45 + 0.55 * _charge);
      }
    }
  }

  void _down() {
    if (holding.value) return;
    holding.value = true;
    _beatPhase = 0.9; // first beat right away
    svc.session.hold(HoldTarget.awaken, down: true);
  }

  void _up() {
    if (!holding.value) return;
    holding.value = false;
    svc.session.hold(HoldTarget.awaken, down: false);
  }

  @override
  Widget build(BuildContext context) {
    final prompt = svc.session.mode.value.prompt;
    return ScreenFrame(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _down(),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: Column(
          children: [
            const SizedBox(height: 60),
            const PromptText('Beeju is sleeping', style: BeejuText.body),
            Expanded(
              child: Center(
                child: FittedBox(child: SeedOrb(orb: orb, size: 170)),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: holding,
              builder: (context, held, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: PromptText(
                  held
                      ? 'Keep holding... feel the heartbeat'
                      : (prompt.isNotEmpty ? prompt : 'Hold to give life'),
                  key: ValueKey(held),
                ),
              ),
            ),
            const SizedBox(height: 70),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Charge: hold the heart, then release
// =====================================================================

class ChargeScreen extends StatefulWidget {
  const ChargeScreen({super.key});
  @override
  State<ChargeScreen> createState() => _ChargeScreenState();
}

class _ChargeScreenState extends State<ChargeScreen> {
  final orb = SeedOrbState()
    ..glow = 0.4
    ..bpm = 60;
  final holding = ValueNotifier<bool>(false);
  final full = ValueNotifier<bool>(false);
  late AppServices svc;
  bool _init = false;
  double _pulseAcc = 0;
  int _lastMs = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    svc = AppServices.of(context);
    orb.calm = svc.settings.reducedStimulation.value;
    svc.session.state.addListener(_onState);
    _onState();
  }

  @override
  void dispose() {
    svc.session.state.removeListener(_onState);
    if (holding.value) svc.session.hold(HoldTarget.heart, down: false);
    orb.dispose();
    holding.dispose();
    full.dispose();
    super.dispose();
  }

  void _onState() {
    final c = svc.session.state.value.charge;
    orb
      ..glow = 0.4 + 0.6 * c
      ..bpm = 60 + 110 * c
      ..changed();
    full.value = c >= 0.999;
    if (full.value && holding.value) {
      final now = DateTime.now().millisecondsSinceEpoch;
      _pulseAcc += _lastMs == 0 ? 0 : (now - _lastMs);
      _lastMs = now;
      if (_pulseAcc >= 450) {
        _pulseAcc = 0;
        svc.haptics.play(HapticPattern.charging, 1);
      }
    }
  }

  void _down() {
    if (holding.value) return;
    holding.value = true;
    _lastMs = 0;
    _pulseAcc = 450;
    svc.session.hold(HoldTarget.heart, down: true);
  }

  void _up() {
    if (!holding.value) return;
    holding.value = false;
    svc.session.hold(HoldTarget.heart, down: false);
    if (full.value) {
      svc.haptics.play(HapticPattern.special);
      final start = DateTime.now();
      void step() {
        final v = DateTime.now().difference(start).inMilliseconds / 900;
        orb
          ..burst = v.clamp(0.0, 1.0)
          ..changed();
        if (v < 1 && mounted) {
          Future<void>.delayed(const Duration(milliseconds: 16), step);
        } else {
          orb
            ..burst = 0
            ..changed();
        }
      }

      step();
    }
  }

  @override
  Widget build(BuildContext context) {
    final prompt = svc.session.mode.value.prompt;
    return ScreenFrame(
      tint: const Color(0x14FFC845),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _down(),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: Column(
          children: [
            const SizedBox(height: 60),
            Expanded(
              child: Center(
                child: FittedBox(
                  child: SeedOrb(orb: orb, size: 200, heart: true),
                ),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: full,
              builder: (context, isFull, _) => ValueListenableBuilder<bool>(
                valueListenable: holding,
                builder: (context, held, _) {
                  final text = isFull && held
                      ? 'Release!'
                      : held
                      ? 'Gathering light...'
                      : (prompt.isNotEmpty ? prompt : 'Hold the heart');
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: PromptText(
                      text,
                      key: ValueKey(text),
                      style: isFull && held
                          ? BeejuText.title.copyWith(
                              color: BeejuPalette.goldenLife,
                            )
                          : BeejuText.prompt,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 70),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Seed gift: the living seed arrives on the phone
// =====================================================================

class SeedGiftScreen extends StatefulWidget {
  const SeedGiftScreen({super.key});
  @override
  State<SeedGiftScreen> createState() => _SeedGiftScreenState();
}

class _SeedGiftScreenState extends State<SeedGiftScreen>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6500),
  );
  final orb = SeedOrbState()
    ..glow = 1
    ..bpm = 46;
  late AppServices svc;
  bool _init = false;
  int _beats = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    svc = AppServices.of(context);
    orb.calm = svc.settings.reducedStimulation.value;
    _c.addListener(_onTick);
    _c.forward();
  }

  void _onTick() {
    // Three soft heartbeats once the seed has landed.
    const beatsAt = [0.3, 0.42, 0.54];
    if (_beats < beatsAt.length && _c.value >= beatsAt[_beats]) {
      _beats++;
      svc.haptics.play(HapticPattern.heartbeat, 0.55);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    orb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = svc.session.mode.value.prompt;
    final line = m.isNotEmpty
        ? m
        : (svc.session.victory.value?.phoneLine ?? 'Will you save yours?');
    return ScreenFrame(
      gear: false,
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final v = _c.value;
            final fly = Curves.easeOutBack.transform(
              (v / 0.25).clamp(0.0, 1.0),
            );
            final y = -box.maxHeight * 0.55 * (1 - fly);
            final sway = math.sin(v * 30) * 18 * (1 - fly);
            final o1 = ((v - 0.4) / 0.12).clamp(0.0, 1.0);
            final o2 = ((v - 0.62) / 0.15).clamp(0.0, 1.0);
            return Stack(
              children: [
                Align(
                  alignment: const Alignment(0, -0.15),
                  child: Transform.translate(
                    offset: Offset(sway, y),
                    child: SeedOrb(orb: orb, size: 120),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, 0.62),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: o1,
                          child: const PromptText(
                            'You saved my world.',
                            style: BeejuText.prompt,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Opacity(
                          opacity: o2,
                          child: PromptText(
                            line,
                            style: BeejuText.headline.copyWith(
                              color: BeejuPalette.goldenLife,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// =====================================================================
// Report / game over / paused / reconnecting
// =====================================================================

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context).session;
    return ScreenFrame(
      child: ValueListenableBuilder<VictoryMsg?>(
        valueListenable: s.victory,
        builder: (context, v, _) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const BeejuView(
              scale: 1.6,
              state: BeejuState.celebrate,
              repeatSeconds: 3.5,
            ),
            const SizedBox(height: 10),
            Text(
              'GUARDIAN REPORT',
              style: BeejuText.small.copyWith(
                letterSpacing: 4,
                color: BeejuPalette.goldenLife,
              ),
            ),
            const SizedBox(height: 8),
            if (v != null) ...[
              Text(
                '${v.score}',
                style: BeejuText.title.copyWith(
                  fontSize: 64,
                  color: BeejuPalette.goldenLife,
                ),
              ),
              const SizedBox(height: 4),
              PromptText(v.rank, style: BeejuText.headline),
            ] else
              const PromptText('Look at the big screen'),
            const SizedBox(height: 34),
            OrganicButton(
              label: 'PLAY AGAIN',
              onTap: () => s.sendAction(ControllerAction.replay),
            ),
            const SizedBox(height: 16),
            OrganicButton(
              label: 'NEW PLAYER',
              color: BeejuPalette.mint,
              seed: 3,
              onTap: () => s.sendAction(ControllerAction.newPlayer),
            ),
          ],
        ),
      ),
    );
  }
}

class GameOverScreen extends StatelessWidget {
  const GameOverScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context).session;
    final prompt = s.mode.value.prompt;
    return ScreenFrame(
      tint: const Color(0x22653E78),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const BeejuView(scale: 1.8, state: BeejuState.curl, health: 0.2),
          const SizedBox(height: 18),
          PromptText(
            prompt.isNotEmpty ? prompt : 'Beeju curled back into a seed',
          ),
          const SizedBox(height: 8),
          const PromptText('The city still needs you', style: BeejuText.body),
          const SizedBox(height: 34),
          OrganicButton(
            label: 'TRY AGAIN',
            onTap: () => s.sendAction(ControllerAction.replay),
          ),
        ],
      ),
    );
  }
}

class _PulsingSeed extends StatefulWidget {
  const _PulsingSeed();
  @override
  State<_PulsingSeed> createState() => _PulsingSeedState();
}

class _PulsingSeedState extends State<_PulsingSeed> {
  final orb = SeedOrbState()
    ..glow = 0.5
    ..bpm = 50;
  @override
  void dispose() {
    orb.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SeedOrb(orb: orb, size: 90);
}

class PausedScreen extends StatelessWidget {
  const PausedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final prompt = AppServices.of(context).session.mode.value.prompt;
    return ScreenFrame(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const _PulsingSeed(),
          const SizedBox(height: 16),
          const PromptText('Paused', style: BeejuText.headline),
          const SizedBox(height: 8),
          PromptText(
            prompt.isNotEmpty ? prompt : 'Look at the big screen',
            style: BeejuText.body,
          ),
        ],
      ),
    );
  }
}

class ReconnectingScreen extends StatelessWidget {
  const ReconnectingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context).session;
    return ScreenFrame(
      gear: false,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const _PulsingSeed(),
          const SizedBox(height: 16),
          ValueListenableBuilder<LinkStatus>(
            valueListenable: s.status,
            builder: (context, st, _) => PromptText(
              st == LinkStatus.connecting ? 'Connecting...' : 'Reconnecting...',
              style: BeejuText.headline,
            ),
          ),
          const SizedBox(height: 8),
          PromptText(
            'Looking for the big screen at ${s.target?.host ?? ''}',
            style: BeejuText.body,
          ),
          const SizedBox(height: 30),
          GhostButton(label: 'Cancel', onTap: s.disconnect),
        ],
      ),
    );
  }
}
