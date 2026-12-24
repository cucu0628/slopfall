/// Chest tiers. A rarer chest holds more things and rolls them from better
/// odds; `loot` gives the chance of every entry of `rarities` (perks.dart),
/// so tier and loot rarity share the same four steps.
class ChestTier {
  final String name;
  final String color;

  /// How often a champion elite / a boss drops this tier (sums to 1).
  final double champion;
  final double boss;

  /// Things inside, and the chance of one more.
  final int reels;
  final double extra;

  final List<double> loot;

  /// The best thing inside is at least this rare.
  final int atLeast;

  const ChestTier({
    required this.name,
    required this.color,
    required this.champion,
    required this.boss,
    required this.reels,
    required this.loot,
    this.extra = 0,
    this.atLeast = 0,
  });
}

const List<ChestTier> chestTiers = [
  ChestTier(name: 'Weathered chest', color: '#d8b27a', champion: 0.70, boss: 0, reels: 1, extra: 0.2, loot: [0.84, 0.15, 0.01, 0]),
  ChestTier(name: 'Ironbound chest', color: '#6fb4ff', champion: 0.24, boss: 0.62, reels: 2, extra: 0.2, loot: [0.60, 0.33, 0.07, 0]),
  ChestTier(
    name: 'Haunted chest',
    color: '#c084ff',
    champion: 0.05,
    boss: 0.30,
    reels: 3,
    extra: 0.2,
    loot: [0.30, 0.45, 0.22, 0.03],
    atLeast: 1,
  ),
  ChestTier(name: 'Kingsgrave chest', color: '#ffc24a', champion: 0.01, boss: 0.08, reels: 5, loot: [0.20, 0.45, 0.28, 0.07], atLeast: 3),
];
