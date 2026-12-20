import 'dart:async';
import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/widgets.dart';

import '../../app_services.dart';
import '../clock.dart';
import '../painters/shapes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/hud.dart';
import '../widgets/settings_sheet.dart';

/// Waste in hand: tap a bin or drag the item onto it.
class SortScreen extends StatefulWidget {
  const SortScreen({super.key});
  @override
  State<SortScreen> createState() => _SortScreenState();
}

enum _Phase { idle, sent, wrong, correct }

class _SortScreenState extends State<SortScreen> with TickerProviderStateMixin {
  late AppServices svc;
  bool _init = false;
  StreamSubscription<FeedbackMsg>? _fbSub;

  final _binKeys = {for (final b in WasteBin.values) b: GlobalKey()};
  final _stackKey = GlobalKey();

  _Phase _phase = _Phase.idle;
  WasteBin? _pending;
  WasteBin? _highlight;
  int? _itemId;
  WasteKind? _kind;

  // Item offset from its home position (drag / spring / zip).
  final itemOffset = ValueNotifier<Offset>(Offset.zero);
  final itemScale = ValueNotifier<double>(1);
  bool _dragging = false;
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  Offset _moveFrom = Offset.zero, _moveTo = Offset.zero;
  double _scaleFrom = 1, _scaleTo = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    svc = AppServices.of(context);
    svc.session.mode.addListener(_onMode);
    _fbSub = svc.session.feedback.listen(_onFeedback);
    _move.addListener(() {
      final v = Curves.easeInOutCubic.transform(_move.value);
      itemOffset.value = Offset.lerp(_moveFrom, _moveTo, v)!;
      itemScale.value = _scaleFrom + (_scaleTo - _scaleFrom) * v;
    });
    _onMode();
  }

  @override
  void dispose() {
    svc.session.mode.removeListener(_onMode);
    _fbSub?.cancel();
    _shake.dispose();
    _move.dispose();
    itemOffset.dispose();
    itemScale.dispose();
    super.dispose();
  }

  void _onMode() {
    final m = svc.session.mode.value;
    if (m.mode != ControllerMode.sort) return;
    if (m.itemId != _itemId) {
      _itemId = m.itemId;
      _kind = m.itemKind;
      _phase = _Phase.idle;
      _pending = null;
      _highlight = null;
      _move.stop();
      itemOffset.value = Offset.zero;
      itemScale.value = 1;
      if (mounted) setState(() {});
    }
  }

  void _onFeedback(FeedbackMsg f) {
    if (!mounted) return;
    if (f.kind == FeedbackKind.wrong) {
      setState(() {
        _phase = _Phase.wrong;
        _highlight = f.bin;
        _pending = null;
      });
      _springHome();
      _shake.forward(from: 0);
    } else if (f.kind == FeedbackKind.correct && _pending != null) {
      setState(() => _phase = _Phase.correct);
      _zipInto(_pending!);
    }
  }

  void _submit(WasteBin bin) {
    if (_phase == _Phase.sent || _phase == _Phase.correct) return;
    final id = _itemId;
    if (id == null) return;
    setState(() {
      _phase = _Phase.sent;
      _pending = bin;
    });
    svc.session.sendSort(id, bin);
    // Drift the item towards the choice while we wait for the verdict.
    _animateTo(_binOffset(bin) * 0.35, 0.85);
  }

  Offset _binOffset(WasteBin bin) {
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final box = _binKeys[bin]!.currentContext?.findRenderObject() as RenderBox?;
    final home = _homeKey.currentContext?.findRenderObject() as RenderBox?;
    if (stack == null || box == null || home == null) return Offset.zero;
    final binC = box.localToGlobal(box.size.center(Offset.zero));
    final homeC = home.localToGlobal(home.size.center(Offset.zero));
    return binC - homeC;
  }

  final _homeKey = GlobalKey();

  void _animateTo(Offset to, double scale) {
    _moveFrom = itemOffset.value;
    _moveTo = to;
    _scaleFrom = itemScale.value;
    _scaleTo = scale;
    _move.forward(from: 0);
  }

  void _springHome() => _animateTo(Offset.zero, 1);

  void _zipInto(WasteBin bin) {
    _animateTo(_binOffset(bin), 0.15);
    svc.haptics.play(HapticPattern.correct);
  }

  WasteBin? _binAt(Offset global) {
    for (final e in _binKeys.entries) {
      final box = e.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      final local = box.globalToLocal(global);
      if ((Offset.zero & box.size).inflate(8).contains(local)) return e.key;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final itemSize = math.min(200.0, mq.size.width * 0.5);
    return Stack(
      key: _stackKey,
      fit: StackFit.expand,
      children: [
        const ForestBackground(),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: HudStrip(onSettings: () => showSettingsSheet(context)),
              ),
              const SizedBox(height: 4),
              Text(
                _kind?.label ?? 'Waste',
                style: BeejuText.headline.copyWith(shadows: kTextGlow),
              ),
              const SizedBox(height: 2),
              PromptText(
                _phase == _Phase.wrong
                    ? 'Not quite. Try the glowing bin'
                    : 'Tap a bin, or drag it in',
                style: BeejuText.body,
              ),
              Expanded(
                flex: 5,
                child: Center(
                  child: SizedBox.square(
                    key: _homeKey,
                    dimension: itemSize * 1.1,
                  ),
                ),
              ),
              Expanded(
                flex: 6,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
                  child: Column(
                    children: [
                      for (final row in const [
                        [WasteBin.wet, WasteBin.dry],
                        [WasteBin.special, WasteBin.sanitary],
                      ])
                        Expanded(
                          child: Row(
                            children: [
                              for (final b in row)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(7),
                                    child: _BinTile(
                                      key: _binKeys[b],
                                      bin: b,
                                      highlight: _highlight == b,
                                      chosen: _pending == b,
                                      onTap: () => _submit(b),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // The draggable item, drawn above everything.
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) {
              return _DraggableItem(
                homeKey: _homeKey,
                stackKey: _stackKey,
                size: itemSize,
                kind: _kind,
                offset: itemOffset,
                scale: itemScale,
                shake: _shake,
                onDragStart: () {
                  if (_phase == _Phase.sent || _phase == _Phase.correct) {
                    return false;
                  }
                  _move.stop();
                  _dragging = true;
                  return true;
                },
                onDragUpdate: (d) {
                  if (_dragging) itemOffset.value += d;
                },
                onDragEnd: (global) {
                  if (!_dragging) return;
                  _dragging = false;
                  final bin = _binAt(global);
                  if (bin != null) {
                    _submit(bin);
                  } else {
                    _springHome();
                  }
                },
              );
            },
          ),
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

class _DraggableItem extends StatefulWidget {
  const _DraggableItem({
    required this.homeKey,
    required this.stackKey,
    required this.size,
    required this.kind,
    required this.offset,
    required this.scale,
    required this.shake,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });
  final GlobalKey homeKey;
  final GlobalKey stackKey;
  final double size;
  final WasteKind? kind;
  final ValueNotifier<Offset> offset;
  final ValueNotifier<double> scale;
  final AnimationController shake;
  final bool Function() onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final ValueChanged<Offset> onDragEnd;

  @override
  State<_DraggableItem> createState() => _DraggableItemState();
}

class _DraggableItemState extends State<_DraggableItem> {
  Offset? _home;
  Offset _lastGlobal = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final home =
        widget.homeKey.currentContext?.findRenderObject() as RenderBox?;
    final me = context.findRenderObject() as RenderBox?;
    if (home == null || me == null || !home.hasSize) return;
    final c = me.globalToLocal(
      home.localToGlobal(home.size.center(Offset.zero)),
    );
    if (c != _home) setState(() => _home = c);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final home = _home;
    if (home == null) return const SizedBox.shrink();
    final s = widget.size;
    return Stack(
      children: [
        ValueListenableBuilder<Offset>(
          valueListenable: widget.offset,
          builder: (context, off, child) => Positioned(
            left: home.dx - s / 2 + off.dx,
            top: home.dy - s / 2 + off.dy,
            width: s,
            height: s,
            child: child!,
          ),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) {
              _lastGlobal = d.globalPosition;
              if (widget.onDragStart()) AppServices.of(context).haptics.tap();
            },
            onPanUpdate: (d) {
              _lastGlobal = d.globalPosition;
              widget.onDragUpdate(d.delta);
            },
            onPanEnd: (_) => widget.onDragEnd(_lastGlobal),
            onPanCancel: () => widget.onDragEnd(const Offset(-1e6, -1e6)),
            child: ValueListenableBuilder<double>(
              valueListenable: widget.scale,
              builder: (context, sc, child) =>
                  Transform.scale(scale: sc, child: child),
              child: CustomPaint(
                painter: _ItemPainter(
                  ClockScope.of(context),
                  widget.kind,
                  widget.shake,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemPainter extends CustomPainter {
  _ItemPainter(this.clock, this.kind, this.shake)
    : super(repaint: Listenable.merge([clock, shake]));
  final FrameClock clock;
  final WasteKind? kind;
  final AnimationController shake;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.t;
    final c = size.center(Offset.zero);
    // Gentle float.
    final bob = math.sin(t * 1.8) * 6;
    final sv = shake.value;
    final shakeX = sv > 0 && sv < 1
        ? math.sin(sv * math.pi * 7) * 16 * (1 - sv)
        : 0.0;
    paintGlow(
      canvas,
      c,
      size.width * 0.62,
      BeejuPalette.warmCream,
      strength: 0.28,
    );
    // Contact shadow.
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(0, size.height * 0.42),
        width: size.width * (0.55 - bob * 0.004),
        height: size.width * 0.14,
      ),
      Paint()..color = const Color(0x33000000),
    );
    canvas.save();
    canvas.translate(c.dx + shakeX, c.dy + bob);
    canvas.rotate(math.sin(t * 1.1) * 0.06 + shakeX * 0.01);
    final k = kind;
    if (k != null) {
      ItemArt.paintWaste(canvas, k, size.width * 0.86, t: t);
    } else {
      canvas.drawCircle(
        Offset.zero,
        size.width * 0.3,
        Paint()..color = BeejuPalette.smogGrey,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ItemPainter old) => old.kind != kind;
}

class _BinTile extends StatelessWidget {
  const _BinTile({
    super.key,
    required this.bin,
    required this.highlight,
    required this.chosen,
    required this.onTap,
  });
  final WasteBin bin;
  final bool highlight;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile(
      onTap: onTap,
      pressedScale: 0.93,
      child: CustomPaint(
        painter: _BinPainter(ClockScope.of(context), bin, highlight, chosen),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: CustomPaint(
                  painter: _BinIconPainter(bin),
                  child: const SizedBox.expand(),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                bin.label,
                textAlign: TextAlign.center,
                style: BeejuText.label.copyWith(fontSize: 17),
              ),
              Text(
                bin.hint,
                textAlign: TextAlign.center,
                style: BeejuText.small,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BinPainter extends CustomPainter {
  _BinPainter(this.clock, this.bin, this.highlight, this.chosen)
    : super(repaint: highlight ? clock : null);
  final FrameClock clock;
  final WasteBin bin;
  final bool highlight;
  final bool chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final col = ItemArt.binColor(bin);
    final r = Offset.zero & size;
    final rr = organicRRect(r, seed: bin.index * 1.3);
    if (highlight) {
      final pulse = 0.5 + 0.5 * math.sin(clock.t * 6);
      paintGlow(
        canvas,
        r.center,
        size.longestSide * 0.85,
        col,
        strength: 0.5 + 0.5 * pulse,
      );
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            col.withValues(alpha: chosen ? 0.55 : 0.32),
            BeejuPalette.ink(col, 0.5).withValues(alpha: 0.5),
          ],
        ).createShader(r),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = highlight ? 4 : 2
        ..color = highlight
            ? BeejuPalette.warmCream
            : col.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_BinPainter old) =>
      old.highlight != highlight || old.chosen != chosen || old.bin != bin;
}

class _BinIconPainter extends CustomPainter {
  _BinIconPainter(this.bin);
  final WasteBin bin;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    ItemArt.paintBinIcon(canvas, bin, size.shortestSide);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BinIconPainter old) => old.bin != bin;
}
