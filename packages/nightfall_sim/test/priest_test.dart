import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

GameState _run(List<String> heroes, {bool coop = true, bool godMode = false}) {
  final s = createGame(77, [for (final (i, h) in heroes.indexed) PlayerSetup('p${i + 1}', h)], coop: coop, godMode: godMode);
  s.wave.spawnAcc = -1e9; // nobody else comes
  s.enemies.clear();
  return s;
}

Enemy _foe(GameState s, double x, double y) => spawnEnemy(s, 'zombie', x, y, const EnemyScale(hp: 1e6, dmg: 0, speed: 0));

void main() {
  group('Priest', () {
    test('prayer heals the Priest and teammates nearby, not those far away', () {
      final s = _run(['priest', 'knight', 'mage']);
      s.players[2].x = 2000;
      for (final p in s.players) {
        p.hp = 50;
      }
      for (var i = 0; i < 60; i++) {
        step(s, {});
      }
      expect(s.players[0].hp, closeTo(50 + prayerHeal, 1e-6));
      expect(s.players[1].hp, closeTo(50 + prayerHeal, 1e-6));
      expect(s.players[2].hp, 50);
    });

    test('Hallowed Ground heals heroes on it and hurts and slows enemies', () {
      for (final coop in [false, true]) {
        final s = _run(['priest'], coop: coop);
        final p = s.players.single..hp = 20;
        p.weapons.clear();
        final e = _foe(s, p.x + 100, p.y);
        step(s, {'p1': idleCmd(ability: true)});
        expect(p.abilityCd, closeTo(abilityCooldown(p), 1e-9));
        for (var i = 0; i < 400; i++) {
          step(s, {});
        }
        expect(s.zones, isEmpty);
        expect(e.hp, lessThan(e.maxHp));
        expect(e.slowAmt, greaterThan(0));
        expect(p.hp, greaterThan(20 + p.stats.maxHp * 0.18));
      }
    });

    test('raises one fallen teammate per cast, for a longer cooldown', () {
      final s = _run(['priest', 'knight', 'mage', 'ranger']);
      hurtPlayer(s, s.players[1], 1e6);
      hurtPlayer(s, s.players[2], 1e6);
      dropPlayer(s, 'p4');
      final p = s.players[0];
      step(s, {'p1': idleCmd(ability: true)});
      expect(s.players.where((q) => q.dead).length, 2);
      final e = s.events.whereType<ReviveEvent>().single;
      expect(e.by, 'p1');
      final raised = s.players.firstWhere((q) => q.id == e.pid);
      expect(raised.hp, greaterThanOrEqualTo(raised.stats.maxHp * raisedHp));
      expect(p.abilityCd, closeTo(abilityCooldown(p) * raiseCooldown, 1e-9));
      // the one who left never comes back
      for (var i = 0; i < 3; i++) {
        p.abilityCd = 0;
        step(s, {'p1': idleCmd(ability: true)});
      }
      expect([for (final q in s.players) q.dead], [false, false, false, true]);
    });

    test('Smite helps the most wounded hero in reach', () {
      final s = _run(['priest', 'knight']);
      final k = s.players[1]
        ..x = 400
        ..hp = 30;
      final near = _foe(s, -90, 0), his = _foe(s, 470, 0);
      for (var i = 0; i < 60; i++) {
        step(s, {});
      }
      expect(near.hp, near.maxHp);
      expect(his.hp, lessThan(his.maxHp));
      expect(k.hp, greaterThanOrEqualTo(31));
    });
  });

  group('what only a team is offered', () {
    Set<String> offered(GameState s) => {for (final o in upgradePool(s, s.players[0])) o.id};
    final special = {...coopWeaponIds, ...coopPerkIds};

    test('never alone, always with a teammate, no longer once they have left', () {
      expect(special, {'tether', 'fellowship', 'communion', 'guardian'});
      expect(offered(_run(['knight'], coop: false)).intersection(special), isEmpty);
      final s = _run(['knight', 'mage']);
      expect(offered(s), containsAll(special));
      hurtPlayer(s, s.players[1], 1e6);
      expect(offered(s), containsAll(special)); // back with the next wave
      dropPlayer(s, 'p2');
      expect(offered(s).intersection(special), isEmpty);
      expect({...weaponIds, ...perkIds}.intersection(special), isEmpty);
    });

    test('Soul Chain sears what is between the heroes, in reach only', () {
      final s = _run(['knight', 'mage']);
      final p = s.players[0]..weapons = [WeaponInst(id: 'tether')];
      final q = s.players[1]
        ..weapons.clear()
        ..x = 300;
      final between = _foe(s, 150, 10), beside = _foe(s, 150, 200);
      for (var i = 0; i < 30; i++) {
        step(s, {});
      }
      expect(between.hp, lessThan(between.maxHp));
      expect(beside.hp, beside.maxHp);
      expect(tetheredMates(s, p, p.weapons.single), [q]);
      q.x = 700;
      expect(tetheredMates(s, p, p.weapons.single), isEmpty);
    });

    test('Lifeline heals both ends', () {
      final s = _run(['knight', 'mage']);
      s.players[0].weapons = [WeaponInst(id: 'tether', level: 8, evolved: true, evo: 'lifeline')];
      for (final p in s.players) {
        p.hp = 40;
      }
      for (var i = 0; i < 125; i++) {
        step(s, {});
      }
      for (final p in s.players) {
        expect(p.hp, closeTo(43, 0.8));
      }
    });

    test('Communion passes healing on, even at full health, but only once', () {
      final s = _run(['knight', 'mage']);
      for (final p in s.players) {
        p.perks = [PerkInst(id: 'communion', power: 2)];
        refreshStats(p);
      }
      final a = s.players[0], b = s.players[1]..hp = 10;
      healPlayer(s, a, 50);
      expect(b.hp, closeTo(10 + 50 * 0.24, 1e-9));
      expect(a.hp, a.stats.maxHp);
    });

    test('Fellowship and Guardian need company', () {
      final s = _run(['mage', 'ranger']);
      final a = s.players[0]..perks = [PerkInst(id: 'fellowship', power: 2), PerkInst(id: 'guardian', power: 2)];
      final b = s.players[1];
      refreshStats(a);
      a.stats.crit = 0;
      double blow() {
        final e = _foe(s, 0, 500);
        damageEnemy(s, e, 100, a, 'x');
        return e.maxHp - e.hp;
      }

      expect(blow(), closeTo(110, 1e-6));
      expect(guardOf(s, a), closeTo(0.08, 1e-9));
      expect(guardOf(s, b), closeTo(0.08, 1e-9));
      final hp = b.hp;
      hurtPlayer(s, b, 50);
      expect(b.hp, closeTo(hp - 46, 1e-9));
      b.x = 1000;
      expect(blow(), closeTo(100, 1e-6));
      expect(guardOf(s, a), 0);
      expect(guardOf(s, b), 0);
    });

    test('a team with all of it stays in step through a JSON round trip', () {
      final a = createGame(
        5,
        [
          for (final (i, h) in ['priest', 'knight', 'mage'].indexed) PlayerSetup('p$i', h),
        ],
        coop: true,
        godMode: true,
      );
      final builds = [('smite', 'grace'), ('tether', 'lifeline'), ('smite', 'judgement'), ('tether', 'wrath')];
      for (final (i, p) in a.players.indexed) {
        p.weapons = [for (final (id, evo) in builds.skip(i)) WeaponInst(id: id, level: 8, evolved: true, evo: evo)];
        p.perks = [for (final id in coopPerkIds) PerkInst(id: id, level: 3, power: 3)];
        refreshStats(p);
      }
      run(a, 2000);
      while (!a.zones.any((z) => z.kind == 'hallow') || !a.zones.any((z) => z.heal > 1)) {
        run(a, 1);
      }
      expect(a.kills, greaterThan(20));
      final b = GameState.fromJson(roundTrip(a.toJson()));
      run(a, 1500);
      run(b, 1500);
      expect(stateHash(b), stateHash(a));
    });
  });
}
