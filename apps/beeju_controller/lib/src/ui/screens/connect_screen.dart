import 'dart:math' as math;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app_services.dart';
import '../clock.dart';
import '../painters/shapes.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'story_screens.dart';

enum _View { home, scan, manual }

/// Searching / connect: scan the QR, type the code, or quick-reconnect.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});
  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  _View _view = _View.home;

  void _go(_View v) => setState(() => _view = v);

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      child: switch (_view) {
        _View.home => _Home(
          key: const ValueKey('home'),
          onScan: () => _go(_View.scan),
          onManual: () => _go(_View.manual),
        ),
        _View.scan => _Scanner(
          key: const ValueKey('scan'),
          onClose: () => _go(_View.home),
          onManual: () => _go(_View.manual),
        ),
        _View.manual => _ManualEntry(
          key: const ValueKey('manual'),
          onClose: () => _go(_View.home),
        ),
      },
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({super.key, required this.onScan, required this.onManual});
  final VoidCallback onScan;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) {
    final svc = AppServices.of(context);
    final last = svc.settings.lastPairing;
    return ScreenFrame(
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 30),
                const Text('BEEJU', style: BeejuText.title),
                const SizedBox(height: 6),
                Text(
                  'THE LAST SEED',
                  style: BeejuText.small.copyWith(
                    letterSpacing: 5,
                    color: BeejuPalette.goldenLife,
                  ),
                ),
                const SizedBox(height: 10),
                const BeejuView(
                  scale: 1.9,
                  state: BeejuState.lookAround,
                  repeatSeconds: 6,
                ),
                const SizedBox(height: 8),
                const PromptText('Scan the code on the big screen'),
                const SizedBox(height: 10),
                ValueListenableBuilder<String?>(
                  valueListenable: svc.session.error,
                  builder: (context, err, _) => err == null
                      ? const SizedBox(height: 8)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(30, 0, 30, 10),
                          child: Text(
                            err,
                            textAlign: TextAlign.center,
                            style: BeejuText.body.copyWith(
                              color: BeejuPalette.dangerCoral,
                            ),
                          ),
                        ),
                ),
                OrganicButton(label: 'SCAN THE CODE', onTap: onScan),
                const SizedBox(height: 14),
                GhostButton(label: 'Enter code', onTap: onManual),
                if (last != null) ...[
                  const SizedBox(height: 14),
                  GhostButton(
                    label: 'Reconnect to ${last.host}',
                    onTap: () => svc.session.connect(last),
                  ),
                ],
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
// QR scanner with an organic viewfinder
// =====================================================================

class _Scanner extends StatefulWidget {
  const _Scanner({super.key, required this.onClose, required this.onManual});
  final VoidCallback onClose;
  final VoidCallback onManual;
  @override
  State<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<_Scanner> {
  final controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
  );
  bool _done = false;
  String? _hint;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture cap) {
    if (_done) return;
    for (final b in cap.barcodes) {
      final info = PairingInfo.tryParse(b.rawValue);
      if (info != null) {
        _done = true;
        final svc = AppServices.of(context);
        svc.haptics.play(HapticPattern.correct);
        svc.session.connect(info);
        return;
      }
    }
    if (_hint == null) setState(() => _hint = 'That is not a Beeju code');
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: BeejuPalette.nightForest),
        MobileScanner(
          controller: controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => ColoredBox(
            color: BeejuPalette.nightForest,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PromptText('The camera is not available'),
                    const SizedBox(height: 8),
                    PromptText(
                      kIsWeb
                          ? 'Enter the code from the big screen instead'
                          : 'Allow camera access in Settings, or enter the code',
                      style: BeejuText.body,
                    ),
                    const SizedBox(height: 20),
                    OrganicButton(label: 'ENTER CODE', onTap: widget.onManual),
                  ],
                ),
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: CustomPaint(
            painter: _ViewfinderPainter(ClockScope.of(context)),
          ),
        ),
        Positioned(
          top: mq.padding.top + 24,
          left: 20,
          right: 20,
          child: const PromptText('Point at the code on the big screen'),
        ),
        if (_hint != null)
          Positioned(
            top: mq.padding.top + 70,
            left: 20,
            right: 20,
            child: PromptText(
              _hint!,
              style: BeejuText.body.copyWith(color: BeejuPalette.dangerCoral),
            ),
          ),
        Positioned(
          bottom: mq.padding.bottom + 30,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              GhostButton(label: 'Back', onTap: widget.onClose),
              GhostButton(label: 'Enter code', onTap: widget.onManual),
            ],
          ),
        ),
      ],
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  _ViewfinderPainter(this.clock) : super(repaint: clock);
  final FrameClock clock;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.t;
    final c = Offset(size.width / 2, size.height * 0.46);
    final r = math.min(size.width, size.height) * 0.36;
    final hole = blobPath(c, r, r, t: t, seed: 0.4, wobble: 0.035);
    // Dim everything outside the organic window.
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(hole, Offset.zero);
    canvas.drawPath(outside, Paint()..color = const Color(0xB3102C24));
    // Living rim: leafy gold stroke + scanning shimmer.
    canvas.drawPath(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = BeejuPalette.goldenLife.withValues(alpha: 0.85),
    );
    final scanY = c.dy - r * 0.8 + (r * 1.6) * ((math.sin(t * 1.6) + 1) / 2);
    canvas.save();
    canvas.clipPath(hole);
    canvas.drawRect(
      Rect.fromLTRB(c.dx - r, scanY - 2, c.dx + r, scanY + 2),
      Paint()..color = BeejuPalette.leafGreen.withValues(alpha: 0.6),
    );
    canvas.restore();
    // Small leaves sprouting around the rim.
    final leaf = Paint()..color = BeejuPalette.leafGreen;
    for (var i = 0; i < 6; i++) {
      final a = i / 6 * math.pi * 2 + t * 0.15;
      final p = c + Offset(math.cos(a), math.sin(a)) * (r + 6);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a + math.pi / 2 + math.sin(t * 2 + i) * 0.2);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(8, -10, 0, -20)
          ..quadraticBezierTo(-8, -10, 0, 0),
        leaf,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter old) => false;
}

