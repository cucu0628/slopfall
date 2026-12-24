import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

GameState _team([int n = 2, bool godMode = false]) =>
    createGame(4242, [for (var i = 0; i < n; i++) PlayerSetup('p${i + 1}', characterIds[i])], coop: true, godMode: godMode);

void main() {
  group('co-op', () {
    test('a pending choice does not stop the run', () {
      final s = _team();
      s.players[0].pendingLevels = 1;
      run(s, 1);
      final before = s.tick;
      step(s, {});
      step(s, {});
      expect(s.players[0].choices, isNotNull);
      expect(isFrozen(s), isFalse);
      expect(s.tick, before + 2);
    });

    test('a deciding hero stands still, cannot be hurt and stays safe for a moment after', () {
      final s = _team();
      final p = s.players[0]..pendingLevels = 1;
      step(s, {});
      final x = p.x, hp = p.hp;
      for (var i = 0; i < 700; i++) {
        step(s, {'p1': idleCmd(mx: 1, dash: true, ability: true)});
        hurtPlayer(s, p, 50);
      }
      expect(p.x, x);
      expect(p.hp, hp);
      expect(p.idleT, lessThan(1));
      step(s, {'p1': idleCmd(choose: 0)});
      expect(p.deciding, isFalse);
      hurtPlayer(s, p, 50);
      expect(p.hp, hp);
      expect(s.events.whereType<SfxEvent>().where((e) => e.name == 'select').single.pid, 'p1');
    });

    test('experience is shared, at the pace of a lone hero', () {
      final s = _team();
      s.enemies.clear();
      for (final p in s.players) {
        p.xpNext = 1e9;
      }
      addPickup(s, 'xp', s.players[0].x, s.players[0].y, 14);
      for (var i = 0; i < 60; i++) {
        step(s, {});
      }
      for (final p in s.players) {
        expect(p.xp, closeTo(14 / teamSpawnRate(2) * p.stats.growth, 1e-9));
      }
    });

    test('a chest holds something for everyone standing', () {
      final s = _team(3);
      hurtPlayer(s, s.players[2], 1e6);
      addPickup(s, 'chest', s.players[0].x, s.players[0].y);
      for (var i = 0; i < 60; i++) {
        step(s, {});
      }
      expect([for (final p in s.players) p.chests.length], [1, 1, 0]);
    });

    test('the fallen return with the next wave, unless they left', () {
      final s = _team(3);
      hurtPlayer(s, s.players[1], 1e6);
      dropPlayer(s, 'p3');
      step(s, {});
      expect(s.gameOver, isFalse);
      startWave(s, 2);
      expect(s.players[1].dead, isFalse);
      expect(s.players[1].hp, s.players[1].stats.maxHp * reviveHp);
      expect(s.events.whereType<ReviveEvent>().single.pid, 'p2');
      expect(s.players[2].dead, isTrue);
    });

    test('ends when nobody is left standing', () {
      final s = _team();
      dropPlayer(s, 'p2');
      hurtPlayer(s, s.players[0], 1e6);
      step(s, {});
      expect(s.gameOver, isTrue);
    });

    test('a full team stays in step through a JSON round trip', () {
      final a = _team(maxTeam, true);
      run(a, 6000);
      dropPlayer(a, 'p2');
      final b = GameState.fromJson(roundTrip(a.toJson()));
      expect(b.cfg.coop, isTrue);
      expect(b.players[1].gone, isTrue);
      expect(stateDigest(b), stateDigest(a));
      run(a, 3000);
      run(b, 3000);
      expect(stateDigest(b), stateDigest(a));
      expect(stateHash(b), stateHash(a));
    });

    test('the digest notices a small difference', () {
      final a = _team(), b = _team();
      run(a, 300);
      run(b, 300);
      expect(stateDigest(a), stateDigest(b));
      b.players[1].x += 1e-9;
      expect(stateDigest(a), isNot(stateDigest(b)));
    });

    test('a lone run is saved exactly as before', () {
      final json = createGame(1, [const PlayerSetup('p1', 'mage')]).toJson();
      expect(json['cfg'], isNot(contains('coop')));
      expect((json['players'] as List).single, isNot(contains('gone')));
    });
  });
}
