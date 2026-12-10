import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const _still = EnemyScale(hp: 1, dmg: 1, speed: 0);
const _tough = EnemyScale(hp: 1000, dmg: 1, speed: 0);

/// A Snowman with no weapons and no crits, so only the test's own hits count.
(GameState, Player) _snowman(int seed) {
  final s = createGame(seed, [const PlayerSetup('p1', 'snowman')], godMode: true);
  final p = s.players[0];
  p.weapons = [];
  p.stats.crit = 0;
  return (s, p);
}

void main() {
  group('Frost Ring and the Snowman', () {
    test('the ring always sends a shard at the nearest enemy', () {
      final s = createGame(21, [const PlayerSetup('p1', 'snowman')], godMode: true);
      final p = s.players[0];
      p.stats.crit = 0;
      // an awkward angle that the gaps of a randomly rotated ring could miss
      final e = spawnEnemy(s, 'zombie', p.x + 137, p.y + 171, _tough);
      for (var i = 0; i < 90; i++) {
        step(s, {'p1': idleCmd()});
      }
      expect(e.hp, lessThan(e.maxHp));
      expect(e.slowT, greaterThan(0));
    });

    test('shards hit chilled enemies 50% harder', () {
      double shardDamage(bool chilled) {
        final (s, p) = _snowman(22);
        final e = spawnEnemy(s, 'zombie', p.x + 300, p.y, _tough);
        if (chilled) slowEnemy(e, 0.5, 5);
        addProjectile(s, owner: p.id, src: 'frost', kind: 'shard', x: e.x, y: e.y, dmg: 10, slow: frostChill);
        step(s, {'p1': idleCmd()});
        return e.maxHp - e.hp;
      }

      expect(shardDamage(false), closeTo(10, 1e-9));
      expect(shardDamage(true), closeTo(10 * frostShatterMul, 1e-9));
    });

    test('Absolute Zero: a frozen enemy killed by a shard bursts and chills its neighbours', () {
      final (s, p) = _snowman(23);
      final victim = spawnEnemy(s, 'zombie', p.x + 300, p.y, _still);
      final near = spawnEnemy(s, 'zombie', p.x + 340, p.y, _tough);
      slowEnemy(victim, frostFreeze, 2);
      addProjectile(s, owner: p.id, src: 'frost', kind: 'shard2', x: victim.x, y: victim.y, dmg: 30, slow: frostFreeze);
      for (var i = 0; i < 3; i++) {
        step(s, {'p1': idleCmd()});
      }
      expect(victim.dead, isTrue);
      expect(near.hp, lessThan(near.maxHp));
      expect(near.slowT, greaterThan(0));
    });

    test('enemies touching the Snowman are chilled, but not ones touching other heroes', () {
      for (final (hero, chilled) in [('snowman', true), ('knight', false)]) {
        final s = createGame(24, [PlayerSetup('p1', hero)], godMode: true);
        final p = s.players[0];
        p.weapons = [];
        final e = spawnEnemy(s, 'zombie', p.x + 5, p.y, _tough);
        step(s, {'p1': idleCmd()});
        expect(e.slowT > 0, chilled, reason: hero);
      }
    });

    test('Blizzard pulses around the Snowman for its whole duration', () {
      final (s, p) = _snowman(25);
      final e = spawnEnemy(s, 'zombie', p.x + 120, p.y, const EnemyScale(hp: 100000, dmg: 1, speed: 0));
      final far = spawnEnemy(s, 'zombie', p.x + 600, p.y, _tough);
      final duration = abilityDuration(p);
      for (var i = 0; i < (duration + 0.5) * 60; i++) {
        step(s, {'p1': idleCmd(ability: i == 0)});
        // the storm follows the Snowman, so keep the target inside it
        e.x = p.x + 120;
        e.y = p.y;
      }
      final pulses = (duration / blizzardPulse).round() + 1; // + the one on cast
      expect(e.maxHp - e.hp, closeTo(pulses * 10 * abilityPower(s, p), 1e-6));
      expect(far.hp, far.maxHp);
      expect(p.abilityT, 0);
    });
  });
}
