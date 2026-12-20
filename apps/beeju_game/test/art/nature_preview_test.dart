// Visual QA contact sheets for the nature art (trees, Dhuaan, wildlife).
//
// Renders PNGs into the scratchpad directory (or $BEEJU_ART_OUT) so the art
// can be inspected by eye. Also acts as a smoke test: every painter must run
// without throwing across its parameter range.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:beeju_game/game/art/dhuaan_art.dart';
import 'package:beeju_game/game/art/tree_art.dart';
import 'package:beeju_game/game/art/wildlife_art.dart';
import 'package:flutter_test/flutter_test.dart';

final String _outDir =
    Platform.environment['BEEJU_ART_OUT'] ??
    '/private/tmp/claude-501/s/446418810692/scratchpad/natureart';

Future<void> _sheet(
  String name,
  double w,
  double h,
  void Function(ui.Canvas c) draw, {
  double zoom = 1,
}) async {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec);
  canvas.scale(zoom);
  // ground-ish backdrop: hazy sky band over a soft park ground
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w, h),
    ui.Paint()
      ..shader = ui.Gradient.linear(ui.Offset.zero, ui.Offset(0, h), const [
        ui.Color(0xFFDCE6D2),
        ui.Color(0xFFB9C99A),
      ]),
  );
  draw(canvas);
  final pic = rec.endRecording();
  final img = await pic.toImage((w * zoom).round(), (h * zoom).round());
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  Directory(_outDir).createSync(recursive: true);
  File('$_outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void _ground(ui.Canvas c, double y, double w) {
  c.drawRect(
    ui.Rect.fromLTWH(0, y, w, 40),
    ui.Paint()..color = const ui.Color(0x22604020),
  );
}

