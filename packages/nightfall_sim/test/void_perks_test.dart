import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

(GameState, Player) setup([String hero = 'knight']) {
  final s = createGame(72, [PlayerSetup('p', hero)], godMode: true);
  final p = s.players.single;
  p.weapons = [WeaponInst(id: 'void')];
  p.stats.crit = 0;
  return (s, p);
}

Enemy target(GameState s, double x) => spawnEnemy(s, 'bat', x, 0, const EnemyScale(hp: 1000, dmg: 0, speed: 0));

void main() {
  test('Void Orb waits for a target, pulls and pulses, then bursts exactly once', () {
    final (s, p) = setup();
    updateWeapons(s, p, dt60);
    expect(s.zones, isEmpty);
    final center = target(s, 80);
    final other = target(s, 130);
    final boss = target(s, 140)..boss = true;
    final ghost = target(s, 100)..intangible = true;
    final far = target(s, 400);
    buildGrid(s);
    updateWeapons(s, p, dt60);
    expect(s.zones.single.x, center.x);
    for (var i = 0; i < 89; i++) {
      updateZones(s, dt60);
    }
    expect(other.kx, isNegative);
    expect(boss.kx, 0);
    expect(boss.maxHp - boss.hp, 4 * 6);
    expect(ghost.hp, ghost.maxHp);
    expect(far.hp, far.maxHp);
    updateZones(s, dt60);
    updateZones(s, dt60);
    expect(boss.maxHp - boss.hp, 8 * 6);
    expect(s.events.whereType<ExplodeEvent>(), hasLength(1));
  });

  test('both evolutions unlock and Event Horizon staggers separate targets', () {
    final (s, p) = setup();
    p.weapons.single.level = 8;
    p.perks = [PerkInst(id: 'area'), PerkInst(id: 'duration')];
    refreshStats(p);
    final choices = evoChoices(p, 'void');
    expect(choices, hasLength(2));
    applyOption(s, p, choices.last);
    for (final x in [80.0, 250.0, 420.0]) {
      target(s, x);
    }
    updateWeapons(s, p, dt60);
    expect(s.zones.map((z) => z.x), [80, 250, 420]);
    expect(s.zones.map((z) => z.delay), [0, 0.35, 0.7]);
    expect(s.zones.first.maxLife, closeTo(1.8 * 1.12, 1e-8));
  });

  test('Bloodlust caps, refreshes and speeds only weapon timers', () {
    final (s, p) = setup();
    p.perks = [PerkInst(id: 'bloodlust', level: 2, power: 2)];
    refreshStats(p);
    for (var i = 0; i < 12; i++) {
      killEnemy(s, target(s, 400), p);
    }
    expect(p.bloodlustStacks, 10);
    p.weapons.single.cd = 5;
    p.abilityCd = 5;
    step(s, {});
    expect(p.weapons.single.cd, closeTo(5 - 1.1 * dt60, 1e-9));
    expect(p.abilityCd, closeTo(5 - dt60, 1e-9));
    killEnemy(s, target(s, 400), p);
    expect(p.bloodlustT, 3);
    for (var i = 0; i < 181; i++) {
      step(s, {});
    }
    expect(p.bloodlustStacks, 0);
  });

  test('Precision scales critical hits and Shatter applies only once per affected target', () {
    final (s, p) = setup();
    p.perks = [PerkInst(id: 'precision'), PerkInst(id: 'shatter')];
    refreshStats(p);
    p.stats.crit = 1;
    final e = target(s, 80);
    double hit() {
      final hp = e.hp;
      damageEnemy(s, e, 100, p, 'void');
      return hp - e.hp;
    }

    expect(hit(), closeTo(220, 1e-8));
    slowEnemy(e, 0.9, 1);
    expect(hit(), closeTo(242, 1e-8));
    ignite(e, p.id, 2, 1);
    expect(hit(), closeTo(242, 1e-8));
    e.slowT = 0;
    p.stats.crit = 0;
    expect(hit(), closeTo(110, 1e-8));
  });

  test('Afterimage works for either dash, survives a save and expires', () {
    for (final ability in [false, true]) {
      final (s, p) = setup('ranger');
      p.perks = [PerkInst(id: 'afterimage'), PerkInst(id: 'bloodlust')];
      refreshStats(p);
      killEnemy(s, target(s, 500), p);
      step(s, {'p': idleCmd(dash: !ability, ability: ability)});
      expect(playerDmgMult(p), closeTo(1.12, 1e-9));
      final resumed = restore(roundTrip(snapshot(s, 0)))!;
      final r = resumed.players.single;
      expect(r.bloodlustStacks, 1);
      expect(r.afterimageT, 2);
      expect(playerDmgMult(r), closeTo(1.12, 1e-9));
      for (var i = 0; i < 121; i++) {
        step(resumed, {});
      }
      expect(playerDmgMult(r), 1);
    }
  });

  test('current level-ups include all new choices', () {
    final (s, p) = setup();
    p.weapons.clear();
    expect(rollChoices(s, p, 30).map((o) => o.id), containsAll(['void', 'precision', 'bloodlust', 'afterimage', 'shatter']));
  });
}
