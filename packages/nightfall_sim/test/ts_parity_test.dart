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
        final updated = turretFinal[name];
        final result = runScenario(
          sc,
          sample,
          (s) {
            // Prism also picks up Turret during the replay. Preserve every
            // original sample until the first deployment changes gameplay.
            if (updated != null && s.tick > (name == 'prism' ? 1820 : 0)) return;
            final diff = diffFingerprints(fingerprint(s), want[row++]);
            if (diff != null) fail('diverged at tick ${s.tick}: $diff');
          },
          onSave: (s) {
            // continue from the save the TypeScript game wrote at this point
            // Compare every v5 field and verify defaults for the v6 additions.
            final expected = roundTrip(saves[name]) as Map;
            expected['v'] = 6;
            for (final p in (expected['state'] as Map)['players'] as List) {
              (p as Map).addAll(<String, int>{'bloodlustT': 0, 'bloodlustStacks': 0, 'afterimageT': 0});
              (p['stats'] as Map).addAll(<String, int>{'bloodlustCap': 0, 'critDamage': 2, 'afterimage': 0, 'shatter': 0});
            }
            expect(roundTrip(snapshot(s, 1700000000000)), expected);
            return restore(saves[name])!;
          },
        );
        if (updated == null) {
          expect(row, want.length);
        } else {
          expect(diffFingerprints(fingerprint(result), updated), isNull);
        }
      });
    }
  });
}
