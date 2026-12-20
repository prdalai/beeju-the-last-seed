import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../../settings.dart';
import '../theme.dart';
import 'common.dart';
import 'hud.dart';

/// Opens the custom-painted settings sheet (no Material bottom sheet).
Future<void> showSettingsSheet(BuildContext context) {
  final svc = AppServices.of(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close settings',
    barrierColor: const Color(0x99000000),
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (ctx, a1, a2) => AppServices(
      session: svc.session,
      settings: svc.settings,
      haptics: svc.haptics,
      motion: svc.motion,
      child: const _SettingsSheet(),
    ),
    transitionBuilder: (ctx, a, _, child) {
      final curve = CurvedAnimation(
        parent: a,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return Align(
        alignment: Alignment.bottomCenter,
        child: FractionalTranslation(
          translation: Offset(0, 1 - curve.value),
          child: child,
        ),
      );
    },
  );
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final svc = AppServices.of(context);
    final s = svc.settings;
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(22, 18, 22, 18 + bottom),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(36),
          topRight: Radius.circular(28),
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1C5A40), BeejuPalette.nightForest],
        ),
        boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 24)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 46,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0x55FFF5DA),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text('Settings', style: BeejuText.headline),
          const SizedBox(height: 16),
          _Row(
            label: 'Steering',
            child: ValueListenableBuilder<ControlStyle>(
              valueListenable: s.controlStyle,
              builder: (context, style, _) => ValueListenableBuilder<bool>(
                valueListenable: svc.motion.available,
                builder: (context, hasMotion, _) => _Segmented(
                  options: const ['Thumb', 'Tilt'],
                  selected: style == ControlStyle.tilt ? 1 : 0,
                  enabled: [true, hasMotion],
                  onSelect: (i) {
                    s.controlStyle.value = i == 1
                        ? ControlStyle.tilt
                        : ControlStyle.joystick;
                    if (i == 1) svc.session.move.release();
                  },
                ),
              ),
            ),
          ),
          _Row(
            label: 'Haptics',
            child: _BoolToggle(
              notifier: s.hapticsOn,
              onChanged: (v) => svc.haptics.enabled = v,
            ),
          ),
          _Row(
            label: 'Strength',
            child: ValueListenableBuilder<double>(
              valueListenable: s.hapticIntensity,
              builder: (context, v, _) => _Slider(
                value: v,
                onChanged: (nv) {
                  s.hapticIntensity.value = nv;
                  svc.haptics.intensity = nv;
                },
                onEnd: () => svc.haptics.play(HapticPattern.heartbeat),
              ),
            ),
          ),
          _Row(
            label: 'Calm mode',
            hint: 'Fewer particles, softer haptics',
            child: _BoolToggle(
              notifier: s.reducedStimulation,
              onChanged: (v) => svc.haptics.reducedStimulation = v,
            ),
          ),
          _Row(
            label: 'Diagnostics',
            child: _BoolToggle(notifier: s.showDiagnostics),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 10,
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: svc.motion.available,
                builder: (context, ok, _) => ok
                    ? GhostButton(
                        label: 'Recalibrate',
                        onTap: () {
                          Navigator.of(context).pop();
                          svc.motion.calibrateRequest.value++;
                        },
                      )
                    : const SizedBox.shrink(),
              ),
              GhostButton(
                label: 'Leave game',
                onTap: () {
                  Navigator.of(context).pop();
                  svc.session.disconnect();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: OrganicButton(
              label: 'DONE',
              width: 200,
              height: 56,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(height: 10),
          const Center(child: DiagnosticsCorner()),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child, this.hint});
  final String label;
  final String? hint;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: BeejuText.label),
              if (hint != null) Text(hint!, style: BeejuText.small),
            ],
          ),
        ),
        child,
      ],
    ),
  );
}

class _BoolToggle extends StatelessWidget {
  const _BoolToggle({required this.notifier, this.onChanged});
  final ValueNotifier<bool> notifier;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: notifier,
      builder: (context, on, _) => Tactile(
        onTap: () {
          notifier.value = !on;
          onChanged?.call(!on);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 64,
          height: 36,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: on ? BeejuPalette.leafGreen : const Color(0x33FFF5DA),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: BeejuPalette.warmCream,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.enabled,
  });
  final List<String> options;
  final int selected;
  final List<bool> enabled;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x22FFF5DA),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < options.length; i++)
            Tactile(
              enabled: enabled[i],
              onTap: () => onSelect(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: i == selected
                      ? BeejuPalette.goldenLife
                      : const Color(0x00000000),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Text(
                  options[i],
                  style: BeejuText.label.copyWith(
                    color: i == selected
                        ? BeejuPalette.nightForest
                        : BeejuPalette.warmCream,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Slider extends StatelessWidget {
  const _Slider({required this.value, required this.onChanged, this.onEnd});
  final double value;
  final ValueChanged<double> onChanged;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    const w = 150.0;
    void set(Offset local) => onChanged((local.dx / w).clamp(0.0, 1.0));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) => set(d.localPosition),
      onTapUp: (_) => onEnd?.call(),
      onHorizontalDragUpdate: (d) => set(d.localPosition),
      onHorizontalDragEnd: (_) => onEnd?.call(),
      child: SizedBox(
        width: w,
        height: 36,
        child: CustomPaint(painter: _SliderPainter(value)),
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  _SliderPainter(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final p = Paint()
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x33FFF5DA);
    canvas.drawLine(Offset(6, cy), Offset(size.width - 6, cy), p);
    final x = 6 + (size.width - 12) * v;
    canvas.drawLine(
      Offset(6, cy),
      Offset(x, cy),
      p..color = BeejuPalette.goldenLife,
    );
    canvas.drawCircle(
      Offset(x, cy),
      12,
      Paint()..color = BeejuPalette.warmCream,
    );
  }

  @override
  bool shouldRepaint(_SliderPainter old) => old.v != v;
}
