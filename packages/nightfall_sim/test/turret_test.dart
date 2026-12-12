import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

GameState _game() => createGame(26, [const PlayerSetup('p', 'engineer')], godMode: true);

void main() {
  test('Overclock fills normal slots immediately and grants temporary extras', () {
    final s = _game();
    final p = s.players.single;
    p.weapons.single.level = 8;
    p.abilityLevel = 2;
    p.perks = [PerkInst(id: 'multishot')];
    refreshStats(p);
    step(s, {'p': idleCmd(ability: true)});
    expect(s.turrets, hasLength(6));
    expect(s.turrets.map((t) => (t.x, t.y)).toSet(), hasLength(6));
    p.abilityCd = 0;
    step(s, {'p': idleCmd(ability: true)});
    expect(s.turrets, hasLength(6));
    while (p.abilityT > 0) {
      step(s, {});
    }
    expect(s.turrets, hasLength(4));
  });

  test('restoring an active Overclock rebuilds the group without permanent extras', () {
    final s = _game();
    step(s, {'p': idleCmd(ability: true)});
    final resumed = restore(roundTrip(snapshot(s, 1)))!;
    expect(resumed.turrets, isEmpty);
    step(resumed, {});
    expect(resumed.turrets, hasLength(2));
    for (var i = 0; i < 370; i++) {
      step(resumed, {});
    }
    expect(resumed.turrets, hasLength(1));
  });

  test('sentries hold position nearby and relocate without resetting lifetime or cooldown', () {
    final s = _game();
    final p = s.players.single;
    placeTurret(s, p, 10);
    final t = s.turrets.single..cd = 0.5;
    final start = (t.x, t.y);
    p.x += 50;
    updateTurrets(s, dt60);
    expect((t.x, t.y), start);
    p.x += 600;
    updateTurrets(s, dt60);
    expect(hypot(t.x - p.x, t.y - p.y), lessThan(150));
    expect(t.life, closeTo(10 - 2 * dt60, 1e-8));
    expect(t.cd, closeTo(0.5 - 2 * dt60, 1e-8));
  });

  test('piercing shots use Area, Haste and Bloodlust', () {
    final s = _game();
    final p = s.players.single;
    p.perks = [PerkInst(id: 'haste'), PerkInst(id: 'bloodlust')];
    refreshStats(p);
    p.stats.crit = 0;
    placeTurret(s, p, 10);
    final t = s.turrets.single;
    final enemies = [
      for (final d in [60, 120, 180]) spawnEnemy(s, 'bat', t.x + d, t.y, const EnemyScale(hp: 100, dmg: 0, speed: 0)),
    ];
    buildGrid(s);
    updateTurrets(s, dt60);
    final shot = s.projectiles.single;
    expect(shot.radius, closeTo(5 * 1.15, 1e-8));
    expect(t.cd, lessThan(turretShotInterval));
    p.bloodlustStacks = 5;
    final before = t.cd;
    updateTurrets(s, dt60);
    expect(before - t.cd, closeTo(1.05 * dt60, 1e-8));
    for (var i = 0; i < 20; i++) {
      updateProjectiles(s, dt60);
    }
    expect(enemies.map((e) => e.maxHp - e.hp), [12, 12, 0]);
  });

  test('regrouping leaves another player’s sentries alone', () {
    final s = createGame(8, [const PlayerSetup('p', 'engineer'), const PlayerSetup('q', 'engineer')]);
    placeTurret(s, s.players.last, 10);
    final other = s.turrets.single;
    step(s, {'p': idleCmd(ability: true)});
    expect(s.turrets.where((t) => t.owner == 'q').single, same(other));
    expect(s.turrets.where((t) => t.owner == 'p'), hasLength(2));
  });
}
