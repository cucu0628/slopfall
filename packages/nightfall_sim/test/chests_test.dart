import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

GameState _run([int seed = 5]) => createGame(seed, [const PlayerSetup('p1', 'knight')]);

void main() {
  group('treasure chests', () {
    test('tier tables add up and get better step by step', () {
      expect(chestTiers.length, rarities.length);
      double sum(Iterable<double> v) => v.fold(0, (a, b) => a + b);
      expect(sum(chestTiers.map((t) => t.champion)), closeTo(1, 1e-9));
      expect(sum(chestTiers.map((t) => t.boss)), closeTo(1, 1e-9));
      double worth(ChestTier t) => [for (var i = 0; i < t.loot.length; i++) t.loot[i] * i].fold(0, (a, b) => a + b);
      for (var i = 0; i < chestTiers.length; i++) {
        expect(chestTiers[i].loot.length, rarities.length);
        expect(sum(chestTiers[i].loot), closeTo(1, 1e-9));
        if (i == 0) continue;
        expect(chestTiers[i].reels, greaterThan(chestTiers[i - 1].reels));
        expect(worth(chestTiers[i]), greaterThan(worth(chestTiers[i - 1])));
      }
    });

    test('bosses drop better chests, rare ones stay rare, and the RNG is left alone', () {
      final s = _run();
      final rng = s.rng;
      final champion = [0, 0, 0, 0], boss = [0, 0, 0, 0];
      for (var id = 0; id < 20000; id++) {
        champion[rollChestTier(s, id, boss: false)]++;
        boss[rollChestTier(s, id, boss: true)]++;
      }
      for (var i = 0; i < 4; i++) {
        expect(champion[i] / 20000, closeTo(chestTiers[i].champion, 0.015));
        expect(boss[i] / 20000, closeTo(chestTiers[i].boss, 0.015));
      }
      expect(s.rng, rng);
    });

    test('grants everything it shows, in every state of a build', () {
      for (var seed = 0; seed < 400; seed++) {
        final s = _run(seed), p = s.players[0];
        final tier = seed % 4;
        p.weapons = [for (final id in weaponIds.take(1 + seed % 6)) WeaponInst(id: id, level: 1 + (seed * 3) % 8)];
        p.perks = [for (final id in perkIds.take(seed % 8)) PerkInst(id: id, level: seed % 3 == 0 ? perkDefs[id]!.max : 1)];
        if (seed % 5 == 0) p.bonus['time'] = 14;
        for (final w in p.weapons) {
          w.evolved = true; // evolutions have their own test
        }
        refreshStats(p);
        openChest(s, p, tier);
        final loot = p.chests.single.loot;
        final def = chestTiers[tier];
        expect(loot.length, inInclusiveRange(def.reels, def.reels + (def.extra > 0 ? 1 : 0)));
        expect(loot.last.rarity, greaterThanOrEqualTo(def.atLeast));
        for (var i = 1; i < loot.length; i++) {
          expect(loot[i].rarity, greaterThanOrEqualTo(loot[i - 1].rarity));
        }
        // the last mention of each thing is the level the hero now has
        for (final o in {for (final o in loot) (o.kind, o.id): o}.values) {
          final got = switch (o.kind) {
            'weapon' => p.weapons.firstWhere((w) => w.id == o.id).level,
            'perk' => p.perks.firstWhere((k) => k.id == o.id).level,
            'ability' => p.abilityLevel,
            _ => p.bonus[o.id],
          };
          expect(got, o.level, reason: '$o');
        }
        expect(p.weapons.every((w) => w.level <= maxWeaponLevel), isTrue);
        expect(p.perks.every((k) => k.level <= perkDefs[k.id]!.max), isTrue);
        expect(p.bonus['time'] ?? 0, lessThanOrEqualTo(15));
      }
    });

    test('freezes the run until each chest has been looked through', () {
      final s = _run(), p = s.players[0];
      openChest(s, p, 1);
      openChest(s, p, 3);
      p.pendingLevels = 1;
      step(s, {'p1': idleCmd()});
      expect(isFrozen(s), isTrue);
      expect(s.tick, 0);
      // an opened chest survives a save
      final r = restore(roundTrip(snapshot(s, 0)))!;
      expect(r.players[0].chests.map((c) => c.tier), [1, 3]);
      expect(r.players[0].chests.last.loot, p.chests.last.loot);
      step(s, {'p1': idleCmd(choose: 0)});
      expect(p.chests.single.tier, 3);
      expect(p.choices, isNull);
      step(s, {'p1': idleCmd(choose: 0)});
      expect(p.chests, isEmpty);
      expect(p.choices, isNotNull); // the waiting level-up comes next
      step(s, {'p1': idleCmd(choose: 0)});
      expect(isFrozen(s), isFalse);
    });

    test('keeps the tier of a chest on the ground, and gives old boss chests one', () {
      final s = _run();
      addPickup(s, 'chest', 400, 0, 0, true).tier = 3;
      final save = (roundTrip(snapshot(s, 0)) as Map).cast<String, Object?>();
      expect(restore(save)!.pickups.single.tier, 3);
      ((save['state'] as Map)['pickups'] as List).single.remove('tier');
      expect(restore({...save, 'v': 6})!.pickups.single.tier, 2);
    });

    test('sums the levels a weapon jumps', () {
      final d = weaponDefs['sword']!;
      expect(levelsDesc(d, 4, 5), levelDesc(d, 5));
      expect(levelsDesc(d, 4, 7), allOf(contains('s cooldown'), contains('damage')));
    });
  });
}
