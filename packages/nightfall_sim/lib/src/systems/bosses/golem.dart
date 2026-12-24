// Stone Golem (wave 20): charges that stun him if they end in a wall, slams,
// boulders and fissures. Under the stone waits a molten core.

import '../../map.dart';
import '../../rng.dart';
import '../../types.dart';
import 'engine.dart';

const golem = BossScript(
  phases: [
    BossPhase('Sleeping Mountain', 1.4, ['charge', 'slam', 'boulders']),
    BossPhase('Broken Shell', 1.1, ['charge', 'fissures', 'slam', 'boulders']),
    BossPhase('Molten Core', 0.8, ['charge', 'fissures', 'eruption', 'slam']),
  ],
  moves: {'charge': _charge, 'slam': _slam, 'boulders': _boulders, 'fissures': _fissures, 'eruption': _eruption},
  roam: _roam,
  onPhase: _onPhase,
  chase: 'charge',
);

void _roam(BossTick b) {
  b.run(b.nx, b.ny, b.sp * (1 + 0.25 * b.phase));
  if (b.phase == 2) b.every(0.7, () => b.hazard('lava', r: 38, life: 4, warn: 0.5, dmg: 0.4));
}

void _onPhase(BossTick b) {
  b.shots(b.phase == 1 ? 18 : 26, 230, 0.6, rand(b.s) * tau, 'stone');
}

/// Straight and unstoppable, except by stone.
bool _charge(BossTick b) {
  final e = b.e, s = b.s;
  switch (e.state) {
    case 0:
      e
        ..t3 = e.t3 + 1
        ..tx = b.nx
        ..ty = b.ny;
      b.hazard('path', ang: b.toTarget, len: 680, w: e.radius * 1.8, warn: e.t3 > 1 ? 0.5 : 0.8, dmg: 0);
      b.go(1);
    case 1:
      if (e.t < (e.t3 > 1 ? 0.5 : 0.8)) break;
      // already leaning on an obstacle: that one doesn't count
      e.sx = isBlocked(s.mapSeed, e.x, e.y, e.radius * 0.6) ? 1 : 0;
      b.go(2);
    case 2:
      b.run(e.tx, e.ty, 740 + 40.0 * b.phase);
      final hit = isBlocked(s.mapSeed, e.x, e.y, e.radius * 0.6);
      if (!hit) e.sx = 0;
      if (hit && e.sx == 0) {
        b.shots(12, 210, 0.6, b.toTarget + 0.2, 'stone');
        b.wave(260, 0.6, life: 0.9);
        s.events.add(const ShakeEvent(14));
        s.events.add(const SfxEvent('explode'));
        b.expose(2.6);
        return true;
      }
      if (e.t < 0.85) break;
      if (e.t3 > b.phase) return true;
      b.go(0);
  }
  return false;
}

/// A slam and its shockwave; later ones follow, each with an opening.
bool _slam(BossTick b) {
  final e = b.e;
  if (e.state == 0) {
    b.hazard('slam', r: 215, warn: 1, dmg: 1.3, leaves: b.phase == 2 ? 'lava' : '');
    b.go(1);
  }
  if (e.t < 1) return false;
  b.every(0.42, () {
    e.t3 == 0 ? b.wave(380, 0.7, life: 1.4) : b.gapWave(300, 0.7, life: 1.8);
    e.t3++;
  });
  if (e.t3 <= b.phase) return false;
  if (b.phase > 0) b.expose(1.2);
  return true;
}

/// Throws where the hero is heading: keep moving, but not straight on.
bool _boulders(BossTick b) {
  final e = b.e, p = b.target;
  b.every(0.3, () {
    final vx = (p.x - p.px) / b.dt, vy = (p.y - p.py) / b.dt;
    b.hazard('boulder', x: p.x + vx * 0.45, y: p.y + vy * 0.45, r: 72, warn: 0.85, dmg: 0.9);
    e.t3++;
  });
  return e.t3 >= 4 + 2 * b.phase;
}

/// Cracks run out from under him, then between the first ones.
bool _fissures(BossTick b) {
  final e = b.e;
  final n = 6 + b.phase;
  b.every(0.7, () {
    if (e.t3 == 0) e.ang = b.toTarget;
    starLanes(b, 'fissure', e.x, e.y, n, e.ang + e.t3 * tau / n / 2, len: 760, w: 60, warn: 0.95, dmg: 1);
    e.t3++;
  });
  return e.t3 >= 1 + b.phase;
}

bool _eruption(BossTick b) {
  final e = b.e;
  b.every(0.13, () {
    final (x, y) = e.t3 % 4 == 0 ? (b.target.x, b.target.y) : around(b, 330);
    b.hazard('boulder', x: x, y: y, r: 62, warn: 1, dmg: 0.9, leaves: 'lava');
    e.t3++;
  });
  return e.t3 >= 13;
}
