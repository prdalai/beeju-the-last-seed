import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// A single shared animation clock (seconds). Painters pass it as their
/// `repaint:` listenable so animation never rebuilds widgets.
class FrameClock extends ChangeNotifier {
  double t = 0;
  double dt = 1 / 60;

  void _tick(Duration elapsed) {
    final nt = elapsed.inMicroseconds / 1e6;
    dt = (nt - t).clamp(0.0, 0.1);
    t = nt;
    notifyListeners();
  }
}

/// Provides a [FrameClock] driven by a Ticker to the subtree.
class ClockScope extends StatefulWidget {
  const ClockScope({super.key, required this.child});
  final Widget child;

  static FrameClock of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ClockInherited>()!.clock;

  @override
  State<ClockScope> createState() => _ClockScopeState();
}

class _ClockScopeState extends State<ClockScope>
    with SingleTickerProviderStateMixin {
  final clock = FrameClock();
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(clock._tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _ClockInherited(clock: clock, child: widget.child);
}

class _ClockInherited extends InheritedWidget {
  const _ClockInherited({required this.clock, required super.child});
  final FrameClock clock;
  @override
  bool updateShouldNotify(_ClockInherited old) => old.clock != clock;
}
