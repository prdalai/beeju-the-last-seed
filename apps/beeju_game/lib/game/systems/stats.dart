/// Everything the Guardian Report and NatureNarrator need.
class GameStats {
  int score = 0;
  int wasteCollected = 0;
  int correct = 0;
  int wrong = 0;
  int combos = 0;
  int maxCombo = 0;
  int seedsPlanted = 0;
  int waterings = 0;
  double waterUsed = 0;
  int treesRescued = 0;
  int guardsRepaired = 0;
  int treesSurviving = 0;
  int hitsTaken = 0;
  double bossDamage = 0;
  bool bossDefeated = false;
  double restoration = 0;

  int get sorted => correct + wrong;

  /// Sorting accuracy 0..1 (0 when nothing was sorted).
  double get accuracy => sorted == 0 ? 0 : correct / sorted;

  Map<String, Object> toJson() => {
        'score': score,
        'wasteCollected': wasteCollected,
        'correctSorts': correct,
        'wrongSorts': wrong,
        'accuracyPercent': (accuracy * 100).round(),
        'maxCombo': maxCombo,
        'seedsPlanted': seedsPlanted,
        'waterings': waterings,
        'treesRescued': treesRescued,
        'guardsRepaired': guardsRepaired,
        'treesSurviving': treesSurviving,
        'bossDefeated': bossDefeated,
        'restorationPercent': restoration.round(),
      };
}

/// Guardian rank from a balanced, normalised performance score.
///
/// performance = 0.30·sorting + 0.30·restoration + 0.30·forest + 0.10·boss
/// where sorting = accuracy × participation (10 correct sorts = full),
/// restoration = final restoration / 100, forest = surviving trees / 6.
/// Every component is capped, so repeating one action cannot farm rank.
class RankResult {
  const RankResult(this.performance, this.title);

  final double performance;
  final String title;

  static const titles = [
    (0.0, 'Seed Keeper'),
    (0.30, 'Green Explorer'),
    (0.50, 'Nature Defender'),
    (0.70, 'Forest Guardian'),
    (0.90, 'Guardian of Earth'),
  ];

  static String titleFor(double p) {
    var t = titles.first.$2;
    for (final (min, name) in titles) {
      if (p >= min - 1e-9) t = name;
    }
    return t;
  }

  factory RankResult.from(GameStats s, {required double finalRestoration}) {
    final sorting = s.accuracy * (s.correct / 10).clamp(0.0, 1.0);
    final restoration = (finalRestoration / 100).clamp(0.0, 1.0);
    final forest = (s.treesSurviving / 6).clamp(0.0, 1.0);
    final boss = s.bossDefeated ? 1.0 : 0.0;
    final p = (0.30 * sorting + 0.30 * restoration + 0.30 * forest + 0.10 * boss).clamp(0.0, 1.0);
    return RankResult(p, titleFor(p));
  }
}
