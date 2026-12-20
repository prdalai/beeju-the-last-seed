import 'dart:ui';

import '../art/tree_art.dart';

/// Fixed world layout for Upwan Valley.
///
/// World units: the playable ground spans x 0..[width], y 0..[height]
/// (y grows towards the camera / bottom of screen). Everything with y < 0 is
/// backdrop (road edge, shops, apartments, railway, sky) drawn by CityArt.
/// Beeju is ~96 units tall.
class WorldLayout {
  WorldLayout._();

  static const double width = 2400;
  static const double height = 1400;
  static const Rect ground = Rect.fromLTWH(0, 0, width, height);

  /// Road running along the back of the playable area (taxis drive here).
  static const Rect road = Rect.fromLTWH(-400, 20, width + 800, 120);

  /// Footpath between road and the park.
  static const Rect footpath = Rect.fromLTWH(-400, 140, width + 800, 46);

  /// Playable area Beeju can walk in.
  static const Rect walkable = Rect.fromLTRB(40, 200, width - 40, height - 40);

  /// The polluted lake (an ellipse inscribed in this rect).
  static const Rect lake = Rect.fromLTWH(110, 820, 660, 420);

  /// Hand pump (water source) beside the lake.
  static const Offset handPump = Offset(860, 820);

  /// Collection station with four bins (origin = bottom centre).
  static const Offset station = Offset(1200, 330);

  /// Compost heap beside the station; produces seeds in phase 2.
  static const Offset compost = Offset(1470, 345);

  /// Empty soil patches where seeds can be planted.
  static const List<Offset> soilPatches = [
    Offset(1520, 640),
    Offset(1820, 560),
    Offset(2120, 660),
    Offset(1660, 930),
    Offset(1990, 1010),
    Offset(1340, 1120),
  ];

  /// Existing struggling saplings (with tree guards) to rescue.
  static const List<(Offset, TreeSpecies)> existingTrees = [
    (Offset(560, 560), TreeSpecies.neem),
    (Offset(2210, 1220), TreeSpecies.mango),
    (Offset(960, 1220), TreeSpecies.jamun),
    (Offset(1060, 700), TreeSpecies.apta),
  ];

  /// Decorative props (y-sorted): street lamps, benches, a parked taxi...
  static const List<Offset> lamps = [
    Offset(300, 210),
    Offset(1000, 210),
    Offset(1900, 210),
  ];
  static const List<Offset> benches = [Offset(1480, 230)];

  /// Dhuaan hovers above the skyline here during the boss phase.
  static const Offset bossHome = Offset(1400, -230);
}
