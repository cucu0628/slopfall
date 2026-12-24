// Treasure chests: which tier drops and what is inside. Opening one grants
// everything at once; the player then watches it being revealed
// (`Player.chests`) while the run is frozen, and acknowledges it with `choose`.

import 'dart:math' as math;

import '../content/chests.dart';
import '../content/perks.dart';
import '../content/weapons.dart';
import '../map.dart' show hash;
import '../rng.dart';
import '../types.dart';
import 'leveling.dart';

/// Tier of the chest that pickup [id] becomes. Hashed instead of drawn from
/// the run's RNG: a drop must not shift every later spawn.
int rollChestTier(GameState s, int id, {required bool boss}) {
  var r = hash(s.mapSeed, id, s.wave.n, 77) / 4294967296;
  for (var i = chestTiers.length - 1; i > 0; i--) {
    final chance = boss ? chestTiers[i].boss : chestTiers[i].champion;
    if (r < chance) return i;
    r -= chance;
  }
  return boss ? 1 : 0;
}

/// Levels (or stacks) one piece of loot is worth. Perks gain a single level
/// whose strength follows the rarity instead (`Rarity.mul`).
int lootSteps(UpgradeOption o) => o.kind == 'weapon' || o.kind == 'bonus' ? o.rarity + 1 : 1;

int _rollLoot(GameState s, ChestTier tier) {
  var r = rand(s);
  for (var i = tier.loot.length - 1; i > 0; i--) {
    if (r < tier.loot[i]) return i;
    r -= tier.loot[i];
  }
  return 0;
}

T _any<T>(GameState s, List<T> list) => list[(rand(s) * list.length).floor()];

/// One thing of the given rarity: what the hero already owns comes first,
/// then something new, then bonus shards, so a rare reel is never blank.
UpgradeOption _loot(GameState s, Player p, int rarity) {
  var pool = upgradePool(s, p);
  if (rarity > 0) {
    pool = [
      for (final o in pool)
        if (o.kind == 'perk' && perkDefs[o.id]!.rarity)
          o.withRarity(rarity)
        else if (o.kind == 'weapon' && o.level > 1 && o.level + rarity <= maxWeaponLevel)
          UpgradeOption(kind: 'weapon', id: o.id, level: o.level + rarity, rarity: rarity),
    ];
  }
  final owned = [
    for (final o in pool)
      if (o.level > 1) o,
  ];
  if (owned.isNotEmpty) return _any(s, owned);
  if (pool.isNotEmpty) return _any(s, pool);
  final shards = [
    for (final id in bonusIds)
      if ((p.bonus[id] ?? 0) + rarity + 1 <= (bonusDefs[id]!.max ?? 1 << 30)) id,
  ];
  final id = _any(s, shards);
  return UpgradeOption(kind: 'bonus', id: id, level: (p.bonus[id] ?? 0) + rarity + 1, rarity: rarity);
}

/// Opens a chest: an evolution if a max level weapon qualifies (the player
/// picks which one afterwards) and random upgrades for the rest. The loot is
/// ordered from plain to precious, so the best reel stops last.
void openChest(GameState s, Player p, int tierIndex) {
  final at = math.max(0, math.min(tierIndex, chestTiers.length - 1));
  final tier = chestTiers[at];
  var count = tier.reels;
  if (tier.extra > 0 && rand(s) < tier.extra) count++;

  final evolves = p.weapons.where((w) => canEvolve(p, w)).firstOrNull;
  final rarity = [for (var i = 0; i < count - (evolves == null ? 0 : 1); i++) _rollLoot(s, tier)]..sort();
  if (evolves == null && rarity.last < tier.atLeast) rarity.last = tier.atLeast;

  final loot = <UpgradeOption>[];
  for (final r in rarity) {
    // applied one by one: the next roll builds on this one
    final o = _loot(s, p, r);
    applyOption(s, p, o);
    loot.add(o);
  }
  if (evolves != null) {
    p.evoQueue.add(evolves.id);
    loot.add(UpgradeOption(kind: 'evo', id: evolves.id, level: 0, rarity: rarities.length - 1));
  }
  p.chests.add(ChestOpening(at, loot));
  s.events.add(ChestEvent(p.id, at, loot));
}

/// The player has seen what was inside.
void closeChest(Player p) {
  if (p.chests.isNotEmpty) p.chests.removeAt(0);
}
