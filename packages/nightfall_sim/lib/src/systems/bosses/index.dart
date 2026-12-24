// The bosses. Every boss has its own script file (see engine.dart for how a
// script runs); register it here by its enemy id (content/enemies.dart) and
// add it to bossOrder to make it spawn. The secret boss doesn't fight: he has
// no script and is spawned by systems/secret.dart.

import 'dart:math' as math;

import '../../types.dart';
import 'brood_mother.dart';
import 'engine.dart';
import 'frost_wyrm.dart';
import 'goldfang.dart';
import 'golem.dart';
import 'necro_lord.dart';
import 'slime_king.dart';
import 'void_eye.dart';

export 'engine.dart' show BossPhase, BossScript, anchorTime, exposedMul, phaseAt, phaseFloors, phaseWard;
export 'frost_wyrm.dart' show wyrmSegmentRadius, wyrmSegments;
export 'goldfang.dart' show coinFuse, goldfangEscape;
export 'brood_mother.dart' show broodFall;
export 'slime_king.dart' show kingAir, kingCrouch, kingHop;

final Map<String, BossScript> bossScripts = {
  'slimeking': slimeKing,
  'necrolord': necroLord,
  'broodmother': broodMother,
  'golem': golem,
  'wyrm': frostWyrm,
  'voideye': voidEye,
};

void initBoss(Enemy e) {
  if (e.type == 'goldfang') return initGoldfang(e);
  e.t = 1.5; // a moment to size each other up
}

void updateBoss(GameState s, Enemy e, Player target, double d, double nx, double ny, double sp, double dt) {
  final script = bossScripts[e.type];
  if (script != null) return runBoss(BossTick(s, e, target, d, nx, ny, sp, dt), script);
  if (e.type == 'goldfang') goldfang(s, e, d, nx, ny, sp, dt, e.hp < e.maxHp * 0.5);
}

/// HP the current phase ends at; damage stops there. 0 in the last phase and
/// for everything that has no phases.
double bossFloor(Enemy e) => e.boss && bossScripts.containsKey(e.type) ? phaseFloor(e) : 0;

void breakPhase(GameState s, Enemy e) => enterPhase(s, e, bossScripts[e.type]!);

/// A boss is dead: its attacks go with it, and with the last boss every shot.
void bossDefeated(GameState s, Enemy e) {
  clearBossHazards(s, e);
  if (s.enemies.any((o) => o.boss && !o.dead)) return;
  for (final b in s.eprojectiles) {
    b.dead = true;
  }
}

/// Continues a fight from a save: attacks under way are not kept.
void resumeBoss(Enemy e) {
  if (!bossScripts.containsKey(e.type)) return;
  e
    ..phase = math.min(phaseFloors.length, math.max(e.phase, phaseAt(e)))
    ..move = ''
    ..state = 0
    ..t = 1.5
    ..ward = 0
    ..anchorT = 0
    ..intangible = false;
}
