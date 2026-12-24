import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// A fight against [type] alone: no wave spawns, a hero without weapons.
(GameState, Enemy) _arena(String type, {int seed = 3}) {
  final s = createGame(seed, [const PlayerSetup('p1', 'knight')], godMode: true);
  s.enemies = [];
  s.secret = SecretState(wave: 0, reward: s.secret.reward);
  startWave(s, 5 * (bossOrder.indexOf(type) + 1));
  s.enemies.removeWhere((e) => e.type != type);
  s.players[0].weapons = [];
  return (s, s.enemies.single);
}

void _tick(GameState s) {
  s.wave.spawnAcc = -1e9;
  s.players[0].xp = 0;
  step(s, {'p1': botInput(s, 'p1')});
}

void main() {
  group('bosses', () {
    test('every boss has three named phases and only moves that exist', () {
      for (final id in bossOrder) {
        final script = bossScripts[id]!;
        expect(script.phases, hasLength(phaseFloors.length + 1), reason: id);
        for (final p in script.phases) {
          expect(p.name, isNotEmpty);
          expect(p.moves.toSet().length, greaterThanOrEqualTo(2), reason: '$id ${p.name}');
          expect(script.moves.keys, containsAll(p.moves.toSet()), reason: '$id ${p.name}');
        }
        expect(script.moves.keys, contains(script.chase), reason: id);
        expect(script.phases.expand((p) => p.moves), containsAll(script.moves.keys), reason: '$id has an unused move');
        if (script.anchor.isNotEmpty) expect(enemyDefs, contains(script.anchor));
      }
    });

    for (final id in bossOrder) {
      test('$id uses every attack of every phase and never gets stuck', () {
        final (s, boss) = _arena(id);
        final seen = <String>{};
        for (var phase = 0; phase < 3; phase++) {
          final want = bossScripts[id]!.phases[phase].moves.toSet();
          var last = '', quiet = 0;
          final used = <String>{};
          for (var i = 0; i < 60 * 60 && used.length < want.length; i++) {
            _tick(s);
            // smash the anchors, so that the ward does not last
            for (final e in [...s.enemies]) {
              if (e.type == bossScripts[id]!.anchor) damageEnemy(s, e, e.maxHp / 60, null, 'test');
            }
            expect(boss.x.isFinite && boss.y.isFinite, isTrue);
            if (boss.move.isNotEmpty && want.contains(boss.move)) used.add(boss.move);
            quiet = boss.move == last ? quiet + 1 : 0;
            last = boss.move;
            expect(quiet, lessThan(60 * 8), reason: 'stuck in "$last"');
          }
          expect(used, want, reason: 'phase $phase');
          seen.addAll(used);
          if (phase == 2) break;
          for (var i = 0; i < 60 * 20 && boss.phase == phase; i++) {
            damageEnemy(s, boss, boss.maxHp, null, 'test');
            if (boss.phase == phase) _tick(s);
          }
          expect(boss.phase, phase + 1);
        }
        expect(seen, bossScripts[id]!.moves.keys.toSet());
      });
    }

    test('one huge hit ends a phase, not the fight; the change cannot be hurt', () {
      final (s, boss) = _arena('slimeking');
      s.eprojectiles.add(addEnemyProjectile(s, 'skull', 9999, 0, 0, 0, 1));
      expect(damageEnemy(s, boss, boss.maxHp * 5, null, 'test'), isFalse);
      expect(boss.phase, 1);
      expect(boss.hp, closeTo(boss.maxHp * phaseFloors[0], 1e-6));
      expect(s.events.whereType<BossPhaseEvent>().single.name, bossScripts['slimeking']!.phases[1].name);
      expect(s.eprojectiles.every((b) => b.dead), isTrue);

      final hp = boss.hp;
      expect(damageEnemy(s, boss, 50, null, 'test'), isFalse);
      expect(boss.hp, hp);
      expect(nearestEnemy(s, boss.x, boss.y, 10), isNot(boss)); // heroes don't aim at it either
      for (var i = 0; i < 60 * phaseWard + 2; i++) {
        _tick(s);
      }
      expect(boss.ward, 0);
      damageEnemy(s, boss, 50, null, 'test');
      expect(boss.hp, hp - 50);
    });

    test('an exposed boss takes more damage', () {
      final (s, boss) = _arena('golem');
      final hp = boss.hp;
      boss.exposed = 1;
      damageEnemy(s, boss, 100, null, 'test');
      expect(hp - boss.hp, 100 * exposedMul);
    });

    test('anchors ward the boss until they are smashed, or run out', () {
      for (final smash in [true, false]) {
        final (s, boss) = _arena('necrolord');
        damageEnemy(s, boss, boss.maxHp, null, 'test');
        final jars = s.enemies.where((e) => e.type == 'phylactery').toList();
        expect(jars, hasLength(3));
        for (var i = 0; i < 60 * 5; i++) {
          _tick(s);
        }
        expect(boss.ward, greaterThan(0));
        expect(boss.lastMove, isNotEmpty); // it fights on meanwhile
        if (smash) {
          for (final j in jars) {
            killEnemy(s, j, null);
          }
          _tick(s);
          expect(boss.exposed, greaterThan(2));
        } else {
          for (var i = 0; i < 60 * anchorTime; i++) {
            _tick(s);
          }
          expect(s.enemies.any((e) => e.type == 'phylactery'), isFalse);
        }
        expect(boss.ward, 0);
      }
    });

    test('a charge into an obstacle stuns the golem', () {
      final (s, boss) = _arena('golem');
      final p = s.players[0];
      // the nearest rock with room to run at it
      final (x, y) = [
        for (var i = 4; i < 40; i++)
          for (var k = 0; k < 24; k++) (jsCos(k * 0.26) * i * 40, jsSin(k * 0.26) * i * 40),
      ].firstWhere((at) => isBlocked(s.mapSeed, at.$1, at.$2, 5) && !isBlocked(s.mapSeed, at.$1 - 260, at.$2, 60));
      boss
        ..x = x - 260
        ..y = y
        ..move = 'charge'
        ..state = 0;
      p
        ..x = x + 120
        ..y = y;
      var stunned = false;
      for (var i = 0; i < 60 * 3 && !stunned; i++) {
        _tick(s);
        stunned = boss.exposed > 2;
      }
      expect(stunned, isTrue);
    });

    test('attacks vanish with the boss', () {
      final (s, boss) = _arena('voideye');
      for (var i = 0; i < 60 * 30 && (s.hazards.isEmpty || s.eprojectiles.isEmpty); i++) {
        _tick(s);
      }
      expect(s.hazards, isNotEmpty);
      killEnemy(s, boss, null);
      expect(s.hazards.every((h) => h.dead) && s.eprojectiles.every((b) => b.dead), isTrue);
    });

    test('a save continues in the same phase, without the attack under way', () {
      final (s, boss) = _arena('voideye');
      damageEnemy(s, boss, boss.maxHp, null, 'test'); // into the anchored phase
      for (var i = 0; i < 200; i++) {
        _tick(s);
      }
      final save = roundTrip(snapshot(s, 0))! as Map;
      final b = restore(save)!.enemies.single;
      expect((b.phase, b.move, b.ward, b.anchorT, b.intangible), (1, '', 0, 0, false));

      // older saves know no phases: the HP tells
      save['v'] = 7;
      final old = ((save['state'] as Map)['enemies'] as List).single as Map;
      old
        ..removeWhere((k, _) => const {'phase', 'move', 'lastMove', 'deck', 'ward', 'exposed', 'anchorT'}.contains(k))
        ..['hp'] = boss.maxHp * 0.2;
      expect(restore(save)!.enemies.single.phase, 2);
    });
  });

  group('boss hazards', () {
    (GameState, Player) field() {
      final s = createGame(5, [const PlayerSetup('p1', 'knight')]);
      s.enemies = [];
      s.wave.spawnAcc = -1e9;
      s.players[0].weapons = [];
      return (s, s.players[0]);
    }

    double hurt(GameState s, int ticks) {
      var sum = 0.0;
      for (var i = 0; i < ticks; i++) {
        s.wave.spawnAcc = -1e9;
        step(s, {'p1': InputCmd()});
        for (final e in s.events.whereType<PlayerHurtEvent>()) {
          sum += e.v;
        }
      }
      return sum;
    }

    test('a ring spares those standing in its opening', () {
      for (final (ang, hit) in [(0.0, false), (2.0, true)]) {
        final (s, p) = field();
        addHazard(s, 'ring', x: p.x - 150, y: p.y, r: 10, w: 14, speed: 300, len: 0.4, ang: ang, dmg: 20, life: 2);
        expect(hurt(s, 90) > 0, hit);
      }
    });

    test('a lane hits once and only on its line', () {
      for (final (off, hit) in [(0.0, true), (80.0, false)]) {
        final (s, p) = field();
        addHazard(s, 'fissure', x: p.x - 200, y: p.y + off, len: 400, w: 50, warn: 0.5, dmg: 20, life: 0.3);
        expect(hurt(s, 28), 0);
        final full = hurt(s, 60);
        expect(full > 0, hit);
        expect(full, lessThanOrEqualTo(20));
      }
    });

    test('goo slows but does not hurt, venom hurts again and again', () {
      final (s, p) = field();
      addHazard(s, 'goo', x: p.x, y: p.y, r: 60, dmg: 0, life: 5);
      expect(hurt(s, 60), 0);
      expect(p.slowT, greaterThan(0));

      final (s2, p2) = field();
      addHazard(s2, 'glob', x: p2.x, y: p2.y, r: 60, dmg: 10, warn: 0.2, life: 0.3).leaves = 'venom';
      hurt(s2, 30);
      expect(s2.hazards.any((h) => h.kind == 'venom'), isTrue);
      final once = hurt(s2, 40);
      expect(hurt(s2, 80), greaterThan(once));
    });
  });
}
