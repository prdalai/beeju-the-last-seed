import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:beeju_shared/beeju_shared.dart';

enum TreeSpecies { neem, mango, jamun, apta }

enum GuardState { none, intact, broken }

/// Growth stage names for continuous growth 0..4.
const treeStageNames = [
  'Seed',
  'Sprout',
  'Sapling',
  'Young tree',
  'Mature tree',
];

// ---------------------------------------------------------------------------
// small math helpers
// ---------------------------------------------------------------------------

double _c01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double _ss(double a, double b, double x) {
  final t = _c01((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

double _easeOut(double t) {
  final u = 1 - _c01(t);
  return 1 - u * u * u;
}

double _hash(int i) {
  final v = math.sin(i * 12.9898 + 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

// ---------------------------------------------------------------------------
// species definitions
// ---------------------------------------------------------------------------

class _Spec {
  const _Spec({
    required this.trunkLen,
    required this.trunkW,
    required this.cy,
    required this.rx,
    required this.ry,
    required this.rMin,
    required this.rMax,
    required this.count,
    required this.minDist,
    required this.flatBottom,
    required this.mains,
    required this.attachLo,
    required this.bend,
    required this.bark,
    required this.barkLight,
    required this.barkDark,
    required this.leafLight,
    required this.leafBase,
    required this.leafDark,
    required this.seedColor,
    required this.clumpSquash,
    required this.gravity,
  });

  final double trunkLen, trunkW, cy, rx, ry, rMin, rMax;
  final int count;
  final double minDist, flatBottom;
  final int mains;
  final double attachLo, bend;
  final Color bark, barkLight, barkDark;
  final Color leafLight, leafBase, leafDark;
  final Color seedColor;
  final double clumpSquash;
  final double gravity;
}

const _specs = <TreeSpecies, _Spec>{
  TreeSpecies.neem: _Spec(
    trunkLen: 112,
    trunkW: 17,
    cy: -176,
    rx: 100,
    ry: 52,
    rMin: 26,
    rMax: 34,
    count: 16,
    minDist: 34,
    flatBottom: 0.55,
    mains: 4,
    attachLo: 0.62,
    bend: 0.10,
    bark: Color(0xFF6E5E52),
    barkLight: Color(0xFF978877),
    barkDark: Color(0xFF473A31),
    leafLight: Color(0xFFA6D65A),
    leafBase: Color(0xFF5E9E3A),
    leafDark: Color(0xFF235C2E),
    seedColor: Color(0xFFC2AE52),
    clumpSquash: 0.92,
    gravity: 0.3,
  ),
  TreeSpecies.mango: _Spec(
    trunkLen: 74,
    trunkW: 25,
    cy: -152,
    rx: 132,
    ry: 58,
    rMin: 34,
    rMax: 44,
    count: 21,
    minDist: 29,
    flatBottom: 0.45,
    mains: 5,
    attachLo: 0.72,
    bend: 0.14,
    bark: Color(0xFF5C4030),
    barkLight: Color(0xFF80604A),
    barkDark: Color(0xFF3A281D),
    leafLight: Color(0xFF5FA04C),
    leafBase: Color(0xFF2C6B3A),
    leafDark: Color(0xFF12402A),
    seedColor: Color(0xFFD2B287),
    clumpSquash: 0.86,
    gravity: 0.6,
  ),
  TreeSpecies.jamun: _Spec(
    trunkLen: 128,
    trunkW: 15,
    cy: -186,
    rx: 76,
    ry: 62,
    rMin: 29,
    rMax: 37,
    count: 16,
    minDist: 27,
    flatBottom: 0.62,
    mains: 3,
    attachLo: 0.7,
    bend: 0.06,
    bark: Color(0xFFBDB3A2),
    barkLight: Color(0xFFDDD5C5),
    barkDark: Color(0xFF8C8172),
    leafLight: Color(0xFF8FCC63),
    leafBase: Color(0xFF3D8C46),
    leafDark: Color(0xFF175233),
    seedColor: Color(0xFF5A2E62),
    clumpSquash: 0.95,
    gravity: 0.15,
  ),
  TreeSpecies.apta: _Spec(
    trunkLen: 80,
    trunkW: 14,
    cy: -150,
    rx: 132,
    ry: 38,
    rMin: 26,
    rMax: 33,
    count: 15,
    minDist: 31,
    flatBottom: 0.7,
    mains: 4,
    attachLo: 0.6,
    bend: 0.28,
    bark: Color(0xFF7C5B40),
    barkLight: Color(0xFFA27F5A),
    barkDark: Color(0xFF52392A),
    leafLight: Color(0xFFC6E173),
    leafBase: Color(0xFF7DB245),
    leafDark: Color(0xFF3C6C2C),
    seedColor: Color(0xFF6E4A2E),
    clumpSquash: 0.8,
    gravity: 0.35,
  ),
};

const _dryLight = Color(0xFFD4BE72);
const _dryBase = Color(0xFFA48A48);
const _dryDark = Color(0xFF5E4A2A);
const _stemGreen = Color(0xFF6FA83E);
const _stemGreenDark = Color(0xFF3F7A2E);

// ---------------------------------------------------------------------------
// leaf outlines (unit length along +x, base at origin)
// ---------------------------------------------------------------------------

List<Offset> _profileLeaf(double w, double power, {double curve = 0}) {
  const n = 9;
  final top = <Offset>[];
  final bottom = <Offset>[];
  for (var i = 0; i <= n; i++) {
    final t = i / n;
    final f = w * math.pow(math.sin(math.pi * math.pow(t, power)), 0.85);
    final cy = curve * t * t;
    top.add(Offset(t, cy - f));
    bottom.add(Offset(t, cy + f));
  }
  return [...top, ...bottom.reversed.skip(1).take(n - 1)];
}

const _aptaLeaf = <Offset>[
  Offset(0, 0),
  Offset(0.06, -0.2),
  Offset(0.2, -0.4),
  Offset(0.4, -0.5),
  Offset(0.6, -0.48),
  Offset(0.78, -0.37),
  Offset(0.9, -0.2),
  Offset(0.86, -0.07),
  Offset(0.72, 0),
  Offset(0.86, 0.07),
  Offset(0.9, 0.2),
  Offset(0.78, 0.37),
  Offset(0.6, 0.48),
  Offset(0.4, 0.5),
  Offset(0.2, 0.4),
  Offset(0.06, 0.2),
];

final _mangoLeaf = _profileLeaf(0.15, 0.8, curve: 0.06);
final _jamunLeaf = _profileLeaf(0.3, 0.95);
final _neemLeaflet = _profileLeaf(0.17, 0.7, curve: 0.18);
final _cotyledon = _profileLeaf(0.42, 1.0);

void _addShape(
  Path p,
  List<Offset> pts,
  Offset base,
  double ang,
  double len, [
  double widthScale = 1,
]) {
  final c = math.cos(ang), s = math.sin(ang);
  final out = List<Offset>.generate(pts.length, (i) {
    final x = pts[i].dx * len;
    final y = pts[i].dy * len * widthScale;
    return Offset(base.dx + x * c - y * s, base.dy + x * s + y * c);
  });
  p.addPolygon(out, true);
}

/// A neem sprig: rachis with paired serrated leaflets.
void _addNeemSprig(
  Path p,
  Offset base,
  double ang,
  double len, {
  int pairs = 5,
  Path? light,
}) {
  final c = math.cos(ang), s = math.sin(ang);
  Offset tr(double x, double y) =>
      Offset(base.dx + x * c - y * s, base.dy + x * s + y * c);
  final rw = len * 0.022;
  p.addPolygon([
    tr(0, -rw),
    tr(len, -rw * 0.4),
    tr(len, rw * 0.4),
    tr(0, rw),
  ], true);
  for (var k = 0; k < pairs; k++) {
    final t = 0.16 + k * (0.78 / pairs);
    final ll = len * 0.36 * (1 - 0.35 * t);
    final at = tr(len * t, 0);
    for (final side in const [-1.0, 1.0]) {
      final la = ang + side * 0.95;
      _addShape(p, _neemLeaflet, at, la, ll, side);
      if (light != null && side < 0) {
        _addShape(light, _neemLeaflet, at, la, ll * 0.92, side * 0.6);
      }
    }
  }
  _addShape(p, _neemLeaflet, tr(len * 0.96, 0), ang, len * 0.3);
}

void _addSpeciesLeaf(
  Path p,
  TreeSpecies sp,
  Offset base,
  double ang,
  double len, {
  Path? light,
}) {
  switch (sp) {
    case TreeSpecies.neem:
      _addNeemSprig(p, base, ang, len, light: light);
    case TreeSpecies.mango:
      _addShape(p, _mangoLeaf, base, ang, len);
      if (light != null) _addShape(light, _mangoLeaf, base, ang, len, -0.45);
    case TreeSpecies.jamun:
      _addShape(p, _jamunLeaf, base, ang, len);
      if (light != null) _addShape(light, _jamunLeaf, base, ang, len, -0.5);
    case TreeSpecies.apta:
      _addShape(p, _aptaLeaf, base, ang, len);
      if (light != null) {
        // upper lobe only
        _addShape(light, _aptaLeaf.sublist(0, 9), base, ang, len * 0.97);
      }
  }
}

// ---------------------------------------------------------------------------
// foliage clump geometry (unit radius), shared per species variant
// ---------------------------------------------------------------------------

class _ClumpGeo {
  _ClumpGeo(
    this.body,
    this.extra,
    this.light,
    this.shade,
    this.accent,
    this.fruit,
    this.flowers,
  );

  /// Blob + always-present leaves.
  final Path body;

  /// Leaves that thin out when the tree is unhealthy.
  final Path extra;

  /// Lit surface leaves (top-left).
  final Path light;

  /// Shaded surface leaves (bottom-right).
  final Path shade;

  /// Species accent (mango copper flush, jamun gloss).
  final Path accent;

  /// Hanging fruit anchors (lower half), unit coords.
  final List<Offset> fruit;

  /// Flower anchors (all over), unit coords.
  final List<Offset> flowers;
}

final _clumpCache = <TreeSpecies, List<_ClumpGeo>>{};

List<_ClumpGeo> _clumpsFor(TreeSpecies sp) => _clumpCache.putIfAbsent(
  sp,
  () => [for (var v = 0; v < 4; v++) _buildClump(sp, v)],
);

_ClumpGeo _buildClump(TreeSpecies sp, int v) {
  final rnd = math.Random(4001 + sp.index * 97 + v * 13);
  double r(double a, double b) => a + rnd.nextDouble() * (b - a);
  final spec = _specs[sp]!;
  final body = Path()..fillType = PathFillType.nonZero;
  final extra = Path();
  final light = Path();
  final shade = Path();
  final accent = Path();

  // organic blob
  body.addOval(Rect.fromCircle(center: const Offset(0, 0.04), radius: 0.66));
  const lobes = 6;
  for (var i = 0; i < lobes; i++) {
    final a = -math.pi / 2 + i * 2 * math.pi / lobes + r(-0.3, 0.3);
    final d = r(0.3, 0.42);
    body.addOval(
      Rect.fromCircle(
        center: Offset(math.cos(a) * d, math.sin(a) * d * 0.88),
        radius: r(0.36, 0.48),
      ),
    );
  }

  final (count, len) = switch (sp) {
    TreeSpecies.neem => (15, 0.56),
    TreeSpecies.mango => (17, 0.62),
    TreeSpecies.jamun => (19, 0.4),
    TreeSpecies.apta => (17, 0.38),
  };
  for (var i = 0; i < count; i++) {
    final a = -math.pi / 2 + i * 2 * math.pi / count + r(-0.18, 0.18);
    final d = r(0.5, 0.72);
    final base = Offset(math.cos(a) * d, math.sin(a) * d * 0.9);
    // bend outward-facing leaves towards the ground
    var ang = a + r(-0.25, 0.25);
    final down = math.pi / 2;
    var diff = down - ang;
    while (diff > math.pi) {
      diff -= 2 * math.pi;
    }
    while (diff < -math.pi) {
      diff += 2 * math.pi;
    }
    ang += diff * spec.gravity * (math.sin(a) > -0.3 ? 1 : 0.4);
    final l = len * r(0.8, 1.15);
    final roll = rnd.nextDouble();
    final target = roll < 0.6 ? body : extra;
    _addSpeciesLeaf(target, sp, base, ang, l);
    // mango: copper new-leaf flush at the top of the rosette
    if (sp == TreeSpecies.mango &&
        math.sin(a) < -0.6 &&
        rnd.nextDouble() < 0.6) {
      _addShape(accent, _mangoLeaf, base, ang, l * 0.85);
    }
  }

  // surface texture leaves
  final surfLen = len * 0.75;
  for (var i = 0; i < 7; i++) {
    final base = Offset(r(-0.55, 0.1), r(-0.6, -0.05));
    final ang = r(0.2, 1.9);
    final lp = Path();
    _addSpeciesLeaf(lp, sp, base, ang, surfLen * r(0.8, 1.1));
    light.addPath(lp, Offset.zero);
    if (sp == TreeSpecies.jamun && i < 5) {
      // glossy specular dot
      final c = base + Offset.fromDirection(ang, surfLen * 0.45);
      accent.addOval(
        Rect.fromCenter(
          center: c + const Offset(-0.02, -0.03),
          width: 0.12,
          height: 0.05,
        ),
      );
    }
  }
  for (var i = 0; i < 6; i++) {
    final base = Offset(r(-0.1, 0.5), r(0.05, 0.5));
    final ang = r(0.6, 2.6);
    _addSpeciesLeaf(shade, sp, base, ang, surfLen * r(0.8, 1.1));
  }

  final fruit = <Offset>[
    for (var i = 0; i < 4; i++)
      Offset.fromDirection(r(0.25, 2.9), r(0.5, 0.78)),
  ];
  final flowers = <Offset>[
    for (var i = 0; i < 7; i++)
      Offset.fromDirection(r(-math.pi, math.pi), r(0.25, 0.85)),
  ];
  return _ClumpGeo(body, extra, light, shade, accent, fruit, flowers);
}

// ---------------------------------------------------------------------------
// skeleton
// ---------------------------------------------------------------------------

class _Branch {
  _Branch({
    required this.parent,
    required this.frac,
    required this.fullStart,
    required this.fullEnd,
    required this.bend,
    required this.w0,
    required this.w1,
    required this.birth,
    required this.dur,
  });

  final int parent;
  final double frac;
  final Offset fullStart, fullEnd;
  final double bend, w0, w1, birth, dur;

  // current (rebuilt with growth)
  Offset s = Offset.zero, c = Offset.zero, e = Offset.zero;
  double cw0 = 0, cw1 = 0, grown = 0;

  Offset at(double t) {
    final u = 1 - t;
    return s * (u * u) + c * (2 * u * t) + e * (t * t);
  }

  Offset tangent(double t) {
    final d = (c - s) * (2 * (1 - t)) + (e - c) * (2 * t);
    final l = d.distance;
    return l < 1e-6 ? const Offset(0, -1) : d / l;
  }
}

class _Clump {
  _Clump({
    required this.branch,
    required this.offset,
    required this.r,
    required this.birth,
    required this.dur,
    required this.geo,
    required this.back,
    required this.phase,
    required this.vis,
    required this.flip,
    required this.order,
  });

  final int branch;
  final Offset offset;
  final double r, birth, dur;
  final _ClumpGeo geo;
  final bool back;
  final double phase, vis;
  final bool flip;
  final double order;

  // current
  Offset pos = Offset.zero;
  double grown = 0;
}

class _JuvLeaf {
  _JuvLeaf(this.frac, this.side, this.birth, this.size, this.tilt);
  final double frac, side, birth, size, tilt;
}

/// Per-tree procedural visual. The game sets the public fields every frame
/// and calls [update] + [render]. Origin = trunk base on the ground.
/// A mature tree (growth 4) is ~260 units tall; a sprout ~30.
class TreeVisual {
  TreeVisual(this.species, {this.seed = 0}) {
    _buildSkeleton();
  }

  final TreeSpecies species;

  /// Deterministic variation seed (branch angles, leaf placement).
  final int seed;

  /// 0 seed, 1 sprout, 2 sapling, 3 young tree, 4 mature. Continuous; the
  /// renderer must interpolate smoothly (branches extend, leaves unfold).
  double growth = 0;

  /// 0..1. Low health = sparse, brownish, drooping leaves.
  double health = 1;

  /// 0..1. High thirst = drooping leaves (the game draws the water icon).
  double thirst = 0;

  /// 0..1 soft golden glow for healthy, cared-for trees.
  double glow = 0;

  /// 0..1 roots glowing beneath the soil (watering, planting, final attack).
  double rootGlow = 0;

  /// 0..1 soil darkness around the base (recently watered).
  double wet = 0;

  /// Plastic tangled around the roots (a phase 3 hazard).
  bool plastic = false;

  GuardState guard = GuardState.none;

  /// 0..1 flowers / fruit for the victory celebration.
  double bloom = 0;

  /// Seconds of accumulated animation time (advanced by [update]).
  double time = 0;

  double _wind = 0.3;

  /// World-space height of the tree's top at the current growth (for
  /// anchoring UI such as the thirst icon above the crown).
  double get currentHeight => _topY * _scaleFor(growth.clamp(0, 4));

  /// World-space approximate crown radius at the current growth.
  double get crownRadius =>
      math.max(10, _crownHalfW * _scaleFor(growth.clamp(0, 4)));

  late final _Spec _spec = _specs[species]!;
  final List<_Branch> _branches = [];
  final List<_Clump> _clumps = [];
  final List<_Clump> _backClumps = [];
  final List<_Clump> _frontClumps = [];
  final List<_JuvLeaf> _juv = [];
  late final double _phase;

  double _builtG = -1;
  final Path _wood = Path();
  final Path _woodLight = Path();
  final Path _woodDark = Path();
  final Path _bark = Path();
  double _crownHalfW = 10;
  double _crownCx = 0;
  double _crownCy = -20;
  double _topY = 20;

  Path? _rootPath;
  List<PathMetric>? _rootMetrics;

  final Float64List _skew = Float64List(16);

  static final Paint _p = Paint()..isAntiAlias = true;
  static final Paint _sp = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void update(double dt, {double wind = 0.3}) {
    time += dt;
    _wind += (wind - _wind) * _c01(dt * 2);
  }

  // -------------------------------------------------------------------------
  // build
  // -------------------------------------------------------------------------

  void _buildSkeleton() {
    final rnd = math.Random(seed * 7919 + species.index * 131 + 17);
    double r(double a, double b) => a + rnd.nextDouble() * (b - a);
    _phase = r(0, math.pi * 2);
    final sp = _spec;

    // trunk
    final lean = r(-10, 10);
    final trunkTop = Offset(lean, -sp.trunkLen);
    _branches.add(
      _Branch(
        parent: -1,
        frac: 0,
        fullStart: Offset.zero,
        fullEnd: trunkTop,
        bend: sp.bend * (rnd.nextBool() ? 1 : -1) * 0.6,
        w0: sp.trunkW,
        w1: sp.trunkW * 0.62,
        birth: 0.3,
        dur: 0.75,
      ),
    );

    // clump centres inside the crown envelope
    final centre = Offset(lean * 1.3, sp.cy);
    final pts = <Offset>[];
    final radii = <double>[];
    var tries = 0;
    while (pts.length < sp.count && tries < 3000) {
      tries++;
      final a = r(0, math.pi * 2);
      final d = math.sqrt(r(0.05, 1));
      final p = Offset(
        centre.dx + math.cos(a) * d * sp.rx,
        centre.dy + math.sin(a) * d * sp.ry,
      );
      if (p.dy > centre.dy + sp.ry * sp.flatBottom) continue;
      var ok = true;
      for (final q in pts) {
        if ((q - p).distance < sp.minDist) {
          ok = false;
          break;
        }
      }
      if (!ok) continue;
      pts.add(p);
      radii.add(r(sp.rMin, sp.rMax));
    }

    // main branches by sector
    final mains = sp.mains;
    final groups = List.generate(mains, (_) => <int>[]);
    for (var i = 0; i < pts.length; i++) {
      final v = pts[i] - trunkTop;
      // angle from straight up, -pi..pi -> 0..mains
      final a = math.atan2(v.dx, -v.dy).clamp(-1.6, 1.6);
      final k = (((a + 1.6) / 3.2) * mains).floor().clamp(0, mains - 1);
      groups[k].add(i);
    }
    final mainIdx = <int>[];
    for (var k = 0; k < mains; k++) {
      final g = groups[k];
      if (g.isEmpty) {
        mainIdx.add(-1);
        continue;
      }
      var sum = Offset.zero;
      for (final i in g) {
        sum += pts[i];
      }
      final cen = sum / g.length.toDouble();
      final side = (k + 0.5) / mains - 0.5; // -0.5..0.5
      final frac = _lerp(sp.attachLo, 0.98, 1 - side.abs() * 2 * r(0.6, 1));
      final start = Offset(lean * frac, -sp.trunkLen * frac);
      final end = Offset.lerp(start, cen, 0.78)!;
      mainIdx.add(_branches.length);
      _branches.add(
        _Branch(
          parent: 0,
          frac: frac,
          fullStart: start,
          fullEnd: end,
          bend: r(-0.12, 0.12) + (side < 0 ? 0.1 : -0.1),
          w0: sp.trunkW * r(0.5, 0.6),
          w1: sp.trunkW * 0.28,
          birth: 1.95 + k * 0.06 + r(0, 0.1),
          dur: 1.0,
        ),
      );
    }

    final geos = _clumpsFor(species);
    for (var k = 0; k < mains; k++) {
      final bi = mainIdx[k];
      if (bi < 0) continue;
      final mb = _branches[bi];
      for (final i in groups[k]) {
        final f = r(0.45, 1.0);
        final from = Offset.lerp(mb.fullStart, mb.fullEnd, f)!;
        final to = Offset.lerp(from, pts[i], 0.85)!;
        final subIdx = _branches.length;
        final sb = _Branch(
          parent: bi,
          frac: f,
          fullStart: from,
          fullEnd: to,
          bend: r(-0.2, 0.2),
          w0: mb.w0 * 0.5,
          w1: mb.w0 * 0.2,
          birth: mb.birth + 0.1 + r(0, 0.15),
          dur: 0.9,
        );
        _branches.add(sb);
        _clumps.add(
          _Clump(
            branch: subIdx,
            offset: pts[i] - to,
            r: radii[i],
            birth:
                sb.birth +
                0.05 +
                0.5 * _c01((pts[i] - trunkTop).distance / (sp.rx + sp.ry)),
            dur: 0.9,
            geo: geos[rnd.nextInt(geos.length)],
            back: rnd.nextDouble() < 0.28 && pts[i].dy < centre.dy + 10,
            phase: r(0, math.pi * 2),
            vis: r(0.2, 0.95),
            flip: rnd.nextBool(),
            order: pts[i].dy + r(-14, 14),
          ),
        );
      }
    }
    for (final c in _clumps) {
      (c.back ? _backClumps : _frontClumps).add(c);
    }
    // lower clumps first, upper clumps overlap them
    _backClumps.sort((a, b) => b.order.compareTo(a.order));
    _frontClumps.sort((a, b) => b.order.compareTo(a.order));

    // juvenile leaves along the stem (sprout + sapling)
    const n = 7;
    for (var i = 0; i < n; i++) {
      _juv.add(
        _JuvLeaf(
          0.42 + i * 0.09,
          i.isEven ? -1 : 1,
          0.85 + i * 0.19,
          r(0.9, 1.1),
          r(-0.15, 0.15),
        ),
      );
    }
  }

  static double _scaleFor(double g) {
    const k = [0.22, 0.28, 0.58, 0.82, 1.0];
    if (g <= 0) return k[0];
    if (g >= 4) return k[4];
    final i = g.floor();
    return _lerp(k[i], k[i + 1], g - i);
  }

  void _ensureBuilt(double g) {
    if ((g - _builtG).abs() < 0.002) return;
    _builtG = g;
    final thick = _lerp(0.42, 1, _ss(1, 4, g));
    for (final b in _branches) {
      b.grown = _easeOut((g - b.birth) / b.dur);
      if (b.parent < 0) {
        b.s = b.fullStart;
      } else {
        final p = _branches[b.parent];
        // attach along the parent's *current* length
        b.s = p.at(b.frac.clamp(0, 1));
      }
      final d = b.fullEnd - b.fullStart;
      b.e = b.s + d * b.grown;
      final mid = (b.s + b.e) / 2;
      final len = (b.e - b.s).distance;
      final dir = len < 1e-6 ? const Offset(0, -1) : (b.e - b.s) / len;
      b.c = mid + Offset(-dir.dy, dir.dx) * (b.bend * len);
      final wg = b.parent < 0 ? math.pow(b.grown, 0.6).toDouble() : b.grown;
      b.cw0 = b.w0 * wg * thick;
      b.cw1 = b.w1 * wg * thick;
    }

    var minX = 1e9, maxX = -1e9, minY = 0.0;
    var sumX = 0.0, sumY = 0.0, sw = 0.0;
    for (final c in _clumps) {
      c.grown = _easeOut((g - c.birth) / c.dur);
      final b = _branches[c.branch];
      c.pos = b.e + c.offset * c.grown;
      if (c.grown > 0.01) {
        final rr = c.r * c.grown;
        minX = math.min(minX, c.pos.dx - rr);
        maxX = math.max(maxX, c.pos.dx + rr);
        minY = math.min(minY, c.pos.dy - rr);
        sumX += c.pos.dx * c.grown;
        sumY += c.pos.dy * c.grown;
        sw += c.grown;
      }
    }
    final trunk = _branches[0];
    final top = trunk.e;
    if (sw > 0) {
      _crownHalfW = math.max((maxX - minX) / 2, 14);
      _crownCx = (minX + maxX) / 2;
      _crownCy = sumY / sw;
      _topY = -math.min(minY, top.dy - 40);
    } else {
      _crownHalfW = 22 + 10 * _ss(1, 2.5, g);
      _crownCx = top.dx;
      _crownCy = top.dy;
      _topY = -top.dy + 16;
    }
    _crownCx = sw > 0 ? _lerp(_crownCx, sumX / sw, 0.3) : _crownCx;

    _wood.reset();
    _woodLight.reset();
    _woodDark.reset();
    _bark.reset();
    for (var i = 0; i < _branches.length; i++) {
      final b = _branches[i];
      if (b.grown <= 0.001) continue;
      _addBranch(b, flare: i == 0 ? _ss(2.2, 3.6, g) : 0);
    }
    _buildBark(g);
  }

  void _addBranch(_Branch b, {double flare = 0}) {
    const n = 8;
    final left = <Offset>[];
    final right = <Offset>[];
    final lightL = <Offset>[];
    final lightR = <Offset>[];
    final darkL = <Offset>[];
    final darkR = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      final p = b.at(t);
      final tg = b.tangent(t);
      final nrm = Offset(-tg.dy, tg.dx);
      var w = _lerp(b.cw0, b.cw1, t) / 2;
      if (flare > 0) w *= 1 + 0.75 * flare * (1 - _ss(0, 0.16, t));
      left.add(p - nrm * w);
      right.add(p + nrm * w);
      lightL.add(p - nrm * (w * 0.82));
      lightR.add(p - nrm * (w * 0.12));
      darkL.add(p + nrm * (w * 0.3));
      darkR.add(p + nrm * w);
    }
    _wood.addPolygon([...left, ...right.reversed], true);
    _wood.addOval(Rect.fromCircle(center: b.e, radius: b.cw1 / 2));
    _woodLight.addPolygon([...lightL, ...lightR.reversed], true);
    _woodDark.addPolygon([...darkL, ...darkR.reversed], true);
    if (flare > 0.05) {
      // root buttresses
      final w = b.cw0 / 2;
      for (final sd in const [-1.0, 1.0]) {
        _wood.addPolygon([
          Offset(sd * w * 0.7, -w * 1.3),
          Offset(sd * (w + 3 + 6 * flare), 1.5),
          Offset(sd * w * 0.1, 2.5),
        ], true);
      }
    }
  }

  void _buildBark(double g) {
    final t = _branches[0];
    if (t.grown < 0.5 || g < 2.2) return;
    final rnd = math.Random(seed + 99);
    double r(double a, double b) => a + rnd.nextDouble() * (b - a);
    Offset at(double u, double across) {
      final p = t.at(u);
      final tg = t.tangent(u);
      final w = _lerp(t.cw0, t.cw1, u) / 2;
      return p + Offset(-tg.dy, tg.dx) * (across * w);
    }

    switch (species) {
      case TreeSpecies.neem:
        for (var i = 0; i < 6; i++) {
          final a = r(-0.7, 0.7);
          final u0 = r(0.04, 0.4);
          final u1 = u0 + r(0.15, 0.35);
          _bark.moveTo(at(u0, a).dx, at(u0, a).dy);
          final m = at((u0 + u1) / 2, a + r(-0.15, 0.15));
          final e = at(u1, a + r(-0.1, 0.1));
          _bark.quadraticBezierTo(m.dx, m.dy, e.dx, e.dy);
        }
      case TreeSpecies.mango:
        for (var i = 0; i < 9; i++) {
          final a = r(-0.6, 0.6);
          final u = r(0.05, 0.7);
          final p0 = at(u, a);
          final p1 = at(u + r(0.03, 0.08), a + r(-0.25, 0.25));
          _bark.moveTo(p0.dx, p0.dy);
          _bark.lineTo(p1.dx, p1.dy);
        }
      case TreeSpecies.jamun:
        for (var i = 0; i < 7; i++) {
          final a = r(-0.55, 0.55);
          final u = r(0.08, 0.75);
          final p0 = at(u, a - 0.18);
          final p1 = at(u, a + 0.18);
          _bark.moveTo(p0.dx, p0.dy);
          _bark.lineTo(p1.dx, p1.dy);
        }
      case TreeSpecies.apta:
        for (var i = 0; i < 5; i++) {
          final u0 = r(0.05, 0.5);
          final p0 = at(u0, -0.7);
          final p1 = at(u0 + 0.22, 0.6);
          final m = at(u0 + 0.1, 0);
          _bark.moveTo(p0.dx, p0.dy);
          _bark.quadraticBezierTo(m.dx, m.dy, p1.dx, p1.dy);
        }
    }
  }

  // -------------------------------------------------------------------------
  // render
  // -------------------------------------------------------------------------

  void render(Canvas canvas) {
    final g = growth.clamp(0.0, 4.0);
    _ensureBuilt(g);
    final s = _scaleFor(g);
    final t = time;
    final hp = _c01(health);
    final th = _c01(thirst);
    final droop = _c01(math.max(th, (1 - hp) * 0.9));
    final dry = _c01((1 - hp) * 1.05 + th * 0.45);

    _paintGroundShadow(canvas, g, s);
    _paintSoil(canvas, g);
    if (rootGlow > 0.01) _paintRoots(canvas, g, t);
    if (guard != GuardState.none) _paintGuard(canvas, t, back: true);
    if (glow > 0.01 && g > 0.6) _paintAura(canvas, s, t);

    // sway: skew around the base so the crown moves more than the trunk
    final flex = _lerp(0.08, 0.022, _ss(1, 4, g)) * (1 + glow * 0.5);
    final k =
        (math.sin(t * 1.15 + _phase) * 0.7 +
            math.sin(t * 2.35 + _phase * 1.7) * 0.3) *
        flex *
        (0.35 + _wind);
    _skew
      ..fillRange(0, 16, 0)
      ..[0] = 1
      ..[5] = 1
      ..[10] = 1
      ..[15] = 1
      ..[4] = -k; // x' = x - k*y  (y is negative upwards)

    if (g < 0.5) {
      _paintSeed(canvas, g, t, behind: true);
    }

    canvas.save();
    canvas.transform(_skew);
    canvas.scale(s);

    final leafCols = _leafColors(dry);
    for (final c in _backClumps) {
      _paintClump(canvas, c, s, t, droop, hp, dry, leafCols, true);
    }
    _paintWood(canvas, g, s);
    _paintJuvenile(canvas, g, s, t, droop, dry);
    for (final c in _frontClumps) {
      _paintClump(canvas, c, s, t, droop, hp, dry, leafCols, false);
    }
    canvas.restore();

    if (g >= 0.25 && g < 1.8) _paintSeed(canvas, g, t, behind: false);
    if (plastic) _paintPlastic(canvas, g, t);
    if (guard != GuardState.none) _paintGuard(canvas, t, back: false);
    _paintParticles(canvas, g, s, t, hp);
  }

  // colours -----------------------------------------------------------------

  late final List<Color> _cols = List.filled(3, const Color(0x00000000));
  double _colKey = -1;
  late Gradient _frontShader;
  late Gradient _backShader;

  List<Color> _leafColors(double dry) {
    final key = (dry * 50).roundToDouble();
    if (key != _colKey) {
      _colKey = key;
      final d = key / 50;
      _cols[0] = Color.lerp(_spec.leafLight, _dryLight, d)!;
      _cols[1] = Color.lerp(_spec.leafBase, _dryBase, d)!;
      _cols[2] = Color.lerp(_spec.leafDark, _dryDark, d)!;
      _frontShader = Gradient.radial(
        const Offset(-0.38, -0.5),
        1.5,
        [_cols[0], _cols[1], _cols[2]],
        const [0.0, 0.48, 1.0],
      );
      _backShader = Gradient.radial(
        const Offset(-0.3, -0.45),
        1.5,
        [
          Color.lerp(_cols[1], _cols[2], 0.15)!,
          Color.lerp(_cols[1], _cols[2], 0.55)!,
          BeejuPalette.ink(_cols[2], 0.2),
        ],
        const [0.0, 0.5, 1.0],
      );
    }
    return _cols;
  }

  // ground --------------------------------------------------------------------

  void _paintGroundShadow(Canvas canvas, double g, double s) {
    final w = math.max(20.0, _crownHalfW * s * 2 * 0.8 + 8);
    final cx = _crownCx * s * 0.4 + w * 0.1;
    _p
      ..shader = null
      ..color = const Color(0x24000000);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, 4), width: w, height: w * 0.3),
      _p,
    );
    final core = math.max(16.0, _branches[0].cw0 * s * 3.2);
    _p.color = const Color(0x1E000000);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(core * 0.1, 2.5),
        width: core,
        height: core * 0.34,
      ),
      _p,
    );
  }

  void _paintSoil(Canvas canvas, double g) {
    final w = _lerp(30, 54, _ss(0, 3, g));
    const soil = Color(0xFF7A5236);
    final wetC = Color.lerp(soil, const Color(0xFF3A2416), _c01(wet))!;
    _p
      ..shader = null
      ..color = BeejuPalette.ink(wetC, 0.25);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 2), width: w, height: w * 0.4),
      _p,
    );
    _p.color = wetC;
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(0, 1),
        width: w * 0.9,
        height: w * 0.32,
      ),
      _p,
    );
    _p.color = Color.lerp(wetC, const Color(0xFFB88A60), 0.35 * (1 - wet))!;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-w * 0.12, -0.5),
        width: w * 0.5,
        height: w * 0.14,
      ),
      _p,
    );
    if (wet > 0.05) {
      // wet sheen + damp halo
      _p.color = const Color(0xFF2E1C12).withValues(alpha: 0.35 * wet);
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(0, 2),
          width: w * 1.5,
          height: w * 0.55,
        ),
        _p,
      );
      _p.color = BeejuPalette.waterBlue.withValues(alpha: 0.45 * wet);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * 0.2, 0),
          width: w * 0.22,
          height: 2.4,
        ),
        _p,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(-w * 0.3, 3),
          width: w * 0.12,
          height: 1.8,
        ),
        _p,
      );
    }
  }

  void _ensureRoots() {
    if (_rootPath != null) return;
    final rnd = math.Random(seed * 31 + 5);
    final p = Path();
    void grow(Offset from, double ang, double len, int depth) {
      var pos = from;
      var a = ang;
      p.moveTo(pos.dx, pos.dy);
      const steps = 5;
      for (var i = 0; i < steps; i++) {
        a += (rnd.nextDouble() - 0.5) * 0.6;
        final next =
            pos +
            Offset(math.cos(a) * len / steps, math.sin(a) * len / steps * 0.42);
        p.lineTo(next.dx, next.dy);
        if (depth < 2 && i == 2 && rnd.nextDouble() < 0.8) {
          grow(next, a + (rnd.nextBool() ? 0.7 : -0.7), len * 0.5, depth + 1);
          p.moveTo(next.dx, next.dy);
        }
        pos = next;
      }
    }

    const n = 7;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n + rnd.nextDouble() * 0.5;
      grow(
        Offset(math.cos(a) * 4, 1 + math.sin(a) * 2),
        a,
        60 + rnd.nextDouble() * 30,
        0,
      );
    }
    _rootPath = p;
    _rootMetrics = p.computeMetrics().toList();
  }

  void _paintRoots(Canvas canvas, double g, double t) {
    _ensureRoots();
    final rg = _c01(rootGlow);
    final spread =
        _lerp(0.35, 1.0, _easeOut(rg)) * _lerp(0.7, 1.15, _ss(1, 4, g));
    canvas.save();
    canvas.scale(spread);
    final pulse = 0.85 + 0.15 * math.sin(t * 5);
    _sp
      ..shader = null
      ..strokeWidth = 9
      ..color = BeejuPalette.goldenLife.withValues(alpha: 0.16 * rg * pulse);
    canvas.drawPath(_rootPath!, _sp);
    _sp
      ..strokeWidth = 4
      ..color = const Color(0xFFFFD96B).withValues(alpha: 0.5 * rg);
    canvas.drawPath(_rootPath!, _sp);
    _sp
      ..strokeWidth = 1.5
      ..color = BeejuPalette.warmCream.withValues(alpha: 0.9 * rg);
    canvas.drawPath(_rootPath!, _sp);
    // light travelling outward along the roots
    _p
      ..shader = null
      ..color = BeejuPalette.warmCream.withValues(alpha: rg);
    var i = 0;
    for (final m in _rootMetrics!) {
      final u = (t * 0.7 + i * 0.37) % 1.0;
      final tan = m.getTangentForOffset(m.length * u);
      if (tan != null) {
        _p.color = BeejuPalette.goldenLife.withValues(alpha: 0.35 * rg);
        canvas.drawCircle(tan.position, 4.5, _p);
        _p.color = BeejuPalette.warmCream.withValues(alpha: rg * (1 - u));
        canvas.drawCircle(tan.position, 2, _p);
      }
      i++;
    }
    canvas.restore();
  }

  void _paintAura(Canvas canvas, double s, double t) {
    final cen = Offset(_crownCx * s, _crownCy * s);
    final rad =
        (math.max(_crownHalfW, 30) * s) *
        1.35 *
        (1 + 0.04 * math.sin(t * 2.2 + _phase));
    final gl = _c01(glow);
    canvas.save();
    canvas.translate(cen.dx, cen.dy);
    canvas.scale(rad, rad * 0.92);
    _p
      ..shader = _auraShader
      ..color = Color.fromRGBO(0, 0, 0, gl);
    canvas.drawCircle(Offset.zero, 1, _p);
    _p.shader = null;
    canvas.restore();
    // rising golden motes
    for (var i = 0; i < 6; i++) {
      final u = (t * 0.18 + i / 6) % 1.0;
      final x =
          cen.dx +
          (_hash(i + seed) - 0.5) * rad * 1.4 +
          math.sin(t * 1.3 + i) * 6;
      final y = cen.dy + rad * 0.6 - u * rad * 1.5;
      final a = gl * math.sin(u * math.pi);
      _p.color = BeejuPalette.goldenLife.withValues(alpha: 0.35 * a);
      canvas.drawCircle(Offset(x, y), 4, _p);
      _p.color = BeejuPalette.warmCream.withValues(alpha: 0.95 * a);
      canvas.drawCircle(Offset(x, y), 1.6, _p);
    }
  }

  static final Gradient _auraShader = Gradient.radial(
    Offset.zero,
    1,
    [const Color(0x66FFD45A), const Color(0x33FFC845), const Color(0x00FFC845)],
    const [0.0, 0.55, 1.0],
  );

  // wood ----------------------------------------------------------------------

  void _paintWood(Canvas canvas, double g, double s) {
    final woody = _ss(1.4, 3.0, g);
    final base = Color.lerp(_stemGreen, _spec.bark, woody)!;
    final dark = Color.lerp(_stemGreenDark, _spec.barkDark, woody)!;
    final light = Color.lerp(const Color(0xFF9FCF62), _spec.barkLight, woody)!;
    final trunkW = _branches[0].cw0 * s;
    final ow = math.min(2.2, trunkW * 0.35) / s;
    _sp
      ..shader = null
      ..strokeWidth = ow * 2
      ..color = BeejuPalette.ink(dark, 0.3);
    canvas.drawPath(_wood, _sp);
    _p
      ..shader = null
      ..color = base;
    canvas.drawPath(_wood, _p);
    _p.color = dark.withValues(alpha: 0.75);
    canvas.drawPath(_woodDark, _p);
    _p.color = light.withValues(alpha: 0.8);
    canvas.drawPath(_woodLight, _p);
    final barkA = _ss(2.2, 3.4, g);
    if (barkA > 0) {
      final jam = species == TreeSpecies.jamun;
      _sp
        ..strokeWidth = (jam ? 2.2 : 1.6)
        ..color = (jam ? _spec.barkDark : BeejuPalette.ink(_spec.barkDark, 0.2))
            .withValues(alpha: (jam ? 0.45 : 0.7) * barkA);
      canvas.drawPath(_bark, _sp);
    }
  }

  // juvenile leaves + cotyledons ------------------------------------------------

  void _paintJuvenile(
    Canvas canvas,
    double g,
    double s,
    double t,
    double droop,
    double dry,
  ) {
    final fade = 1 - _ss(2.35, 2.95, g);
    final trunk = _branches[0];
    final base = Color.lerp(
      Color.lerp(_spec.leafBase, _spec.leafLight, 0.25)!,
      _dryBase,
      dry,
    )!;
    final lightC = Color.lerp(_spec.leafLight, _dryLight, dry)!;
    final ink = BeejuPalette.ink(
      Color.lerp(_spec.leafDark, _dryDark, dry)!,
      0.1,
    );

    // cotyledons (seed leaves)
    final cot = _ss(0.55, 0.95, g) * (1 - _ss(1.7, 2.3, g));
    if (cot > 0.01 && trunk.grown > 0) {
      final tipFrac = g < 1.2 ? 1.0 : _lerp(1.0, 0.3, _ss(1.2, 2.0, g));
      final at = trunk.at(tipFrac);
      final open = _ss(0.55, 1.0, g);
      final size = 10 * cot / s;
      for (final sd in const [-1.0, 1.0]) {
        final ang =
            -math.pi / 2 +
            sd * (_lerp(0.15, 1.25, open) + droop * 0.4) +
            math.sin(t * 2 + sd) * 0.04;
        _p
          ..shader = null
          ..color = ink;
        _addTmp(_cotyledon, at + const Offset(0.4, 0.6), ang, size, 1);
        canvas.drawPath(_tmp, _p);
        _p.color = Color.lerp(const Color(0xFF9ED25A), _dryBase, dry)!;
        _addTmp(_cotyledon, at, ang, size, 1);
        canvas.drawPath(_tmp, _p);
        _p.color = Color.lerp(
          BeejuPalette.mint,
          _dryLight,
          dry,
        )!.withValues(alpha: 0.8);
        _addTmp(_cotyledon, at, ang, size * 0.92, -0.5);
        canvas.drawPath(_tmp, _p);
      }
    }

    if (fade <= 0.01 || trunk.grown <= 0) return;
    for (var i = 0; i < _juv.length; i++) {
      final l = _juv[i];
      final grown = _easeOut((g - l.birth) / 0.5);
      if (grown <= 0.01) continue;
      // leaves slide up as the stem lengthens: attach to current stem
      final at = trunk.at(l.frac);
      final isTop = i == _juv.length - 1;
      final worldLen =
          switch (species) {
            TreeSpecies.neem => 26.0,
            TreeSpecies.mango => 24.0,
            TreeSpecies.jamun => 17.0,
            TreeSpecies.apta => 14.0,
          } *
          l.size *
          _lerp(0.55, 1, _ss(1, 2.2, g));
      final len = worldLen * grown * fade / s;
      final upAng = isTop ? 0.15 * l.side : _lerp(0.55, 0.95, l.frac) * l.side;
      var ang =
          -math.pi / 2 +
          (math.pi / 2 - upAng.abs()) * l.side * -1 +
          l.tilt +
          math.sin(t * 2.4 + i * 1.3) * 0.05 * (0.4 + _wind);
      // fold out from the stem while unfolding, droop when thirsty
      ang = -math.pi / 2 + (ang + math.pi / 2) * _lerp(0.3, 1, grown);
      ang += droop * 0.7 * (l.side == 0 ? 1 : l.side);
      if (isTop) ang = -math.pi / 2 + l.side * 0.2 + droop * 0.6;
      _paintSingleLeaf(
        canvas,
        at,
        ang,
        len,
        base,
        lightC,
        ink,
        copper: species == TreeSpecies.mango && isTop,
      );
    }
  }

  final Path _tmp = Path();
  final Path _tmpLight = Path();

  void _addTmp(
    List<Offset> pts,
    Offset base,
    double ang,
    double len,
    double widthScale,
  ) {
    _tmp.reset();
    _addShape(_tmp, pts, base, ang, len, widthScale);
  }

  void _paintSingleLeaf(
    Canvas canvas,
    Offset at,
    double ang,
    double len,
    Color base,
    Color light,
    Color ink, {
    bool copper = false,
  }) {
    _tmp.reset();
    _tmpLight.reset();
    _addSpeciesLeaf(_tmp, species, at, ang, len, light: _tmpLight);
    final b = copper ? const Color(0xFFB8653E) : base;
    final l = copper ? const Color(0xFFE0955E) : light;
    _p.shader = null;
    _p.color = ink;
    canvas.save();
    canvas.translate(0.6, 0.9);
    canvas.drawPath(_tmp, _p);
    canvas.restore();
    _p.color = b;
    canvas.drawPath(_tmp, _p);
    _p.color = l.withValues(alpha: 0.85);
    canvas.drawPath(_tmpLight, _p);
    if (species != TreeSpecies.neem) {
      final tip = at + Offset.fromDirection(ang, len * 0.8);
      _sp
        ..shader = null
        ..strokeWidth = math.max(0.4, len * 0.03)
        ..color = ink.withValues(alpha: 0.5);
      canvas.drawLine(at, tip, _sp);
    }
  }

  // clumps --------------------------------------------------------------------

  void _paintClump(
    Canvas canvas,
    _Clump c,
    double s,
    double t,
    double droop,
    double hp,
    double dry,
    List<Color> cols,
    bool back,
  ) {
    if (c.grown <= 0.01) return;
    final density = _lerp(0.12, 1.15, hp);
    final vis = _ss(c.vis - 0.18, c.vis + 0.18, density);
    final scale = c.r * c.grown * _lerp(0.72, 1, hp) * _lerp(0.35, 1, vis);
    if (scale < 0.5) return;
    final flutter =
        (math.sin(t * 2.7 + c.phase) * 0.045 +
            math.sin(t * 5.3 + c.phase * 2) * 0.015) *
        (0.3 + _wind);
    final side = c.pos.dx - _crownCx;
    final dAng = droop * 0.3 * (side >= 0 ? 1 : -1);
    final b = _branches[c.branch];

    canvas.save();
    // pivot at the branch tip for flutter / droop
    canvas.translate(b.e.dx, b.e.dy);
    canvas.rotate(flutter + dAng);
    canvas.translate(c.pos.dx - b.e.dx, c.pos.dy - b.e.dy + droop * c.r * 0.3);
    canvas.scale(scale, scale * _spec.clumpSquash * (1 - 0.1 * droop));
    final geo = c.geo;

    // soft ink rim (offset down-right)
    _p
      ..shader = null
      ..color = BeejuPalette.ink(cols[2], back ? 0.45 : 0.32);
    canvas.save();
    canvas.translate(0.05, 0.07);
    canvas.drawPath(geo.body, _p);
    canvas.restore();

    _p
      ..shader = back ? _backShader : _frontShader
      ..color = const Color(0xFFFFFFFF);
    canvas.drawPath(geo.body, _p);
    final extraA = _ss(0.3, 0.85, hp);
    if (extraA > 0.02) {
      _p.color = Color.fromRGBO(0, 0, 0, extraA);
      canvas.drawPath(geo.extra, _p);
    }
    _p.shader = null;
    if (!back) {
      _p.color = cols[2].withValues(alpha: 0.38);
      canvas.drawPath(geo.shade, _p);
      _p.color = cols[0].withValues(alpha: 0.75 * _lerp(0.5, 1, hp));
      canvas.drawPath(geo.light, _p);
      if (species == TreeSpecies.mango) {
        _p.color = Color.lerp(
          const Color(0xFFB0603A),
          _dryBase,
          dry,
        )!.withValues(alpha: 0.9);
        canvas.drawPath(geo.accent, _p);
      } else if (species == TreeSpecies.jamun) {
        _p.color = const Color(0xFFFFFFFF).withValues(alpha: 0.35 * hp);
        canvas.drawPath(geo.accent, _p);
      }
    } else {
      _p.color = cols[1].withValues(alpha: 0.35);
      canvas.drawPath(geo.light, _p);
    }
    if (bloom > 0.01 && !back) _paintBloom(canvas, c, scale);
    canvas.restore();
  }

  void _paintBloom(Canvas canvas, _Clump c, double scale) {
    final geo = c.geo;
    final u = 1 / scale; // world unit in clump space
    switch (species) {
      case TreeSpecies.mango:
        for (var i = 0; i < 2; i++) {
          final b = _ss(i * 0.3, 0.5 + i * 0.3, bloom);
          if (b <= 0) continue;
          final a = geo.fruit[i];
          final len = 7 * u;
          _sp
            ..shader = null
            ..strokeWidth = 1.2 * u
            ..color = const Color(0xFF4A5A2A);
          canvas.drawLine(a, a + Offset(0, len), _sp);
          canvas.save();
          canvas.translate(a.dx, a.dy + len + 6 * u * b);
          canvas.rotate(0.25);
          canvas.scale(u * b);
          _p
            ..shader = _mangoShader
            ..color = const Color(0xFFFFFFFF);
          canvas.drawOval(
            Rect.fromCenter(center: Offset.zero, width: 11, height: 15),
            _p,
          );
          _p
            ..shader = null
            ..color = const Color(0x88FFFFFF);
          canvas.drawOval(
            Rect.fromCenter(
              center: const Offset(-2.5, -3),
              width: 3,
              height: 4.5,
            ),
            _p,
          );
          canvas.restore();
        }
      case TreeSpecies.jamun:
        for (var i = 0; i < 3; i++) {
          final b = _ss(i * 0.2, 0.45 + i * 0.2, bloom);
          if (b <= 0) continue;
          final a = geo.fruit[i];
          for (var k = 0; k < 5; k++) {
            final o =
                a + Offset((k % 3 - 1) * 4.2 * u, (k ~/ 3) * 4.5 * u + 2 * u);
            final rr = 2.6 * u * b;
            _p
              ..shader = null
              ..color = Color.lerp(
                const Color(0xFF7A4A8C),
                const Color(0xFF2E1438),
                b,
              )!;
            canvas.drawOval(
              Rect.fromCenter(center: o, width: rr * 2, height: rr * 2.3),
              _p,
            );
            _p.color = const Color(0x99E8D8F0);
            canvas.drawCircle(o + Offset(-rr * 0.35, -rr * 0.45), rr * 0.3, _p);
          }
        }
      case TreeSpecies.neem:
      case TreeSpecies.apta:
        final neem = species == TreeSpecies.neem;
        for (var i = 0; i < geo.flowers.length; i++) {
          final b = _ss(i * 0.08, 0.4 + i * 0.08, bloom);
          if (b <= 0) continue;
          final a = geo.flowers[i];
          if (neem) {
            for (var k = 0; k < 5; k++) {
              final o = a + Offset.fromDirection(k * 1.3 + i, 3.2 * u);
              _p
                ..shader = null
                ..color = const Color(0xFFFFFBEA);
              canvas.drawCircle(o, 1.6 * u * b, _p);
            }
            _p.color = const Color(0xFFF4E39A);
            canvas.drawCircle(a, 1.2 * u * b, _p);
          } else {
            _paintSmallFlower(
              canvas,
              a,
              4.2 * u * b,
              const Color(0xFFFFF3E0),
              const Color(0xFFE8B8C8),
            );
          }
        }
    }
  }

  void _paintSmallFlower(
    Canvas canvas,
    Offset at,
    double r,
    Color petal,
    Color heart,
  ) {
    _p
      ..shader = null
      ..color = petal;
    for (var k = 0; k < 5; k++) {
      final o = at + Offset.fromDirection(k * 2 * math.pi / 5 - 0.3, r * 0.55);
      canvas.drawCircle(o, r * 0.45, _p);
    }
    _p.color = heart;
    canvas.drawCircle(at, r * 0.32, _p);
    _p.color = BeejuPalette.goldenLife;
    canvas.drawCircle(at, r * 0.16, _p);
  }

  static final Gradient _mangoShader = Gradient.linear(
    const Offset(-6, -7),
    const Offset(6, 8),
    const [Color(0xFF9CC646), Color(0xFFFFC23A), Color(0xFFF07A2E)],
    const [0.0, 0.5, 1.0],
  );

  // seed ----------------------------------------------------------------------

  void _paintSeed(Canvas canvas, double g, double t, {required bool behind}) {
    final c = _spec.seedColor;
    final (w, h) = switch (species) {
      TreeSpecies.mango => (17.0, 11.0),
      TreeSpecies.neem => (10.0, 7.0),
      TreeSpecies.jamun => (10.0, 8.0),
      TreeSpecies.apta => (13.0, 7.5),
    };
    final crack = _ss(0.25, 0.5, g);
    final fade = 1 - _ss(1.2, 1.8, g);
    if (fade <= 0) return;
    final wob = g < 0.3 ? math.sin(t * 6) * 0.06 * _ss(0.1, 0.25, g) : 0.0;
    if (crack < 0.01) {
      canvas.save();
      canvas.translate(0, -h * 0.25);
      canvas.rotate(-0.2 + wob);
      _seedHalf(canvas, c, w, h, 0, full: true);
      canvas.restore();
      return;
    }
    // two shell halves split apart, the shoot rises between them
    for (final sd in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(sd * (1 + crack * w * 0.35), -h * 0.15);
      canvas.rotate(sd * crack * 0.7);
      canvas.scale(fade);
      _seedHalf(canvas, c, w, h, sd, full: false);
      canvas.restore();
    }
  }

  void _seedHalf(
    Canvas canvas,
    Color c,
    double w,
    double h,
    double side, {
    required bool full,
  }) {
    final rect = Rect.fromCenter(
      center: Offset(full ? 0 : side * w * 0.22, 0),
      width: full ? w : w * 0.55,
      height: h,
    );
    _p
      ..shader = null
      ..color = BeejuPalette.ink(c, 0.35);
    canvas.drawOval(rect.shift(const Offset(0.6, 0.9)), _p);
    _p.color = c;
    canvas.drawOval(rect, _p);
    _p.color = BeejuPalette.light(c, 0.35);
    canvas.drawOval(
      Rect.fromCenter(
        center: rect.center + Offset(-rect.width * 0.18, -rect.height * 0.2),
        width: rect.width * 0.35,
        height: rect.height * 0.28,
      ),
      _p,
    );
  }

  // plastic -------------------------------------------------------------------

  void _paintPlastic(Canvas canvas, double g, double t) {
    final tw = math.max(4.0, _branches[0].cw0 * _scaleFor(g));
    final flap = math.sin(t * 6.5 + _phase) * 0.5 + math.sin(t * 11) * 0.2;
    canvas.save();
    canvas.translate(tw * 0.2, -2);
    // handle loop wrapped round the trunk (back part)
    _sp
      ..shader = null
      ..strokeWidth = 2.2
      ..color = const Color(0xCCE6EEF2);
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(-2, -9), width: tw + 10, height: 8),
      math.pi,
      math.pi,
      false,
      _sp,
    );
    final bag = Path()
      ..moveTo(-16, -2)
      ..cubicTo(-20, -12, -12, -20, -5, -16)
      ..lineTo(-2, -22)
      ..lineTo(2, -15)
      ..cubicTo(8, -19, 14, -14, 13 + flap * 3, -8 - flap * 4)
      ..lineTo(20 + flap * 5, -10 - flap * 5)
      ..lineTo(16 + flap * 2, -3)
      ..cubicTo(18, 2, 8, 6, 0, 5)
      ..cubicTo(-8, 6, -15, 4, -16, -2)
      ..close();
    _p
      ..shader = null
      ..color = const Color(0x55000000);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(2, 5), width: 34, height: 7),
      _p,
    );
    _p.color = const Color(0xFFB9C7CF);
    canvas.save();
    canvas.translate(1, 1.2);
    canvas.drawPath(bag, _p);
    canvas.restore();
    _p.color = const Color(0xF2F4F8FA);
    canvas.drawPath(bag, _p);
    // printed shop stripe
    _p.color = BeejuPalette.dangerCoral.withValues(alpha: 0.85);
    canvas.drawPath(
      Path()
        ..moveTo(-14, -5)
        ..cubicTo(-6, -9, 4, -7, 14, -8)
        ..lineTo(15, -5)
        ..cubicTo(4, -4, -6, -6, -14, -2)
        ..close(),
      _p,
    );
    // crinkles
    _sp
      ..strokeWidth = 0.9
      ..color = const Color(0xFF9AA8B2);
    canvas.drawLine(const Offset(-8, -12), const Offset(-3, -1), _sp);
    canvas.drawLine(const Offset(4, -12), const Offset(1, 2), _sp);
    canvas.drawLine(const Offset(8, -3), const Offset(13, 1), _sp);
    _sp.color = const Color(0xFFFFFFFF);
    canvas.drawLine(const Offset(-12, -10), const Offset(-9, -15), _sp);
    // front part of the handle
    _sp
      ..strokeWidth = 2.2
      ..color = const Color(0xEEF4F8FA);
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(-2, -9), width: tw + 10, height: 8),
      0,
      math.pi,
      false,
      _sp,
    );
    canvas.restore();
  }

  // guard ---------------------------------------------------------------------

  static const _guardPaint = Color(0xFF2F6A55);
  static const _guardRust = Color(0xFFA0582E);

  void _paintGuard(Canvas canvas, double t, {required bool back}) {
    const r = 30.0;
    const ry = r * 0.42;
    const h = 76.0;
    const n = 16;
    final broken = guard == GuardState.broken;
    canvas.save();
    if (broken) {
      final wob = math.sin(t * 7.5) * 0.03 + math.sin(t * 13) * 0.01;
      canvas.translate(0, 2);
      canvas.rotate(0.13 + wob);
    }
    final col = broken
        ? Color.lerp(_guardPaint, _guardRust, 0.45)!
        : _guardPaint;
    final ink = BeejuPalette.ink(col, 0.4);
    final hi = BeejuPalette.light(col, 0.35);

    // rings
    void ring(double y, double width, bool front, {double gapFrom = -1}) {
      final rect = Rect.fromCenter(
        center: Offset(0, -y),
        width: r * 2,
        height: ry * 2,
      );
      final start = front ? 0.0 : math.pi;
      _sp
        ..shader = null
        ..strokeWidth = width + 1.6
        ..color = ink;
      if (gapFrom >= 0) {
        canvas.drawArc(rect, start, gapFrom, false, _sp);
        _sp
          ..strokeWidth = width
          ..color = front ? col : BeejuPalette.ink(col, 0.2);
        canvas.drawArc(rect, start, gapFrom, false, _sp);
      } else {
        canvas.drawArc(rect, start, math.pi, false, _sp);
        _sp
          ..strokeWidth = width
          ..color = front ? col : BeejuPalette.ink(col, 0.2);
        canvas.drawArc(rect, start, math.pi, false, _sp);
        if (front) {
          _sp
            ..strokeWidth = width * 0.35
            ..color = hi;
          canvas.drawArc(
            rect.shift(Offset(0, -width * 0.25)),
            start + 0.4,
            math.pi - 0.8,
            false,
            _sp,
          );
        }
      }
    }

    // bars
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n + 0.1;
      final front = math.sin(a) > 0;
      if (front != !back) continue;
      if (broken && (i == 3 || i == 4 || i == 11)) continue; // missing
      final x = math.cos(a) * r;
      final y = math.sin(a) * ry;
      final shade = _c01(0.5 + 0.5 * math.cos(a + 2.4));
      final c = front
          ? Color.lerp(col, hi, shade * 0.6)!
          : BeejuPalette.ink(col, 0.25);
      _sp
        ..shader = null
        ..strokeCap = StrokeCap.round;
      final bent = broken && (i == 2 || i == 13 || i == 6);
      final p = Path()..moveTo(x, y);
      if (bent) {
        final out = Offset(math.cos(a), math.sin(a) * 0.42);
        final tip = Offset(x, y - h * 0.82) + out * 18;
        p.quadraticBezierTo(x + out.dx * 2, y - h * 0.5, tip.dx, tip.dy + 10);
      } else {
        p.lineTo(x, y - h - (i.isEven ? 6 : 0));
      }
      _sp
        ..strokeWidth = 4.6
        ..color = ink;
      canvas.drawPath(p, _sp);
      _sp
        ..strokeWidth = 3
        ..color = c;
      canvas.drawPath(p, _sp);
      if (!bent && i.isEven && !broken) {
        // spear-point tip
        _p
          ..shader = null
          ..color = c;
        canvas.drawPath(
          Path()
            ..moveTo(x - 2.6, y - h - 4)
            ..lineTo(x, y - h - 11)
            ..lineTo(x + 2.6, y - h - 4)
            ..close(),
          _p,
        );
      }
      if (broken && front && i.isOdd) {
        _p
          ..shader = null
          ..color = _guardRust.withValues(alpha: 0.8);
        canvas.drawCircle(Offset(x, y - h * 0.35), 1.6, _p);
      }
    }
    ring(4, 3.2, !back);
    ring(h * 0.5, 2.6, !back);
    if (broken) {
      ring(h, 2.8, !back, gapFrom: back ? math.pi * 0.55 : math.pi * 0.45);
    } else {
      ring(h, 2.8, !back);
    }
    if (!back) {
      // municipal tag plate on the front
      _p
        ..shader = null
        ..color = broken ? const Color(0xFFD9CBB0) : const Color(0xFFF2E7C9);
      final plate = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(-4, ry - h * 0.28),
          width: 14,
          height: 8,
        ),
        const Radius.circular(1.6),
      );
      canvas.drawRRect(plate, _p);
      _p.color = col;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(-4, ry - h * 0.28),
          width: 9,
          height: 1.4,
        ),
        _p,
      );
    }
    canvas.restore();
  }

  // particles -----------------------------------------------------------------

  void _paintParticles(Canvas canvas, double g, double s, double t, double hp) {
    if (g < 2.4) return;
    final cx = _crownCx * s;
    final cyTop = _crownCy * s;
    final w = _crownHalfW * s;
    if (bloom > 0.2) {
      final a0 = _ss(0.2, 0.6, bloom);
      final petal = switch (species) {
        TreeSpecies.neem => const Color(0xFFFFFBEA),
        TreeSpecies.mango => const Color(0xFFF5E2A0),
        TreeSpecies.jamun => const Color(0xFFF3EED8),
        TreeSpecies.apta => const Color(0xFFF6D8E0),
      };
      for (var i = 0; i < 7; i++) {
        final u = (t / 3.4 + i / 7) % 1.0;
        final x =
            cx +
            (_hash(i * 7 + seed) - 0.5) * w * 1.8 +
            math.sin(u * 7 + i) * 10;
        final y = _lerp(cyTop + w * 0.3, 2, u);
        final a = a0 * _ss(0, 0.1, u) * (1 - _ss(0.85, 1, u));
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(u * 9 + i);
        canvas.scale(1, 0.4 + 0.6 * math.cos(u * 11 + i).abs());
        _p
          ..shader = null
          ..color = petal.withValues(alpha: a);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 5, height: 3.4),
          _p,
        );
        canvas.restore();
      }
    }
    if (hp < 0.5 && g > 2.6) {
      final a0 = _ss(0.5, 0.2, hp);
      for (var i = 0; i < 3; i++) {
        final u = (t / 4.2 + i / 3) % 1.0;
        final x =
            cx +
            (_hash(i * 13 + seed) - 0.5) * w * 1.5 +
            math.sin(u * 6 + i) * 12;
        final y = _lerp(cyTop + w * 0.35, 2, u);
        final a = a0 * _ss(0, 0.1, u) * (1 - _ss(0.88, 1, u));
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(u * 7 + i);
        _p
          ..shader = null
          ..color = const Color(0xFFA9783E).withValues(alpha: a);
        _tmp.reset();
        _addShape(_tmp, _jamunLeaf, const Offset(-4, 0), 0, 9);
        canvas.drawPath(_tmp, _p);
        canvas.restore();
      }
    }
  }
}

