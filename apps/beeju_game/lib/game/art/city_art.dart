import 'dart:math' as math;
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

import 'city/apartments_layer.dart';
import 'city/city_util.dart';
import 'city/foreground_art.dart';
import 'city/ground_layer.dart';
import 'city/lake_art.dart';
import 'city/props_art.dart';
import 'city/railway_layer.dart';
import 'city/shops_layer.dart';
import 'city/sky_layer.dart';
import 'city/station_art.dart';

/// The city of Upwan Valley: backdrop, ground and props.
/// See WorldLayout for coordinates. [restoration] is 0..100 everywhere.
///
/// Performance model: all static geometry is recorded once into cached
/// Pictures (chunked + culled against the view); per frame we lerp a few
/// colours, draw cached Paths, and animate cheap overlays. The only clip
/// with a complex path is the grass reveal in [paintGround]; there is no
/// saveLayer anywhere.
class CityArt {
  CityArt._();

  /// Camera centre at which the parallax layers line up as designed.
  static const Offset parallaxReference = Offset(1200, 200);

  /// Parallax factors (0 = moves with the world, 1 = fixed to the camera).
  static const double fSky = 0.92;
  static const double fHills = 0.75;
  static const double fTowers = 0.6;
  static const double fRail = 0.45;
  static const double fBack = 0.3;
  static const double fFront = 0.16;

  /// World-space offset applied to a layer with parallax factor [f].
  /// Horizontal parallax is full strength; vertical parallax is gentle and
  /// clamped so the skyline stays where an intro/outro camera expects it.
  static Offset parallaxShift(Offset camera, double f) => Offset(
    (camera.dx - parallaxReference.dx) * f,
    ((camera.dy - parallaxReference.dy) * f * 0.2).clamp(-120.0, 120.0),
  );

  /// Builds every cached Picture/Path up front (call once during loading to
  /// avoid a first-frame hitch). Safe to call repeatedly.
  static void warmUp() {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    const view = Rect.fromLTRB(-600, -1200, 3000, 1400);
    paintBackdrop(c, view, parallaxReference, 50, 0);
    paintGround(c, view, 50, 0);
    paintLake(c, const Rect.fromLTWH(110, 820, 660, 420), 0.5, 0, const []);
    paintTaxi(c, 0);
    paintHandPump(c, 0.5, 0.5, 0);
    paintCollectionStation(c, const [0, 0, 0, 0], null, 0);
    paintCompost(c, 0.5, 0.5, 0);
    paintStreetLamp(c, 50, 0);
    paintBench(c);
    paintForeground(c, const Size(1500, 850), 50, 0);
    rec.endRecording().dispose();
  }

