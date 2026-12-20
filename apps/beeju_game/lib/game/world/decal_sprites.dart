import 'dart:ui' as ui;

import '../art/wildlife_art.dart';

/// Pre-rendered sprite sheets for the many small ground decals (grass tufts,
/// flowers). Drawing ~240 vector decals (thousands of paths) every frame was
/// the biggest raster cost in play; one [ui.Canvas.drawAtlas] call per sheet
/// replaces them. Sheets are built asynchronously; until ready, callers fall
/// back to vector drawing.
class DecalSprites {
  static const double _ppu = 3; // pixels per world unit in the sheet

  // Grass tufts: [lushLevels] x [swayFrames].
  static const lushLevels = 6;
  static const swayFrames = 7;
  static const double _tuftCell = 52;
  static const ui.Offset _tuftOrigin = ui.Offset(26, 42);

  // Flowers: 3 variants x [openLevels] x [swayFrames].
  static const openLevels = 5;
  static const double _flowerCell = 64;
  static const ui.Offset _flowerOrigin = ui.Offset(32, 52);

  ui.Image? tufts;
  ui.Image? flowers;
  bool _started = false;

  void build() {
    if (_started) return;
    _started = true;
    _sheet(
      cols: swayFrames,
      rows: lushLevels,
      cell: _tuftCell,
      origin: _tuftOrigin,
      paint: (c, col, row) => WildlifeArt.paintGrassTuft(
        c,
        row / (lushLevels - 1),
        _sway(col) * 0.15,
      ),
    ).then((img) => tufts = img);
    _sheet(
      cols: swayFrames,
      rows: 3 * openLevels,
      cell: _flowerCell,
      origin: _flowerOrigin,
      paint: (c, col, row) => WildlifeArt.paintFlower(
        c,
        row ~/ openLevels,
        (row % openLevels + 1) / openLevels,
        _sway(col) * 0.2,
      ),
    ).then((img) => flowers = img);
  }

  /// sin() value represented by sway frame [i] (-1..1).
  static double _sway(int i) => -1 + 2 * i / (swayFrames - 1);

  static int swayIndex(double s) =>
      (((s.clamp(-1.0, 1.0)) + 1) / 2 * (swayFrames - 1)).round();

  static Future<ui.Image> _sheet({
    required int cols,
    required int rows,
    required double cell,
    required ui.Offset origin,
    required void Function(ui.Canvas c, int col, int row) paint,
  }) {
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.scale(_ppu);
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        c.save();
        c.clipRect(ui.Rect.fromLTWH(col * cell, row * cell, cell, cell));
        c.translate(col * cell + origin.dx, row * cell + origin.dy);
        paint(c, col, row);
        c.restore();
      }
    }
    return rec.endRecording().toImage(
      (cols * cell * _ppu).ceil(),
      (rows * cell * _ppu).ceil(),
    );
  }

  final List<ui.RSTransform> _xf = [];
  final List<ui.Rect> _src = [];
  final ui.Paint _paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;

  void beginTufts() {
    _xf.clear();
    _src.clear();
  }

  void addTuft(ui.Offset at, double lush, double sway) {
    final row = (lush.clamp(0.0, 1.0) * (lushLevels - 1)).round();
    _add(at, swayIndex(sway), row, _tuftCell, _tuftOrigin);
  }

  void addFlower(ui.Offset at, int variant, double open, double sway) {
    final o =
        (open.clamp(0.0, 1.0) * openLevels).ceil().clamp(1, openLevels) - 1;
    _add(
      at,
      swayIndex(sway),
      (variant.abs() % 3) * openLevels + o,
      _flowerCell,
      _flowerOrigin,
    );
  }

  void _add(ui.Offset at, int col, int row, double cell, ui.Offset origin) {
    _src.add(
      ui.Rect.fromLTWH(
        col * cell * _ppu,
        row * cell * _ppu,
        cell * _ppu,
        cell * _ppu,
      ),
    );
    _xf.add(
      ui.RSTransform.fromComponents(
        rotation: 0,
        scale: 1 / _ppu,
        anchorX: origin.dx * _ppu,
        anchorY: origin.dy * _ppu,
        translateX: at.dx,
        translateY: at.dy,
      ),
    );
  }

  void flush(ui.Canvas canvas, ui.Image img) {
    if (_xf.isEmpty) return;
    canvas.drawAtlas(img, _xf, _src, null, null, null, _paint);
    _xf.clear();
    _src.clear();
  }
}
