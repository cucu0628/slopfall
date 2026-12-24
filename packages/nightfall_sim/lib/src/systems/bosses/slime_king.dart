// Slime King (wave 5): leaps, spits and slides; each phase adds a leap to the
// chain and more goo to the ground.

import 'dart:math' as math;

import '../../fdlibm.dart';
import '../../rng.dart';
import 'engine.dart';

const double kingCrouch = 0.5;

/// The shorter crouch between two leaps.
const double kingHop = 0.3;
const double kingAir = 0.85;

const slimeKing = BossScript(
  phases: [
    BossPhase('The Gelatinous Throne', 1.6, ['leap', 'spit', 'leap']),
    BossPhase('Divided Kingdom', 1.2, ['leap', 'slide', 'spit']),
    BossPhase('Royal Flood', 0.9, ['leap', 'slide', 'flood', 'spit']),
  ],
  moves: {'leap': _leap, 'spit': _spit, 'slide': _slide, 'flood': _flood},
  roam: _roam,
  onPhase: _onPhase,
  chase: 'leap',
);

void _roam(BossTick b) {
  b.run(b.nx, b.ny, b.sp * (1 + 0.15 * b.phase));
  if (b.phase == 2) {
    b.every(0.55, () => b.hazard('goo', r: 34, life: 5, dmg: 0));
  }
}

void _onPhase(BossTick b) => b.phase == 1 ? b.summon('slime', 4, 110) : b.summon('slime', 2, 130, elite: true);

/// One more leap in a row per phase (t3 counts them); only the last sends out
/// shockwaves, and it winds him.
bool _leap(BossTick b) {
  final e = b.e;
  final chained = e.t3 > (e.state == 0 ? 0 : 1);
  final crouch = chained ? kingHop : kingCrouch;
  switch (e.state) {
    case 0:
      e
        ..t3 = e.t3 + 1
        ..tx = b.target.x
        ..ty = b.target.y;
      b.hazard('slam', x: e.tx, y: e.ty, r: e.radius + 75, warn: crouch + kingAir, dmg: 1.2);
      b.go(1);
    case 1:
      if (e.t < crouch) break;
      e
        ..sx = e.x
        ..sy = e.y
        ..intangible = true;
      b.go(2);
    case 2:
      final k = math.min(1.0, e.t / kingAir);
      e.x = e.sx + (e.tx - e.sx) * k;
      e.y = e.sy + (e.ty - e.sy) * k;
      if (k < 1) break;
      e.intangible = false;
      if (b.phase > 0) b.hazard('goo', r: 95, life: 6, dmg: 0);
      if (e.t3 <= b.phase) {
        b.go(0);
        break;
      }
      b.wave(320, 0.8);
      if (b.phase > 0) {
        b.gapWave(190, 0.8, life: 2.2);
        b.expose(1.6);
      }
      return true;
  }
  return false;
}

/// Lobs goo at and around the hero.
bool _spit(BossTick b) {
  if (b.e.state == 0) {
    final n = 3 + 2 * b.phase;
    for (var i = 0; i < n; i++) {
      final (x, y) = i == 0 ? (b.target.x, b.target.y) : around(b, 230);
      b.hazard('glob', x: x, y: y, r: 58, warn: 0.9 + i * 0.1, dmg: 0.8, leaves: b.phase > 0 ? 'goo' : '');
    }
    b.go(1);
  }
  return b.e.t > 0.8;
}

/// Flattens himself and slides, leaving a trail.
bool _slide(BossTick b) {
  final e = b.e;
  switch (e.state) {
    case 0:
      e
        ..tx = b.nx
        ..ty = b.ny;
      b.hazard('path', ang: b.toTarget, len: 640, w: e.radius * 1.9, warn: 0.7, dmg: 0);
      b.go(1);
    case 1:
      if (e.t >= 0.7) b.go(2);
    case 2:
      b.run(e.tx, e.ty, 780);
      b.every(0.11, () => b.hazard('goo', r: 46, life: 5, dmg: 0));
      if (e.t >= 0.8) return true;
  }
  return false;
}

/// A closing ring of goo, then one in its middle: out through the splashes.
bool _flood(BossTick b) {
  final e = b.e;
  switch (e.state) {
    case 0:
      e
        ..tx = b.target.x
        ..ty = b.target.y;
      final a0 = rand(b.s) * tau;
      for (var i = 0; i < 9; i++) {
        final a = a0 + (i * tau) / 9;
        b.hazard('glob', x: e.tx + jsCos(a) * 165, y: e.ty + jsSin(a) * 165, r: 60, warn: 0.95, dmg: 0.8);
      }
      b.hazard('slam', x: e.tx, y: e.ty, r: 125, warn: 1.85, dmg: 1.1, leaves: 'goo');
      b.go(1);
    case 1:
      if (e.t >= 1.7) return true;
  }
  return false;
}
