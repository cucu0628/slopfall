// Necro Lord (wave 10): skull patterns and graves from a distance. In his
// second phase he hides behind soul jars until they are smashed.

import '../../entities.dart';
import '../../fdlibm.dart';
import '../../rng.dart';
import '../../types.dart';
import 'engine.dart';

const necroLord = BossScript(
  phases: [
    BossPhase('Lord of Bones', 1.3, ['skulls', 'volley', 'raise']),
    BossPhase('Bound Souls', 1.0, ['skulls', 'graves', 'blink', 'raise']),
    BossPhase('Lich Unbound', 0.7, ['prison', 'graves', 'blink', 'volley', 'skulls']),
  ],
  moves: {'skulls': _skulls, 'volley': _volley, 'raise': _raise, 'graves': _graves, 'blink': _blink, 'prison': _prison},
  roam: _roam,
  onPhase: _onPhase,
  chase: 'blink',
  anchor: 'phylactery',
);

void _roam(BossTick b) => b.strafe(230, 330);

void _onPhase(BossTick b) => b.phase == 1 ? anchorBoss(b, 'phylactery', 3, 190) : b.summon('skeleton', 8, 120);

/// Rings of skulls, each turned to cover the gaps of the last.
bool _skulls(BossTick b) {
  final e = b.e;
  b.strafe(230, 330, 0.3);
  final n = 16 + 3 * b.phase;
  b.every(0.75, () {
    b.shots(n, 165, 0.7, e.ang + (e.t3 % 2) * tau / n / 2, 'skull');
    e.t3++;
  });
  if (e.t3 < 2 + b.phase) return false;
  e.ang += 0.17;
  return true;
}

bool _volley(BossTick b) {
  final e = b.e;
  b.strafe(230, 330, 0.3);
  b.every(0.38, () {
    b.fan(b.phase == 2 ? 5 : 3, 0.16, 300, 0.7, 'skull');
    e.t3++;
  });
  return e.t3 >= 3 + b.phase;
}

bool _raise(BossTick b) {
  if (b.e.t < 0.7) return false;
  b.summon('skeleton', 4 + 2 * b.phase, 80);
  b.s.events.add(ExplodeEvent(b.e.x, b.e.y, 90, '#9b59ff'));
  return true;
}

/// Rows of bony hands break out one after another and roll over the hero.
bool _graves(BossTick b) {
  final e = b.e;
  if (e.state == 0) {
    final a = rand(b.s) * tau, n = 5 + b.phase;
    final ux = jsCos(a), uy = jsSin(a);
    for (var i = 0; i < n; i++) {
      final off = (i - (n - 1) / 2) * 105;
      b.hazard(
        'graves',
        x: b.target.x - uy * off - ux * 480,
        y: b.target.y + ux * off - uy * 480,
        ang: a,
        len: 960,
        w: 58,
        warn: 0.8 + i * 0.17,
        dmg: 0.9,
      );
    }
    b.go(1);
  }
  b.strafe(230, 330, 0.3);
  return e.t > 1.3;
}

/// Fades out and steps from a marked rune near the hero.
bool _blink(BossTick b) {
  final e = b.e;
  switch (e.state) {
    case 0:
      final a = rand(b.s) * tau;
      e
        ..t3 = e.t3 + 1
        ..tx = b.target.x + jsCos(a) * 210
        ..ty = b.target.y + jsSin(a) * 210
        ..intangible = true;
      b.hazard('slam', x: e.tx, y: e.ty, r: 115, warn: 0.75, dmg: 1);
      b.go(1);
    case 1:
      if (e.t < 0.75) break;
      e
        ..x = e.tx
        ..y = e.ty
        ..px = e.tx
        ..py = e.ty
        ..intangible = false;
      b.shots(12 + 2 * b.phase, 190, 0.7, b.toTarget + 0.2, 'skull');
      b.go(2);
    case 2:
      if (e.t < 0.45) break;
      if (e.t3 >= b.phase) {
        if (b.phase == 2) b.expose(1.4);
        return true;
      }
      b.go(0);
  }
  return false;
}

/// Skulls close in on the hero from all sides but one.
bool _prison(BossTick b) {
  if (b.e.state == 0) {
    const n = 30, gap = 5, r = 400.0;
    final a0 = rand(b.s) * tau;
    for (var i = gap; i < n; i++) {
      final a = a0 + (i * tau) / n;
      final cx = jsCos(a), cy = jsSin(a);
      addEnemyProjectile(b.s, 'skull', b.target.x + cx * r, b.target.y + cy * r, -cx * 95, -cy * 95, b.e.dmg * 0.8, 9, 4.6);
    }
    b.go(1);
  }
  b.strafe(260, 360, 0.3);
  return b.e.t > 1.6;
}
