// Frost Wyrm (wave 25): a serpent whose whole body hurts. Dives, ice breath,
// a coil around the hero, and frost rings with a single way through.

import 'dart:math' as math;

import '../../combat.dart';
import '../../fdlibm.dart';
import '../../js.dart';
import '../../rng.dart';
import 'engine.dart';

const int wyrmSegments = 14;
const double wyrmGap = 22;

const frostWyrm = BossScript(
  phases: [
    BossPhase('The Pale Hunt', 1.3, ['breath', 'dive', 'icicles']),
    BossPhase('Blizzard', 1.0, ['coil', 'dive', 'breath', 'rings']),
    BossPhase('Heart of Winter', 0.7, ['avalanche', 'coil', 'dive', 'rings', 'breath']),
  ],
  moves: {'breath': _breath, 'dive': _dive, 'icicles': _icicles, 'coil': _coil, 'rings': _rings, 'avalanche': _avalanche},
  roam: _roam,
  always: _body,
  onPhase: _onPhase,
  chase: 'dive',
);

void _onPhase(BossTick b) {
  for (var i = 0; i < 2; i++) {
    b.wave(180.0 + 90 * i, 0.6, life: 2.4, gap: 0.5, ang: b.toTarget + (i == 0 ? 0.6 : -0.6));
  }
}

void _forward(BossTick b, double speed) => b.run(jsCos(b.e.ang), jsSin(b.e.ang), speed);

/// Weaves around the hero.
void _roam(BossTick b, [double pace = 1]) {
  final e = b.e;
  final side = e.id % 2 != 0 ? 1 : -1;
  final radial = b.d > 330 ? 0.9 : (b.d < 220 ? -0.7 : 0.0);
  final want = jsAtan2(b.nx * side + b.ny * radial, -b.ny * side + b.nx * radial) + jsSin(b.s.time * 3) * 0.6;
  e.ang = turnToward(e.ang, want, 2.6 * b.dt);
  _forward(b, b.sp * pace);
}

bool _breath(BossTick b) {
  final e = b.e;
  _roam(b, 0.7);
  b.every(0.55, () {
    b.fan(9 + 2 * b.phase, 0.13, 290, 0.55, 'ice', r: 7, life: 3, turn: e.t3 % 2 == 0 ? 0 : 0.065);
    e.t3++;
  });
  return e.t3 >= 1 + b.phase;
}

/// One more dive in a row per phase, each ending in a frost nova.
bool _dive(BossTick b) {
  final e = b.e;
  switch (e.state) {
    case 0: // rears up and takes aim
      e.ang = turnToward(e.ang, b.toTarget, 8 * b.dt);
      _forward(b, b.sp * 0.3);
      if (e.t < (e.t3 > 0 ? 0.3 : 0.45)) break;
      b.hazard('path', ang: e.ang, len: 560, w: e.radius * 1.9, warn: 0.4, dmg: 0);
      b.go(1);
    case 1:
      _forward(b, b.sp * 0.15);
      if (e.t >= 0.4) b.go(2);
    case 2:
      _forward(b, b.sp * 4);
      if (e.t < 1) break;
      e.t3++;
      if (e.t3 > b.phase) {
        b.wave(300, 0.7, life: 1.5);
        return true;
      }
      b.gapWave(260, 0.7, life: 1.5);
      b.go(0);
  }
  return false;
}

bool _icicles(BossTick b) {
  final e = b.e;
  _roam(b);
  b.every(0.14, () {
    final (x, y) = e.t3 == 0 ? (b.target.x, b.target.y) : around(b, 210);
    b.hazard('icicle', x: x, y: y, r: 68, warn: 1, dmg: 0.9);
    e.t3++;
  });
  return e.t3 >= 7;
}

/// Races around the hero, body closing the circle, then the middle freezes.
bool _coil(BossTick b) {
  final e = b.e;
  switch (e.state) {
    case 0:
      e
        ..tx = b.target.x
        ..ty = b.target.y
        ..sx = jsAtan2(e.y - b.target.y, e.x - b.target.x);
      b.go(1);
    case 1:
      const speed = 640.0, r = 215.0;
      // chases a point running ahead on the circle
      e.sx = jsAtan2(e.y - e.ty, e.x - e.tx) + 0.5;
      final gx = e.tx + jsCos(e.sx) * r, gy = e.ty + jsSin(e.sx) * r;
      e.ang = turnToward(e.ang, jsAtan2(gy - e.y, gx - e.x), 9 * b.dt);
      _forward(b, speed);
      if (e.t3 == 0 && e.t > 1.3) {
        e.t3 = 1;
        b.hazard('slam', x: e.tx, y: e.ty, r: 160, warn: 1.25, dmg: 1.2, leaves: b.phase == 2 ? 'frost' : '');
      }
      if (e.t >= 2) b.go(2); // lets go in time to get out
    case 2:
      _roam(b, 1.2);
      if (e.t >= 0.6) return true;
  }
  return false;
}

/// Lies still and sends out rings of frost with one opening each.
bool _rings(BossTick b) {
  final e = b.e;
  e.ang += 1.2 * b.dt;
  _forward(b, b.sp * 0.45);
  if (e.t < 0.5) return false;
  b.every(0.95, () {
    // the way through is never far from where the hero stands
    b.wave(235, 0.8, life: 3, gap: 0.42, ang: b.toTarget + randRange(b.s, -1.1, 1.1));
    e.t3++;
  });
  if (e.t3 < 2 + b.phase) return false;
  b.expose(1.8);
  return true;
}

/// Rows of icicles roll over the hero; every row has a hole.
bool _avalanche(BossTick b) {
  final e = b.e;
  _roam(b);
  if (e.state == 0) {
    final a = rand(b.s) * tau, ux = jsCos(a), uy = jsSin(a);
    for (var row = 0; row < 5; row++) {
      final hole = 2 + (rand(b.s) * 5).floor();
      final along = (row - 2) * 120;
      for (var i = 0; i < 9; i++) {
        if (i == hole) continue;
        final off = (i - 4) * 112;
        b.hazard(
          'icicle',
          x: b.target.x + ux * along - uy * off,
          y: b.target.y + uy * along + ux * off,
          r: 60,
          warn: 0.9 + row * 0.38,
          dmg: 0.9,
        );
      }
    }
    b.go(1);
  }
  return e.t > 2;
}

/// Drops a segment every [wyrmGap] units travelled; they hurt on contact.
void _body(BossTick b) {
  final e = b.e, s = b.s;
  if (e.trail.length < 2 || hypot(e.x - e.trail[0], e.y - e.trail[1]) >= wyrmGap) {
    e.trail.insertAll(0, [e.x, e.y]);
    if (e.trail.length > wyrmSegments * 2) e.trail.length = wyrmSegments * 2;
  }
  if (e.ward > 0) return;
  for (final p in s.players) {
    if (p.dead) continue;
    for (var i = 2; i < e.trail.length; i += 2) {
      final r = wyrmSegmentRadius(e.radius, i ~/ 2) + p.radius * 0.7;
      final dx = p.x - e.trail[i], dy = p.y - e.trail[i + 1];
      if (dx * dx + dy * dy < r * r) {
        hurtPlayer(s, p, e.dmg * 0.6);
        break;
      }
    }
  }
}

double wyrmSegmentRadius(double head, int index) => head * math.max(0.35, 0.85 - index * 0.035);