// =====================================================================
// Manual entry: address + 4-digit code with a custom keypad
// =====================================================================

class _ManualEntry extends StatefulWidget {
  const _ManualEntry({super.key, required this.onClose});
  final VoidCallback onClose;
  @override
  State<_ManualEntry> createState() => _ManualEntryState();
}

class _ManualEntryState extends State<_ManualEntry> {
  String _address = '';
  String _code = '';
  bool _editingCode = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_address.isNotEmpty) return;
    final last = AppServices.of(context).settings.lastPairing;
    if (last != null) {
      _address = last.port == BeejuNet.defaultPort
          ? last.host
          : '${last.host}:${last.port}';
      _editingCode = true;
    } else if (kIsWeb && Uri.base.host.isNotEmpty) {
      _address = Uri.base.host;
      _editingCode = true;
    } else {
      _address = '192.168.';
    }
  }

  void _key(String k) {
    setState(() {
      if (k == '<') {
        if (_editingCode) {
          if (_code.isNotEmpty) _code = _code.substring(0, _code.length - 1);
        } else if (_address.isNotEmpty) {
          _address = _address.substring(0, _address.length - 1);
        }
        return;
      }
      if (_editingCode) {
        if (k != '.' && k != ':' && _code.length < 4) _code += k;
      } else if (_address.length < 21) {
        _address += k;
      }
    });
  }

  PairingInfo? get _info => PairingInfo.manual(_address, _code);

  @override
  Widget build(BuildContext context) {
    final svc = AppServices.of(context);
    final info = _info;
    return ScreenFrame(
      gear: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Column(
          children: [
            const SizedBox(height: 16),
            const PromptText('Enter the code', style: BeejuText.headline),
            const SizedBox(height: 4),
            const PromptText(
              'Both are shown on the big screen',
              style: BeejuText.small,
            ),
            const SizedBox(height: 16),
            _Field(
              label: 'BIG SCREEN ADDRESS',
              value: _address,
              active: !_editingCode,
              onTap: () => setState(() => _editingCode = false),
            ),
            const SizedBox(height: 10),
            _Field(
              label: 'CODE',
              value: _code.padRight(4, '·').split('').join('  '),
              active: _editingCode,
              big: true,
              onTap: () => setState(() => _editingCode = true),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _Keypad(onKey: _key, showDot: !_editingCode),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GhostButton(label: 'Back', onTap: widget.onClose),
                OrganicButton(
                  label: 'CONNECT',
                  width: 180,
                  height: 60,
                  enabled: info != null,
                  onTap: info == null ? null : () => svc.session.connect(info),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
    this.big = false,
  });
  final String label;
  final String value;
  final bool active;
  final bool big;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tactile(
      onTap: onTap,
      pressedScale: 0.97,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(26),
          ),
          color: active ? const Color(0x26FFC845) : const Color(0x14FFF5DA),
          border: Border.all(
            color: active ? BeejuPalette.goldenLife : const Color(0x33FFF5DA),
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: BeejuText.small),
            Text(
              value.isEmpty ? ' ' : value,
              style: BeejuText.hud.copyWith(fontSize: big ? 32 : 22),
            ),
          ],
        ),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey, required this.showDot});
  final ValueChanged<String> onKey;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['.', '0', '<'],
    ];
    return Column(
      children: [
        for (final row in rows)
          Expanded(
            child: Row(
              children: [
                for (final k in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: (k == '.' && !showDot)
                          ? const SizedBox.shrink()
                          : Tactile(
                              onTap: () => onKey(k),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0x1AFFF5DA),
                                  borderRadius: BorderRadius.circular(22),
                                ),
                                alignment: Alignment.center,
                                child: k == '<'
                                    ? CustomPaint(
                                        size: const Size(30, 22),
                                        painter: _BackspacePainter(),
                                      )
                                    : Text(
                                        k,
                                        style: BeejuText.hud.copyWith(
                                          fontSize: 26,
                                        ),
                                      ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BackspacePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = BeejuPalette.warmCream;
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.3, 0)
        ..lineTo(w, 0)
        ..lineTo(w, h)
        ..lineTo(w * 0.3, h)
        ..lineTo(0, h / 2)
        ..close(),
      p,
    );
    canvas.drawLine(Offset(w * 0.5, h * 0.3), Offset(w * 0.8, h * 0.7), p);
    canvas.drawLine(Offset(w * 0.8, h * 0.3), Offset(w * 0.5, h * 0.7), p);
  }

  @override
  bool shouldRepaint(_BackspacePainter old) => false;
}
