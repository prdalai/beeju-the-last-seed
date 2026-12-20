import 'dart:math' as math;
import 'dart:ui';

import '../world/layout.dart';

/// Smooth follow camera with zoom, push-ins and gentle impulses.
class GameCamera {
  Offset pos = const Offset(1150, 560);
  Offset target = const Offset(1150, 560);

  /// World units visible horizontally at zoom 1.
  double viewWidth = 1500;
  double zoom = 1;
  double targetZoom = 1;
  double followSpeed = 4.5;
  double zoomSpeed = 2.5;

  Offset _shake = Offset.zero;
  double _shakeT = 0;
  double _shakeAmp = 0;
  final _rng = math.Random(11);
  bool reducedMotion = false;
  bool clampToWorld = true;

  Size screen = const Size(1600, 900);

  /// Pixels per world unit.
  double get scale => screen.width / viewWidth * zoom;

  Rect get visibleWorld {
    final w = screen.width / scale;
    final h = screen.height / scale;
    return Rect.fromCenter(center: pos, width: w, height: h);
  }

  void impulse(double amp, {double duration = 0.25}) {
    if (reducedMotion) amp *= 0.25;
    _shakeAmp = math.max(_shakeAmp, amp);
    _shakeT = math.max(_shakeT, duration);
  }

  void snap() {
    pos = target;
    zoom = targetZoom;
  }

  void update(double dt) {
    zoom += (targetZoom - zoom) * math.min(1, dt * zoomSpeed);
    var t = target;
    if (clampToWorld) {
      final w = screen.width / scale;
      final h = screen.height / scale;
      final minX = -120 + w / 2;
      final maxX = WorldLayout.width + 120 - w / 2;
      final minY = -520 + h / 2;
      final maxY = WorldLayout.height + 60 - h / 2;
      t = Offset(
        minX > maxX ? WorldLayout.width / 2 : t.dx.clamp(minX, maxX),
        minY > maxY ? WorldLayout.height / 2 : t.dy.clamp(minY, maxY),
      );
    }
    pos += (t - pos) * math.min(1, dt * followSpeed);
    if (_shakeT > 0) {
      _shakeT -= dt;
      final a = _shakeAmp * math.max(0, _shakeT) * 4;
      _shake = Offset(
        (_rng.nextDouble() - 0.5) * a,
        (_rng.nextDouble() - 0.5) * a,
      );
      if (_shakeT <= 0) {
        _shakeAmp = 0;
        _shake = Offset.zero;
      }
    }
  }

  void apply(Canvas canvas) {
    canvas.translate(screen.width / 2, screen.height / 2);
    canvas.scale(scale);
    canvas.translate(-pos.dx + _shake.dx, -pos.dy + _shake.dy);
  }

  Offset worldToScreen(Offset w) => Offset(
    (w.dx - pos.dx) * scale + screen.width / 2,
    (w.dy - pos.dy) * scale + screen.height / 2,
  );
}
