// Replays scenarios recorded from the original TypeScript simulation
// (test/fixtures/ts_golden.json, see tool/ts_golden/README.md) and checks the
// Dart port reproduces them bit for bit: same RNG state, same entity counts,
// same positions and HP. Also restores a save written by the TypeScript game.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:test/test.dart';

import 'fixtures/boss_final.dart';
import 'fixtures/turret_final.dart';
import 'golden_runner.dart';
import 'helpers.dart';

void main() {
  setUpAll(useTypeScriptPool);
  final data = jsonDecode(File('test/fixtures/ts_golden.json').readAsStringSync()) as Map<String, Object?>;
  final sample = data['sample'] as int;
  final rows = (data['rows'] as Map).cast<String, Object?>();
  final saves = (data['saves'] as Map).cast<String, Object?>();

  group('simulation replays', () {
    for (final sc in (data['scenarios'] as List).cast<Map<String, Object?>>()) {
      final name = sc['name'] as String;
      test(name, () {
        final want = (rows[name] as List).cast<List<Object?>>();
        var row = 0;
        final updated = bossFinal[name] ?? turretFinal[name];
        var changed = false;
        final result = runScenario(
          sc,
          sample,
          (s) {
            // Every original sample counts until the run reaches gameplay
            // that was changed on purpose: a sentry or the first boss.
            changed |= updated != null && (s.wave.bossWave || s.players.any((p) => p.weapons.any((w) => w.id == 'turret')));
            if (changed) return;
            final diff = diffFingerprints(fingerprint(s), want[row++]);
            if (diff != null) fail('diverged at tick ${s.tick}: $diff');
          },
          onSave: (s) {
            // continue from the save the TypeScript game wrote at this point
            // Compare every v5 field and verify defaults for later additions.
            final expected = roundTrip(saves[name]) as Map;
            expected['v'] = 8;
            for (final p in (expected['state'] as Map)['players'] as List) {
              (p as Map).addAll(<String, Object>{'bloodlustT': 0, 'bloodlustStacks': 0, 'afterimageT': 0, 'chests': <Object>[]});
              (p['stats'] as Map).addAll(<String, int>{
                'bloodlustCap': 0,
                'critDamage': 2,
                'afterimage': 0,
                'shatter': 0,
                'fellowship': 0,
                'communion': 0,
                'guard': 0,
              });
            }
            expect(roundTrip(snapshot(s, 1700000000000)), expected);
            return restore(saves[name])!;
          },
        );
        if (updated == null) {
          expect(row, want.length);
        } else {
          expect(changed, isTrue);
          expect(diffFingerprints(fingerprint(result), updated), isNull);
        }
      });
    }
  });
}
