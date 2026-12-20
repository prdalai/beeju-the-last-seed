import 'dart:io';
import 'dart:ui' as ui;

import 'package:beeju_game/game/art/city_art.dart';
import 'package:beeju_game/game/world/layout.dart';
import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders preview PNGs of the city art for visual QA.
/// Output: $BEEJU_ART_OUT or /private/tmp/claude-501/s/446418810692/scratchpad/cityart
final String outDir =
    Platform.environment['BEEJU_ART_OUT'] ??
    '/private/tmp/claude-501/s/446418810692/scratchpad/cityart';

Future<void> _save(ui.Picture pic, int w, int h, String name) async {
  final img = await pic.toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  Directory(outDir).createSync(recursive: true);
  File('$outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  img.dispose();
}

/// Paints the world inside [view] (world rect) the way the game would:
/// backdrop, ground, lake, then y-sorted props.
void _paintWorld(
  ui.Canvas c,
  ui.Rect view,
  ui.Offset camera,
  double restoration,
  double t, {
  double taxiX = 640,
}) {
  CityArt.paintBackdrop(c, view, camera, restoration, t);
  CityArt.paintGround(c, view, restoration, t);
  final pollution = 1 - restoration / 100;
  CityArt.paintLake(c, WorldLayout.lake, pollution, t, [
    (const ui.Offset(420, 1010), 0.35),
    (const ui.Offset(560, 1100), 0.7),
  ]);
  final props = <(double, void Function())>[
    (
      118,
      () => _at(c, ui.Offset(taxiX, 118), () => CityArt.paintTaxi(c, t * 8)),
    ),
    (
      72,
      () => _at(
        c,
        ui.Offset(taxiX + 1100, 72),
        () => CityArt.paintTaxi(c, t * 8, facingLeft: true),
      ),
    ),
    for (final l in WorldLayout.lamps)
      (l.dy, () => _at(c, l, () => CityArt.paintStreetLamp(c, restoration, t))),
    for (final b in WorldLayout.benches)
      (b.dy, () => _at(c, b, () => CityArt.paintBench(c))),
    (
      WorldLayout.station.dy,
      () => _at(
        c,
        WorldLayout.station,
        () => CityArt.paintCollectionStation(c, const [0, 0, 0, 0], null, t),
      ),
    ),
    (
      WorldLayout.compost.dy,
      () => _at(
        c,
        WorldLayout.compost,
        () => CityArt.paintCompost(c, restoration / 100, 0, t),
      ),
    ),
    (
      WorldLayout.handPump.dy,
      () => _at(
        c,
        WorldLayout.handPump,
        () => CityArt.paintHandPump(c, 0.3, 0, t),
      ),
    ),
  ];
  props.sort((a, b) => a.$1.compareTo(b.$1));
  for (final p in props) {
    p.$2();
  }
}

void _at(ui.Canvas c, ui.Offset o, void Function() f) {
  c.save();
  c.translate(o.dx, o.dy);
  f();
  c.restore();
}

ui.Picture _renderView(
  ui.Rect view,
  double scale,
  ui.Offset camera,
  double restoration,
  double t, {
  bool foreground = false,
}) {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.scale(scale);
  c.translate(-view.left, -view.top);
  _paintWorld(c, view, camera, restoration, t);
  if (foreground) {
    c.translate(view.left, view.top);
    CityArt.paintForeground(c, view.size, restoration, t);
  }
  return rec.endRecording();
}

void main() {
  testWidgets('city art previews', (tester) async {
    await tester.runAsync(() async {
      const overview = ui.Rect.fromLTRB(-100, -900, 2500, 1420);
      const s = 0.6;
      for (final r in [0.0, 50.0, 100.0]) {
        await _save(
          _renderView(overview, s, CityArt.parallaxReference, r, 3.0),
          (overview.width * s).round(),
          (overview.height * s).round(),
          'overview_r${r.round()}',
        );
      }
      // Game-scale crops (1500 x 850 world units at 1:1).
      for (final (name, cam) in [
        ('crop_station', const ui.Offset(1100, 300)),
        ('crop_lake', const ui.Offset(700, 900)),
      ]) {
        for (final r in [0.0, 100.0]) {
          final view = ui.Rect.fromCenter(
            center: cam,
            width: 1500,
            height: 850,
          );
          await _save(
            _renderView(view, 1, cam, r, 3.0, foreground: true),
            1500,
            850,
            '${name}_r${r.round()}',
          );
        }
      }
      // Train passing + parallax at a far-right camera.
      {
        const cam = ui.Offset(1700, -150);
        final view = ui.Rect.fromCenter(center: cam, width: 1500, height: 850);
        await _save(
          _renderView(view, 1, cam, 70, 2.9),
          1500,
          850,
          'crop_train_r70',
        );
        const cam2 = ui.Offset(2000, 250);
        final view2 = ui.Rect.fromCenter(
          center: cam2,
          width: 1500,
          height: 850,
        );
        await _save(
          _renderView(view2, 1, cam2, 70, 4.0),
          1500,
          850,
          'crop_spread_r70',
        );
      }

      // Prop sheet.
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec);
      const w = 1800.0;
      const h = 900.0;
      c.drawRect(
        const ui.Rect.fromLTWH(0, 0, w, h),
        ui.Paint()..color = const ui.Color(0xFF9CCF78),
      );
      c.scale(1.6);
      void cell(double x, double y, void Function() f) =>
          _at(c, ui.Offset(x, y), f);
      cell(110, 140, () => CityArt.paintTaxi(c, 0.4));
      cell(300, 140, () => CityArt.paintTaxi(c, 1.2, facingLeft: true));
      cell(450, 150, () => CityArt.paintHandPump(c, 0, 0, 1));
      cell(580, 150, () => CityArt.paintHandPump(c, 1, 1, 1.1));
      cell(750, 150, () => CityArt.paintCompost(c, 0.15, 0, 1));
      cell(900, 150, () => CityArt.paintCompost(c, 1, 1, 1));
      cell(
        220,
        480,
        () => CityArt.paintCollectionStation(c, const [0, 0, 0, 0], null, 1),
      );
      cell(
        700,
        480,
        () => CityArt.paintCollectionStation(
          c,
          const [0, 0.8, 0, 0],
          WasteBin.special,
          1,
        ),
      );
      cell(960, 480, () => CityArt.paintStreetLamp(c, 0, 1));
      cell(1060, 480, () => CityArt.paintStreetLamp(c, 100, 1));
      cell(1020, 540, () => CityArt.paintBench(c));
      await _save(rec.endRecording(), w.round(), h.round(), 'props');

      // Foreground framing on a flat screen.
      for (final r in [0.0, 100.0]) {
        final rec2 = ui.PictureRecorder();
        final c2 = ui.Canvas(rec2);
        c2.drawRect(
          const ui.Rect.fromLTWH(0, 0, 1500, 850),
          ui.Paint()..color = const ui.Color(0xFFCDBB9A),
        );
        CityArt.paintForeground(c2, const ui.Size(1500, 850), r, 2);
        await _save(rec2.endRecording(), 1500, 850, 'foreground_r${r.round()}');
      }

      // Rough Dart-side cost of recording one gameplay frame (the GPU
      // raster cost is not measurable here).
      CityArt.warmUp();
      final view = ui.Rect.fromCenter(
        center: const ui.Offset(1100, 300),
        width: 1500,
        height: 850,
      );
      for (final r in [0.0, 60.0, 100.0]) {
        final sw = Stopwatch()..start();
        const frames = 300;
        for (var i = 0; i < frames; i++) {
          final rec3 = ui.PictureRecorder();
          final c3 = ui.Canvas(rec3);
          CityArt.paintBackdrop(
            c3,
            view,
            const ui.Offset(1100, 300),
            r,
            i / 60,
          );
          CityArt.paintGround(c3, view, r, i / 60);
          CityArt.paintForeground(c3, view.size, r, i / 60);
          rec3.endRecording().dispose();
        }
        sw.stop();
        // ignore: avoid_print
        print(
          'CityArt record cost @r$r: ${(sw.elapsedMicroseconds / frames / 1000).toStringAsFixed(3)} ms/frame',
        );
      }
    });
  });

  test('binOpening sits above each bin, left to right', () {
    var lastX = -double.infinity;
    for (final b in WasteBin.values) {
      final o = CityArt.binOpening(b);
      expect(o.dx, greaterThan(lastX));
      expect(o.dy, lessThan(-40));
      lastX = o.dx;
    }
  });
}
