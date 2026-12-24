// Void Eye (wave 30): bullet spirals and lasers. It hides behind eyelets in
// its second phase and drags the hero in during the last.

import 'dart:math' as math;

import '../../fdlibm.dart';
import '../../rng.dart';
import 'engine.dart';

const voidEye = BossScript(
  phases: [
    BossPhase('The Unblinking', 1.2, ['spiral', 'laser', 'burst']),
    BossPhase('Many Eyes', 1.0, ['spiral', 'lattice', 'laser', 'blink']),
    BossPhase('Event Horizon', 0.7, ['pull', 'lattice', 'laser', 'blink', 'spiral']),
  ],
  moves: {'spiral': _spiral, 'laser': _laser, 'burst': _burst, 'lattice': _lattice, 'blink': _blink, 'pull': _pull},
  roam: _roam,
  onPhase: _onPhase,
  chase: 'blink',
  anchor: 'eyelet',
);

void _roam(BossTick b) => b.strafe(270, 350, 0.9);

void _onPhase(BossTick b) {
  if (b.phase == 1) return anchorBoss(b, 'eyelet', 3, 150);
  for (var i = 0; i < 6; i++) {
    final a = (i * tau) / 6;
    b.hazard('void', x: b.e.x + jsCos(a) * 190, y: b.e.y + jsSin(a) * 190, r: 60, life: 7, warn: 0.9, dmg: 0.5);
  }
}

/// Streams of orbs; from the second phase on they turn back halfway.
bool _spiral(BossTick b) {
  final e = b.e;
  b.strafe(270, 350, 0.6);
  final back = b.phase > 0 && e.t > 1.5;
  e.ang += (back ? -1.8 : 1.7) * b.dt;
  b.every(0.12 - 0.01 * b.phase, () => b.shots(3 + (b.phase + 1) ~/ 2, 190, 0.6, e.ang, 'void'));
  return e.t > (b.phase > 0 ? 3 : 2.6);
}

/// Sweeping beams, one more per phase; it tires its eye.
bool _laser(BossTick b) {
  final e = b.e;
  if (e.state == 0) {
    final dir = rand(b.s) < 0.5 ? 1 : -1, n = 1 + b.phase;
    for (var i = 0; i < n; i++) {
      b.hazard(
        'laser',
        ang: b.toTarget - dir * (n == 3 ? 0.9 : 1.2) + (i * tau) / n,
        angVel: dir * (n == 3 ? 0.62 : 0.85),
        len: 1100,
        w: 24,
        warn: 1,
        life: 2.9,
        dmg: 1,
      );
    }
    b.go(1);
  }
  if (e.t < 4) return false;
  b.shots(20, 220, 0.6, e.ang, 'void');
  b.expose(1.6);
  return true;
}

bool _burst(BossTick b) {
  final e = b.e;
  b.every(0.5, () {
    b.shots(20, 200, 0.6, b.toTarget + (e.t3 % 2) * tau / 40, 'void');
    e.t3++;
  });
  return e.t3 >= 3;
}

/// Beams cut the ground into squares; in the last phase twice, shifted.
bool _lattice(BossTick b) {
  final e = b.e;
  b.strafe(270, 350, 0.4);
  b.every(0.95, () {
    const step = 175.0, half = 520.0;
    if (e.t3 == 0) {
      e
        ..tx = b.target.x + randRange(b.s, -60, 60)
        ..ty = b.target.y + randRange(b.s, -60, 60);
    }
    final shift = e.t3 * step / 2;
    for (var i = -2; i <= 2; i++) {
      final off = i * step + shift;
      b.hazard('beam', x: e.tx + off, y: e.ty - half, ang: math.pi / 2, len: half * 2, w: 62, warn: 1.05, dmg: 0.9);
      b.hazard('beam', x: e.tx - half, y: e.ty + off, ang: 0, len: half * 2, w: 62, warn: 1.05, dmg: 0.9);
    }
    e.t3++;
  });
  return e.t3 >= b.phase && e.t > 0.6;
}

/// Closes, and opens again in the hero's way. A rift stays where it was.
bool _blink(BossTick b) {
  final e = b.e, p = b.target;
  switch (e.state) {
    case 0:
      b.hazard('void', r: 75, life: 6, warn: 0.6, dmg: 0.5);
      e
        ..t3 = e.t3 + 1
        ..tx = p.x + p.fx * 260
        ..ty = p.y + p.fy * 260
        ..intangible = true;
      b.hazard('slam', x: e.tx, y: e.ty, r: 105, warn: 0.7, dmg: 1);
      b.go(1);
    case 1:
      if (e.t < 0.7) break;
      e
        ..x = e.tx
        ..y = e.ty
        ..px = e.tx
        ..py = e.ty
        ..intangible = false;
      b.shots(14, 200, 0.6, b.toTarget + 0.22, 'void');
      b.go(2);
    case 2:
      if (e.t < 0.4) break;
      if (e.t3 >= b.phase) return true;
      b.go(0);
  }
  return false;
}

/// Everything falls toward the eye while rings with one opening roll out.
bool _pull(BossTick b) {
  final e = b.e, s = b.s;
  for (final p in s.players) {
    final dx = e.x - p.x, dy = e.y - p.y, d = math.sqrt(dx * dx + dy * dy);
    if (p.dead || d < 130 || d > 900) continue;
    p.x += (dx / d) * 90 * b.dt;
    p.y += (dy / d) * 90 * b.dt;
  }
  if (e.t > 0.7 && e.t < 3.6) {
    b.every(0.95, () => b.wave(250, 0.8, life: 3, gap: 0.45, ang: b.toTarget + randRange(s, -1, 1)));
  }
  if (e.t < 3.9) return false;
  b.expose(2);
  return true;
}
