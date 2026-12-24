// Brood Mother (wave 15): eggs, webs and pounces; later she drops on the hero
// from above and drowns the ground in venom.

import '../../fdlibm.dart';
import '../../js.dart';
import '../../rng.dart';
import 'engine.dart';

/// Seconds between the shadow standing still and her landing.
const double broodFall = 0.85;

const broodMother = BossScript(
  phases: [
    BossPhase('The Nest', 1.3, ['webs', 'eggs', 'pounce']),
    BossPhase('Woven Trap', 1.0, ['strands', 'pounce', 'eggs', 'drop']),
    BossPhase('Starving', 0.7, ['venom', 'drop', 'pounce', 'strands', 'webs']),
  ],
  moves: {'webs': _webs, 'eggs': _eggs, 'pounce': _pounce, 'strands': _strands, 'drop': _drop, 'venom': _venom},
  roam: _roam,
  onPhase: _onPhase,
  chase: 'drop',
);

/// Skitters in bursts.
void _roam(BossTick b) {
  if (jsMod(b.s.time, 1.4) < 0.9) b.run(b.nx, b.ny, b.sp * (1.2 + 0.1 * b.phase));
}

void _onPhase(BossTick b) => b.phase == 1 ? b.summon('egg', 5, 100) : b.summon('swarm', 10, 120);

bool _webs(BossTick b) {
  final e = b.e;
  b.every(0.5, () {
    b.fan(5 + b.phase, 0.22, 250, 0.35, 'web', r: 10, turn: e.t3 % 2 == 0 ? 0 : 0.11);
    e.t3++;
  });
  return e.t3 >= 1 + b.phase;
}

bool _eggs(BossTick b) {
  if (b.e.t < 0.5) return false;
  b.summon('egg', b.phase == 0 ? 3 : 4, 80);
  return true;
}

/// One more pounce in a row per phase; she tumbles after the last.
bool _pounce(BossTick b) {
  final e = b.e;
  final wait = e.t3 > 1 ? 0.4 : 0.55;
  switch (e.state) {
    case 0:
      e
        ..t3 = e.t3 + 1
        ..tx = b.nx
        ..ty = b.ny;
      b.hazard('path', ang: b.toTarget, len: 330, w: e.radius * 1.7, warn: e.t3 > 1 ? 0.4 : 0.55, dmg: 0);
      b.go(1);
    case 1:
      if (e.t >= wait) b.go(2);
    case 2:
      b.run(e.tx, e.ty, 700);
      if (e.t < 0.45) break;
      if (e.t3 <= b.phase) {
        b.go(0);
        break;
      }
      b.wave(260, 0.6, life: 1.1);
      if (b.phase > 0) b.expose(1.3);
      return true;
  }
  return false;
}

/// Taut strands cross where the hero stands, then again in between.
bool _strands(BossTick b) {
  final e = b.e;
  b.every(0.65, () {
    final a = e.t3 == 0 ? rand(b.s) * tau : e.ang + tau / 12;
    e.ang = a;
    starLanes(b, 'strand', b.target.x, b.target.y, 6, a, len: 520, w: 34, warn: 0.85, dmg: 0.7);
    e.t3++;
  });
  return e.t3 >= 1 + b.phase;
}

/// Up on her thread and out of sight; the shadow follows, then she falls.
bool _drop(BossTick b) {
  final e = b.e;
  switch (e.state) {
    case 0:
      e
        ..intangible = true
        ..t3 = e.t3 + 1;
      b.go(1);
    case 1:
      if (b.d > 12) b.run(b.nx, b.ny, b.d > 500 ? 900 : 360);
      if (e.t < (e.t3 > 1 ? 0.8 : 1.5)) break;
      b.hazard('slam', r: 105, warn: broodFall, dmg: 1.3);
      b.go(2);
    case 2:
      if (e.t < broodFall) break;
      e.intangible = false;
      b.wave(300, 0.7);
      if (e.t3 < b.phase) {
        b.go(3);
        break;
      }
      b.expose(1.5);
      return true;
    case 3:
      if (e.t >= 0.35) b.go(0);
  }
  return false;
}

/// Spins and sprays a widening spiral of venom around herself.
bool _venom(BossTick b) {
  final e = b.e;
  b.every(0.1, () {
    final a = e.ang + e.t3 * 2.4, r = 80 + e.t3 * 19;
    b.hazard('glob', x: e.x + jsCos(a) * r, y: e.y + jsSin(a) * r, r: 50, warn: 0.8, dmg: 0.8, leaves: 'venom');
    e.t3++;
  });
  if (e.t3 < 16) return false;
  e.ang += 1.1;
  return true;
}
