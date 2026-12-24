import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('leveling, upgrades and evolutions', () {
    test('offers valid, distinct level-up choices', () {
      final s = createGame(3, [const PlayerSetup('p1', 'engineer')]);
      final p = s.players[0];
      for (var i = 0; i < 50; i++) {
        final c = rollChoices(s, p);
        expect(c.length, 3);
        expect(c.map((o) => o.kind + o.id).toSet().length, 3);
      }
    });

    test('a six-perk save can take a seventh perk, with Goldfang’s Purse still free', () {
      final s = createGame(12, [const PlayerSetup('p1', 'knight')]);
      final p = s.players.single;
      p.perks = [for (final id in perkIds.take(6)) PerkInst(id: id), PerkInst(id: secretPerk)];
      p.weapons = [for (final id in weaponIds.take(6)) WeaponInst(id: id)];
      refreshStats(p);
      final resumed = restore(roundTrip(snapshot(s, 0)))!;
      final hero = resumed.players.single;
      final options = rollChoices(resumed, hero, 40);
      expect(options.where((o) => o.kind == 'weapon' && o.level == 1), isEmpty);
      final seventh = options.firstWhere((o) => o.kind == 'perk' && o.level == 1);
      applyOption(resumed, hero, seventh);
      expect(slottedPerks(hero.perks), 7);
      expect(hero.perks, hasLength(8));
      final next = rollChoices(resumed, hero, 40);
      expect(next.where((o) => o.kind == 'perk' && o.level == 1), isEmpty);
      expect(next.any((o) => o.id == seventh.id && o.level == 2), isTrue);
    });

    test('caps slots and offers endless bonus shards once everything is maxed', () {
      final s = createGame(11, [const PlayerSetup('p1', 'knight')], godMode: true);
      final p = s.players[0];
      for (var i = 0; i < 300; i++) {
        p.choices = rollChoices(s, p);
        step(s, {'p1': idleCmd(choose: 0)});
      }
      expect(slottedWeapons(p.weapons), maxWeaponSlots);
      expect(slottedPerks(p.perks), maxPerkSlots);
      expect(p.abilityLevel, abilityMaxLevel);
      final c = rollChoices(s, p);
      expect(c.length, 3);
      expect(c.every((o) => o.kind == 'bonus'), isTrue);
      expect(p.bonus.values.fold<int>(0, (a, b) => a + b), greaterThan(0));
    });

    test('lets the player choose between evolutions they qualify for', () {
      final s = createGame(8, [const PlayerSetup('p1', 'mage')]);
      final p = s.players[0];
      p.weapons[0].level = 8;
      openChest(s, p, 0);
      expect(p.evoQueue, isEmpty); // no qualifying perk yet
      p.chests.clear();

      p.perks.addAll([PerkInst(id: 'haste'), PerkInst(id: 'area')]);
      openChest(s, p, 0);
      expect(p.chests.single.loot.last.kind, 'evo');
      step(s, {'p1': idleCmd()});
      expect(p.choices, isNull); // the chest is looked through first
      step(s, {'p1': idleCmd(choose: 0)});
      expect(p.choices?.map((o) => o.kind).toList(), ['evo', 'evo']);
      expect(p.choices?.map((o) => weaponDefs['bolt']!.evos[o.level].id).toList(), ['arcanestorm', 'prism']);

      step(s, {'p1': idleCmd(choose: 1)});
      expect(p.weapons[0].evolved, isTrue);
      expect(p.weapons[0].evo, 'prism');
      expect(s.events.any((e) => e is EvolveEvent && e.name == 'Prism Lance'), isTrue);

      // simulation keeps running with the chosen evolution
      for (var i = 0; i < 600; i++) {
        step(s, {'p1': idleCmd(choose: p.deciding ? 0 : -1)});
      }
      expect(s.projectiles.any((pr) => pr.kind == 'prism'), isTrue);
    });

    test('runs every alternative evolution without errors', () {
      for (final (weapon, evo) in [
        ('sword', 'bladedancer'),
        ('axe', 'twinreavers'),
        ('nova', 'supernova'),
        ('turret', 'mortar'),
        ('void', 'singularity'),
        ('void', 'horizon'),
      ]) {
        final s = createGame(31, [const PlayerSetup('p1', 'knight')], godMode: true);
        final p = s.players[0];
        p.weapons = [WeaponInst(id: weapon, level: 8, evolved: true, evo: evo)];
        run(s, 1500);
        expect(s.kills, greaterThan(10), reason: evo);
        expect(p.x.isFinite, isTrue);
      }
    });

    test('perk rarity scales the effect of a level-up', () {
      final s = createGame(40, [const PlayerSetup('p1', 'knight')]);
      final p = s.players[0];
      p.choices = [const UpgradeOption(kind: 'perk', id: 'might', level: 1, rarity: 2)];
      step(s, {'p1': idleCmd(choose: 0)});
      expect(p.perks[0].power, closeTo(rarities[2].mul, 1e-9));
      expect(p.stats.might, closeTo(1 + 0.1 * rarities[2].mul, 1e-9));
      // rarity rolls stay mostly common
      final counts = [0, 0, 0, 0];
      for (var i = 0; i < 400; i++) {
        for (final o in rollChoices(s, p)) {
          if (o.kind == 'perk' && perkDefs[o.id]!.rarity) counts[o.rarity]++;
        }
      }
      expect(counts[0], greaterThan(counts[1]));
      expect(counts[1], greaterThan(counts[2]));
      expect(counts[3], 0); // only chests hold legendary things
    });

    test('stops offering Time Shards at their 15 stack limit', () {
      final s = createGame(41, [const PlayerSetup('p1', 'knight')], godMode: true);
      final p = s.players[0];
      for (var i = 0; i < 300; i++) {
        p.choices = rollChoices(s, p);
        step(s, {'p1': idleCmd(choose: 0)});
      }
      p.bonus['time'] = 15;
      for (var i = 0; i < 100; i++) {
        expect(rollChoices(s, p).any((o) => o.kind == 'bonus' && o.id == 'time'), isFalse);
      }
    });

    test('formats descriptions like the TypeScript version', () {
      expect(levelDesc(weaponDefs['sword']!, 5), '-0.15s cooldown');
      expect(levelDesc(weaponDefs['sword']!, 7), '+10 damage, +15% area');
      expect(perkDefs['regen']!.desc(1), '+0.4 HP per second');
      expect(perkDefs['regen']!.desc(1.4), '+0.56 HP per second');
      expect(perkDefs['might']!.desc(1.4), '+14% damage');
      expect(perkDefs['haste']!.desc(1.8), '-14.4% weapon & ability cooldown');
    });
  });
}
