/// Waste items, disposal destinations and the (configurable) classification.
///
/// Classification follows common Indian municipal segregation guidance
/// (wet / dry / special-care / sanitary). It is a game simplification and
/// must not be presented as a legal requirement; local rules vary, which is
/// why [WasteRules] is configurable.
enum WasteBin {
  wet('Wet', 'Food & garden'),
  dry('Dry', 'Clean recyclables'),
  special('Special care', 'Batteries & e-waste'),
  sanitary('Sanitary', 'Wrapped hygiene');

  const WasteBin(this.label, this.hint);
  final String label;
  final String hint;

  static WasteBin? tryParse(Object? s) {
    for (final b in values) {
      if (b.name == s) return b;
    }
    return null;
  }
}

enum WasteKind {
  bananaPeel('Banana peel'),
  appleCore('Apple core'),
  vegScraps('Vegetable scraps'),
  teaLeaves('Used tea leaves'),
  leftoverFood('Leftover food'),
  plasticBottle('Clean plastic bottle'),
  cardboard('Clean cardboard'),
  newspaper('Newspaper'),
  metalCan('Metal can'),
  packaging('Clean packaging'),
  battery('Used battery'),
  brokenPhone('Broken phone'),
  bulb('Expired bulb'),
  sanitaryPad('Wrapped sanitary waste'),
  diaper('Wrapped diaper');

  const WasteKind(this.label);
  final String label;

  static WasteKind? tryParse(Object? s) {
    for (final k in values) {
      if (k.name == s) return k;
    }
    return null;
  }
}

/// Configurable mapping from item to correct destination.
class WasteRules {
  const WasteRules(this.mapping);

  final Map<WasteKind, WasteBin> mapping;

  WasteBin binFor(WasteKind k) => mapping[k] ?? WasteBin.dry;
  bool isCorrect(WasteKind k, WasteBin b) => binFor(k) == b;

  static const WasteRules standard = WasteRules({
    WasteKind.bananaPeel: WasteBin.wet,
    WasteKind.appleCore: WasteBin.wet,
    WasteKind.vegScraps: WasteBin.wet,
    WasteKind.teaLeaves: WasteBin.wet,
    WasteKind.leftoverFood: WasteBin.wet,
    WasteKind.plasticBottle: WasteBin.dry,
    WasteKind.cardboard: WasteBin.dry,
    WasteKind.newspaper: WasteBin.dry,
    WasteKind.metalCan: WasteBin.dry,
    WasteKind.packaging: WasteBin.dry,
    WasteKind.battery: WasteBin.special,
    WasteKind.brokenPhone: WasteBin.special,
    WasteKind.bulb: WasteBin.special,
    WasteKind.sanitaryPad: WasteBin.sanitary,
    WasteKind.diaper: WasteBin.sanitary,
  });
}