void main() {
  testWidgets('nature art contact sheets', (tester) async {
    await tester.runAsync(() async {
      const growths = [0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0];

      // 1. growth strips per species (healthy), 1x world scale
      await _sheet('trees_growth', 1900, 1250, (c) {
        for (var si = 0; si < TreeSpecies.values.length; si++) {
          final y = 290.0 + si * 310;
          _ground(c, y - 10, 1900);
          for (var gi = 0; gi < growths.length; gi++) {
            final tv = TreeVisual(TreeSpecies.values[si], seed: si * 3 + 1)
              ..growth = growths[gi];
            tv.update(0.4);
            c.save();
            c.translate(110 + gi * 270.0, y);
            tv.render(c);
            c.restore();
          }
        }
      });

      // 2. mature species at 2x zoom
      await _sheet('trees_mature_2x', 1300, 340, zoom: 2, (c) {
        for (var si = 0; si < 4; si++) {
          final tv = TreeVisual(TreeSpecies.values[si], seed: 7 + si)
            ..growth = 4;
          tv.update(0.2);
          c.save();
          c.translate(170 + si * 320.0, 310);
          tv.render(c);
          c.restore();
        }
      });

      // 3. states: unhealthy/thirsty/glow/roots/wet/plastic/guards/bloom
      await _sheet('trees_states', 2000, 1000, (c) {
        final cases = <void Function(TreeVisual)>[
          (t) => t..health = 0.15,
          (t) => t..thirst = 1,
          (t) => t
            ..health = 0.5
            ..thirst = 0.5,
          (t) => t
            ..glow = 1
            ..rootGlow = 1,
          (t) => t
            ..wet = 1
            ..plastic = true,
          (t) => t..guard = GuardState.intact,
          (t) => t
            ..guard = GuardState.broken
            ..health = 0.4,
          (t) => t..bloom = 1,
        ];
        for (var row = 0; row < 2; row++) {
          final sp = TreeSpecies.values[row == 0 ? 0 : 1];
          final g = row == 0 ? 4.0 : 2.0;
          final y = row == 0 ? 320.0 : 900.0;
          _ground(c, y - 10, 2000);
          for (var i = 0; i < cases.length; i++) {
            final tv = TreeVisual(sp, seed: i)..growth = g;
            cases[i](tv);
            tv.update(0.7);
            c.save();
            c.translate(130 + i * 245.0, y);
            tv.render(c);
            c.restore();
          }
        }
      });

      // 4. bloom + guards per species, mature and sapling
      await _sheet('trees_bloom_guard', 1500, 700, (c) {
        for (var si = 0; si < 4; si++) {
          final tv = TreeVisual(TreeSpecies.values[si], seed: 2 + si)
            ..growth = 4
            ..bloom = 1
            ..glow = 0.6;
          tv.update(1.3);
          c.save();
          c.translate(170 + si * 370.0, 330);
          tv.render(c);
          c.restore();
          final sap = TreeVisual(TreeSpecies.values[si], seed: 2 + si)
            ..growth = 2.3
            ..health = 0.35
            ..thirst = 0.8
            ..plastic = si.isEven
            ..guard = si.isEven ? GuardState.broken : GuardState.intact;
          sap.update(0.9);
          c.save();
          c.translate(170 + si * 370.0, 640);
          sap.render(c);
          c.restore();
        }
      });

      // 5. sapling/sprout close-up 2x (species leaves readable)
      await _sheet('trees_young_2x', 1000, 230, zoom: 2, (c) {
        const gs = [0.3, 0.7, 1.0, 1.6, 2.2];
        for (var si = 0; si < 4; si++) {
          for (var gi = 0; gi < gs.length; gi++) {
            final tv = TreeVisual(TreeSpecies.values[si], seed: si)
              ..growth = gs[gi];
            tv.update(0.5);
            c.save();
            c.translate(
              40 + si * 245.0 + gi * 44.0 + (gi > 2 ? (gi - 2) * 10 : 0),
              200,
            );
            c.scale(gi < 3 ? 1 : 0.7);
            tv.render(c);
            c.restore();
          }
        }
      });

      // 6. time-lapse smoothness: fine growth steps of one tree
      await _sheet('trees_timelapse', 1900, 330, (c) {
        for (var i = 0; i < 17; i++) {
          final g = i * 0.25;
          final tv = TreeVisual(TreeSpecies.jamun, seed: 4)..growth = g;
          c.save();
          c.translate(60 + i * 110.0, 300);
          c.scale(0.8);
          tv.render(c);
          c.restore();
        }
      });

      // 7. soil patches
      await _sheet('soil_patches', 900, 300, (c) {
        final cases = [
          (0.0, 0.0, 0.0),
          (0.0, 0.0, 50.0),
          (1.0, 0.0, 50.0),
          (0.5, 1.0, 100.0),
          (0.0, 1.0, 0.0),
        ];
        for (var i = 0; i < cases.length; i++) {
          final (m, hl, r) = cases[i];
          c.save();
          c.translate(90 + i * 175.0, 150);
          SoilPatchArt.paint(
            c,
            moisture: m,
            highlight: hl,
            restoration: r,
            t: 0.4,
          );
          c.restore();
        }
      });

      // 8. Dhuaan states
      await _sheet('dhuaan_states', 2400, 1500, (c) {
        final cases = <void Function(DhuaanRig)>[
          (d) => d..rise = 1,
          (d) => d
            ..rise = 1
            ..hp = 0.4,
          (d) => d
            ..rise = 1
            ..attack = DhuaanAttack.tornado
            ..attackProgress = 0.5,
          (d) => d
            ..rise = 1
            ..attack = DhuaanAttack.tornado
            ..attackProgress = 0.8,
          (d) => d
            ..rise = 1
            ..attack = DhuaanAttack.garbageRain
            ..attackProgress = 0.55,
          (d) => d
            ..rise = 1
            ..attack = DhuaanAttack.smokeWave
            ..attackProgress = 0.8,
          (d) => d
            ..rise = 1
            ..defeat = 0.35,
          (d) => d
            ..rise = 1
            ..defeat = 0.75,
          (d) => d..rise = 0.5,
        ];
        for (var i = 0; i < cases.length; i++) {
          final d = DhuaanRig()..lookAt = const ui.Offset(-120, 300);
          cases[i](d);
          d.update(0.6);
          c.save();
          c.translate(400 + (i % 3) * 800.0, 260 + (i ~/ 3) * 480.0);
          c.scale(0.95);
          d.render(c);
          c.restore();
        }
      });

      // 9. Dhuaan hit flash + idle at 1x
      await _sheet('dhuaan_hit', 1300, 520, (c) {
        final a = DhuaanRig()..rise = 1;
        a.update(0.3);
        c.save();
        c.translate(330, 260);
        a.render(c);
        c.restore();
        final b = DhuaanRig()..rise = 1;
        b.update(0.3);
        b.hit();
        b.update(0.05);
        c.save();
        c.translate(970, 260);
        b.render(c);
        c.restore();
      });

      // 10. attack effects
      await _sheet('dhuaan_attacks', 1600, 560, (c) {
        c.save();
        c.translate(120, 470);
        DhuaanArt.paintTornado(c, 0.7);
        c.restore();
        c.save();
        c.translate(300, 470);
        DhuaanArt.paintTornado(c, 1.9, strength: 0.6);
        c.restore();
        for (var i = 0; i < 3; i++) {
          c.save();
          c.translate(480 + i * 140.0, 470);
          DhuaanArt.paintTelegraph(c, 55, [0.2, 0.6, 0.95][i], 0.5);
          DhuaanArt.paintGarbageDrop(c, 0.4 + i, fall: [0.2, 0.6, 0.95][i]);
          c.restore();
        }
        c.save();
        c.translate(1150, 470);
        DhuaanArt.paintSmokeWave(c, 360, 0.8);
        c.restore();
        c.save();
        c.translate(1150, 250);
        DhuaanArt.paintRootShield(c, 70, 1, 0.5);
        c.restore();
        c.save();
        c.translate(1430, 250);
        DhuaanArt.paintRootShield(c, 70, 0.45, 0.5);
        c.restore();
      });

      // 11. wildlife at 1x and 3x
      void wildlife(ui.Canvas c) {
        for (var i = 0; i < 4; i++) {
          c.save();
          c.translate(30 + i * 40.0, 30);
          WildlifeArt.paintBird(c, i * math.pi / 2);
          c.restore();
          c.save();
          c.translate(200 + i * 30.0, 30);
          WildlifeArt.paintButterfly(
            c,
            i * math.pi / 2,
            [
              const ui.Color(0xFFFFB13B),
              const ui.Color(0xFF65D6ED),
              const ui.Color(0xFFFF7FA8),
              const ui.Color(0xFFFFF5DA),
            ][i],
          );
          c.restore();
        }
        for (var v = 0; v < 3; v++) {
          for (var o = 0; o < 3; o++) {
            c.save();
            c.translate(30 + v * 110.0 + o * 34, 110);
            WildlifeArt.paintFlower(c, v, o / 2, 0.3);
            c.restore();
          }
        }
        for (var i = 0; i < 4; i++) {
          c.save();
          c.translate(30 + i * 40.0, 160);
          WildlifeArt.paintGrassTuft(c, i / 3, 0.4);
          c.restore();
        }
        for (var i = 0; i < 3; i++) {
          c.save();
          c.translate(210 + i * 30.0, 155);
          WildlifeArt.paintDryLeaf(c, i * 1.1);
          c.restore();
        }
      }

      await _sheet('wildlife_1x', 360, 180, wildlife);
      await _sheet('wildlife_3x', 360, 180, zoom: 3, wildlife);
    });
  });
}