  /// Everything above the ground plane (world y < 0) and the sky: sky
  /// gradient, sun/haze, clouds, far railway with a passing local train,
  /// apartment blocks with rooftop water tanks, roadside shops.
  /// [view] is the visible world rect; [camera] the camera centre (for
  /// parallax). Must cover x -600..3000 and y up to -1200.
  static void paintBackdrop(
    Canvas canvas,
    Rect view,
    Offset camera,
    double restoration,
    double t,
  ) {
    if (view.top > 2) return;
    final r = clamp01(restoration / 100);
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        view.left - 2,
        view.top - 2,
        view.right + 2,
        math.min(view.bottom, 2),
      ),
    );

    // Sky, sun, clouds, birds and kites.
    var s = parallaxShift(camera, fSky);
    SkyLayer.paintSky(canvas, view, r, s);
    canvas.save();
    canvas.translate(s.dx, s.dy);
    final lv = view.shift(-s);
    SkyLayer.paintSun(canvas, r, t);
    SkyLayer.paintClouds(canvas, lv, r, t);
    SkyLayer.paintBirds(canvas, lv, r, t);
    canvas.restore();

    // Far hills.
    s = parallaxShift(camera, fHills);
    _layer(canvas, view, s, (lv) {
      SkyLayer.paintHills(canvas, r);
      SkyLayer.paintHaze(
        canvas,
        Rect.fromLTRB(lv.left, -760, lv.right, math.max(lv.bottom, 0)),
        r,
        0.75,
      );
    });

    // Hazy tower skyline + factory chimneys.
    s = parallaxShift(camera, fTowers);
    _layer(canvas, view, s, (lv) {
      SkyLayer.paintTowers(canvas, r);
      SkyLayer.paintChimneySmoke(canvas, lv, r, t);
      SkyLayer.paintHaze(
        canvas,
        Rect.fromLTRB(lv.left, -900, lv.right, math.max(lv.bottom, 0)),
        r,
        0.55,
      );
    });

    // Kites fly in front of the distant towers.
    s = parallaxShift(camera, fSky);
    _layer(canvas, view, s, (lv) => SkyLayer.paintKites(canvas, lv, r, t));

    // Elevated railway + local train.
    s = parallaxShift(camera, fRail);
    _layer(canvas, view, s, (lv) {
      RailwayLayer.paintViaduct(canvas, lv);
      RailwayLayer.paintTrain(canvas, lv, t);
      SkyLayer.paintHaze(
        canvas,
        Rect.fromLTRB(lv.left, -600, lv.right, math.max(lv.bottom, 0)),
        r,
        0.4,
      );
    });

    // Back row: older blocks and chawls.
    s = parallaxShift(camera, fBack);
    _layer(canvas, view, s, (lv) {
      ApartmentsLayer.paintBackRow(canvas, lv);
      SkyLayer.paintHaze(
        canvas,
        Rect.fromLTRB(lv.left, -560, lv.right, math.max(lv.bottom, 0)),
        r,
        0.25,
      );
    });

    // Front row: society blocks with balcony gardens.
    s = parallaxShift(camera, fFront);
    _layer(canvas, view, s, (lv) {
      ApartmentsLayer.paintFrontRow(canvas, lv);
      ApartmentsLayer.paintGreenery(canvas, lv, r, t);
      SkyLayer.paintHaze(
        canvas,
        Rect.fromLTRB(lv.left, -480, lv.right, math.max(lv.bottom, 0)),
        r,
        0.1,
      );
    });

    // Roadside shops (no parallax: they sit on the road edge).
    ShopsLayer.paintShops(canvas, view);
    ShopsLayer.paintPolesAndLife(canvas, view, r, t);
    SkyLayer.paintHaze(
      canvas,
      Rect.fromLTRB(view.left, -260, view.right, 2),
      r,
      0.0,
    );
    // Golden-hour warmth once the air is clean.
    if (r > 0.5) {
      canvas.drawRect(
        Rect.fromLTRB(view.left, view.top, view.right, 2),
        Paint()
          ..color = withA(
            const Color(0xFFFFC870),
            0.08 * smoothstep(0.5, 1, r),
          ),
      );
    }
    canvas.restore();
  }

  static void _layer(
    Canvas canvas,
    Rect view,
    Offset s,
    void Function(Rect layerView) draw,
  ) {
    canvas.save();
    canvas.translate(s.dx, s.dy);
    draw(view.shift(-s));
    canvas.restore();
  }

  /// The ground plane x -400..2800, y 0..1400: road + footpath + park
  /// ground (cracked dry soil → lush grass), paths, cloud shadows.
  static void paintGround(
    Canvas canvas,
    Rect view,
    double restoration,
    double t,
  ) {
    GroundLayer.paint(canvas, view, clamp01(restoration / 100), t);
  }

  /// The lake (ellipse in [rect]); [pollution] 1 = murky purple-brown with
  /// floating trash, 0 = clean sparkling blue. [ripples] are (centre, age 0..1).
  static void paintLake(
    Canvas canvas,
    Rect rect,
    double pollution,
    double t,
    List<(Offset, double)> ripples,
  ) {
    LakeArt.paint(canvas, rect, pollution, t, ripples);
  }

  /// Black-and-yellow taxi, ~150 long, origin = bottom centre.
  /// [wheelPhase] is the wheel rotation angle in radians.
  static void paintTaxi(
    Canvas canvas,
    double wheelPhase, {
    bool facingLeft = false,
  }) {
    PropsArt.paintTaxi(canvas, wheelPhase, facingLeft: facingLeft);
  }

  /// Hand pump, ~110 tall (handle raised), origin = bottom centre of its
  /// platform. [pump] 0..1 handle stroke, [flow] 0..1 water.
  static void paintHandPump(Canvas canvas, double pump, double flow, double t) {
    PropsArt.paintHandPump(canvas, pump, flow, t);
  }

  /// Where the pump's water lands (bucket mouth), relative to its origin.
  static const Offset handPumpSpout = Offset(31, -46);

  /// Four bins in WasteBin order with icons + labels. [bounce] per bin
  /// 0..1 reaction, [highlight] glows one bin (wrong answer hint).
  static void paintCollectionStation(
    Canvas canvas,
    List<double> bounce,
    WasteBin? highlight,
    double t,
  ) {
    StationArt.paint(canvas, bounce, highlight, t);
  }

  /// Where an item should land for [bin], relative to the station origin.
  static Offset binOpening(WasteBin bin) => StationArt.opening(bin);

  /// Compost heap, [fill] 0..1 grows with wet waste, [glow] seeds ready.
  static void paintCompost(Canvas canvas, double fill, double glow, double t) {
    PropsArt.paintCompost(canvas, fill, glow, t);
  }

  /// Street lamp ~225 tall, origin = base. Warm glow at high restoration.
  static void paintStreetLamp(Canvas canvas, double restoration, double t) {
    PropsArt.paintStreetLamp(canvas, restoration, t);
  }

  /// Park bench ~104 wide, origin = bottom centre.
  static void paintBench(Canvas canvas) => PropsArt.paintBench(canvas);

  /// Screen-space framing foliage at the bottom corners (subtle).
  static void paintForeground(
    Canvas canvas,
    Size screen,
    double restoration,
    double t,
  ) {
    ForegroundArt.paint(canvas, screen, restoration, t);
  }
}
