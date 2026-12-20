import 'dart:io';
import 'dart:ui' as ui;

import 'package:beeju_shared/beeju_shared.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders every Beeju state and every item. Doubles as a smoke test; set
/// BEEJU_ART_OUT (a directory) to also write the contact sheet as a PNG.
void main() {
  test('art contact sheet renders', () async {
    const cell = 150.0;
    final states = BeejuState.values;
    final cols = 8;
    final rows = (states.length / cols).ceil() + 3;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(
      ui.Rect.fromLTWH(0, 0, cell * cols, cell * rows),
      ui.Paint()..color = const ui.Color(0xFFBCE8AA),
    );
    for (var i = 0; i < states.length; i++) {
      final rig = BeejuRig()
        ..awaken = states[i] == BeejuState.seed ? 0.7 : 1
        ..backpackWater = 0.6
        ..health = states[i] == BeejuState.exhausted ? 0.2 : 1
        ..velocity = switch (states[i]) {
          BeejuState.walk || BeejuState.carry => const ui.Offset(120, 0),
          BeejuState.run => const ui.Offset(300, 0),
          _ => ui.Offset.zero,
        }
        ..carrying = states[i] == BeejuState.carry
        ..pour = states[i] == BeejuState.pour ? 1 : 0
        ..charge = states[i] == BeejuState.charge ? 0.8 : 0;
      rig.play(states[i]);
      for (var k = 0; k < 20; k++) {
        rig.update(0.016);
      }
      c.save();
      c.translate((i % cols) * cell + cell / 2, (i ~/ cols) * cell + cell - 20);
      rig.render(c, scale: 1.1);
      c.restore();
    }
    final y0 = ((states.length / cols).ceil()) * cell;
    for (var i = 0; i < WasteKind.values.length; i++) {
      c.save();
      c.translate(40 + (i % 8) * cell, y0 + 50 + (i ~/ 8) * 90);
      ItemArt.paintWaste(c, WasteKind.values[i], 64);
      c.restore();
    }
    for (var i = 0; i < WasteBin.values.length; i++) {
      c.save();
      c.translate(40 + i * 110.0, y0 + cell * 2 + 30);
      ItemArt.paintBinIcon(c, WasteBin.values[i], 64);
      c.restore();
    }
    c.save();
    c.translate(520, y0 + cell * 2 + 30);
    ItemArt.paintSeed(c, 64, crack: 0.6);
    c.translate(110, 0);
    ItemArt.paintHeart(c, 64, pulse: 0.5);
    c.translate(110, 0);
    ItemArt.paintCompost(c, 64);
    c.restore();
    final img = await rec.endRecording().toImage(
      (cell * cols).toInt(),
      (cell * rows).toInt(),
    );
    final out = Platform.environment['BEEJU_ART_OUT'];
    if (out != null) {
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/art_sheet.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
    expect(img.width, greaterThan(0));
  });
}