/// A plantable soil patch. Origin = patch centre on the ground.
class SoilPatchArt {
  SoilPatchArt._();

  static final Paint _p = Paint()..isAntiAlias = true;
  static final Paint _s = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static Path? _cracks;
  static Path? _furrows;
  static Path? _clods;

  static void _ensure() {
    if (_cracks != null) return;
    final rnd = math.Random(77);
    final c = Path();
    for (var i = 0; i < 7; i++) {
      final a = i * 2 * math.pi / 7 + rnd.nextDouble() * 0.6;
      var p = Offset(math.cos(a) * 6, math.sin(a) * 2.5);
      c.moveTo(p.dx, p.dy);
      var ang = a;
      for (var k = 0; k < 4; k++) {
        ang += (rnd.nextDouble() - 0.5) * 0.9;
        p += Offset(math.cos(ang) * 9, math.sin(ang) * 9 * 0.42);
        if (p.dx.abs() > 40 || p.dy.abs() > 15) break;
        c.lineTo(p.dx, p.dy);
        if (k == 1) {
          final q =
              p + Offset(math.cos(ang + 0.9) * 6, math.sin(ang + 0.9) * 2.5);
          c.lineTo(q.dx, q.dy);
          c.moveTo(p.dx, p.dy);
        }
      }
    }
    _cracks = c;
    final f = Path();
    for (var i = -3; i <= 3; i++) {
      final y = i * 3.6;
      final hw = 34 * math.sqrt(math.max(0, 1 - (y / 15) * (y / 15)));
      f.moveTo(-hw, y);
      f.quadraticBezierTo(0, y + 1.6, hw, y - 0.8);
    }
    _furrows = f;
    final cl = Path();
    for (var i = 0; i < 16; i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final d = math.sqrt(rnd.nextDouble()) * 0.85;
      cl.addOval(
        Rect.fromCenter(
          center: Offset(math.cos(a) * 36 * d, math.sin(a) * 14 * d),
          width: 3 + rnd.nextDouble() * 3,
          height: 2 + rnd.nextDouble() * 1.6,
        ),
      );
    }
    _clods = cl;
  }

  /// [moisture] 0..1 darkens soil; [highlight] 0..1 pulsing invitation ring
  /// when Beeju carries a seed nearby; [restoration] 0..100 for cracked→rich.
  static void paint(
    Canvas canvas, {
    double moisture = 0,
    double highlight = 0,
    double restoration = 0,
    double t = 0,
  }) {
    _ensure();
    final m = _c01(moisture);
    final rest = _c01(restoration / 100);
    const outer = Rect.fromLTRB(-50, -21, 50, 23);
    const inner = Rect.fromLTRB(-40, -15, 40, 16);

    // invitation glow under everything
    final hl = _c01(highlight);
    if (hl > 0.01) {
      final pulse = 0.5 + 0.5 * math.sin(t * 4.2);
      _p
        ..shader = null
        ..color = BeejuPalette.goldenLife.withValues(alpha: 0.18 * hl);
      canvas.drawOval(outer.inflate(10 + pulse * 4), _p);
    }

    // raised rim of dug earth
    final dryRim = Color.lerp(
      const Color(0xFFB89470),
      const Color(0xFF8E6440),
      rest,
    )!;
    final rim = Color.lerp(dryRim, const Color(0xFF5E3E28), m * 0.7)!;
    _p
      ..shader = null
      ..color = const Color(0x2A000000);
    canvas.drawOval(outer.shift(const Offset(2, 3)), _p);
    _p.color = BeejuPalette.ink(rim, 0.25);
    canvas.drawOval(outer, _p);
    _p.color = rim;
    canvas.drawOval(outer.deflate(1.5).shift(const Offset(0, -1)), _p);
    _p.color = BeejuPalette.light(rim, 0.22);
    canvas.drawOval(Rect.fromLTRB(-44, -20, 26, -10), _p);

    // bed
    final dryBed = Color.lerp(
      const Color(0xFFA78260),
      const Color(0xFF6E4A30),
      rest,
    )!;
    final bed = Color.lerp(dryBed, const Color(0xFF3B2618), m)!;
    _p.color = BeejuPalette.ink(bed, 0.3);
    canvas.drawOval(inner, _p);
    _p.color = bed;
    canvas.drawOval(inner.shift(const Offset(0, 1.5)).deflate(0.5), _p);

    // tilled furrows + clods (richer soil)
    final tilled = _c01(rest * 0.7 + m * 0.6);
    if (tilled > 0.05) {
      _s
        ..strokeWidth = 1.6
        ..color = BeejuPalette.ink(bed, 0.35).withValues(alpha: 0.7 * tilled);
      canvas.drawPath(_furrows!, _s);
      _s
        ..strokeWidth = 1
        ..color = BeejuPalette.light(bed, 0.2).withValues(alpha: 0.5 * tilled);
      canvas.save();
      canvas.translate(0, -1.2);
      canvas.drawPath(_furrows!, _s);
      canvas.restore();
      _p.color = BeejuPalette.light(bed, 0.12).withValues(alpha: 0.9 * tilled);
      canvas.drawPath(_clods!, _p);
    }

    // cracks when the land is dead
    final crack = _c01(1 - rest * 1.6 - m * 1.2);
    if (crack > 0.02) {
      _s
        ..strokeWidth = 1.4
        ..color = const Color(0xFF5A3C26).withValues(alpha: 0.8 * crack);
      canvas.drawPath(_cracks!, _s);
      _s
        ..strokeWidth = 0.8
        ..color = const Color(0xFFD8BE98).withValues(alpha: 0.5 * crack);
      canvas.save();
      canvas.translate(0.8, 0.8);
      canvas.drawPath(_cracks!, _s);
      canvas.restore();
    }

    // moisture sheen
    if (m > 0.05) {
      _p.color = BeejuPalette.waterBlue.withValues(alpha: 0.3 * m);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(-12, -4), width: 22, height: 3),
        _p,
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(14, 6), width: 12, height: 2),
        _p,
      );
    }

    // pulsing golden ring
    if (hl > 0.01) {
      final pulse = 0.5 + 0.5 * math.sin(t * 4.2);
      final grow = 1 + 0.06 * pulse;
      final ring = Rect.fromCenter(
        center: const Offset(0, 1),
        width: 108 * grow,
        height: 50 * grow,
      );
      _s
        ..strokeWidth = 6
        ..color = BeejuPalette.goldenLife.withValues(alpha: 0.22 * hl);
      canvas.drawOval(ring, _s);
      _s
        ..strokeWidth = 2.4
        ..color = BeejuPalette.goldenLife.withValues(
          alpha: (0.6 + 0.4 * pulse) * hl,
        );
      canvas.drawOval(ring, _s);
      // sparkles orbiting the ring
      for (var i = 0; i < 4; i++) {
        final a = t * 0.9 + i * math.pi / 2;
        final p = Offset(
          math.cos(a) * ring.width / 2,
          1 + math.sin(a) * ring.height / 2,
        );
        final tw = 0.6 + 0.4 * math.sin(t * 7 + i * 2);
        _p.color = BeejuPalette.warmCream.withValues(alpha: hl * tw);
        final r = 3.2 * tw;
        canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy - r)
            ..lineTo(p.dx + r * 0.3, p.dy - r * 0.3)
            ..lineTo(p.dx + r, p.dy)
            ..lineTo(p.dx + r * 0.3, p.dy + r * 0.3)
            ..lineTo(p.dx, p.dy + r)
            ..lineTo(p.dx - r * 0.3, p.dy + r * 0.3)
            ..lineTo(p.dx - r, p.dy)
            ..lineTo(p.dx - r * 0.3, p.dy - r * 0.3)
            ..close(),
          _p,
        );
      }
    }
  }
}
