// Necro Lord: a robed lich with a staff. His robe opens over bare ribs in the
// second phase; in the last the hood is gone and he burns.

import 'dart:math' as math;

import '../heroes/shared.dart';
import 'pose.dart';

const _bone = '#ddd3b8', _glow = ['#c084ff', '#8ef0c8', '#ff4d7d'];
const _flame = ['#7a3fd0', '#2f9a7c', '#c2264f'], _core = ['#d9b8ff', '#c8ffe8', '#ffc2a8'];

void necroLord(BossPose b) {
  final p = b.p, ctx = b.ctx, r = p.r, e = b.e, ph = b.phase;
  if (b.on('blink', 1)) {
    // a few rags are all that is left of him until he steps out of the rune
    final k = b.step(0.22);
    if (k >= 1) return;
    ctx.globalAlpha = 1 - k;
    ctx.scale(1 - k * 0.7, 1 + k * 0.5);
  }
  final casting = b.on('raise') || b.on('graves') || b.on('prison') || b.on('skulls');
  final bob = b.wave(2) * 0.09, sway = b.wave(1.7) * 0.05;
  b.shadow(1.22, 0.85, 0.24);
  ctx.translate(0, bob * r);
  ctx.scale(b.side, 1);

  // soul fire at his back
  if (ph > 0) {
    for (final (i, (x, h)) in const [(-0.86, 1.0), (-0.5, 1.4), (0.5, 1.3), (0.84, 0.95)].indexed) {
      if (ph == 1 && (i == 1 || i == 2)) continue;
      b.flame(x, -0.2, 0.2, h, _flame[ph], _core[ph], i * 1.9);
    }
  }
  // cloak
  shape(p, [
    const [-0.3, -0.86],
    const [-0.98, -0.6, -1.0, 0.1],
    [-1.12, 0.66, -1.22 + sway, 1.1],
    [-0.94 + sway, 0.94],
    [-0.76 + sway, 1.28],
    [-0.5, 0.98],
    [-0.24 - sway, 1.32],
    [0.02, 1.0],
    [0.3 - sway, 1.3],
    [0.54, 0.98],
    [0.8 + sway, 1.24],
    [0.96 + sway, 0.92],
    [1.2 + sway, 1.06],
    const [1.06, 0.6, 0.96, 0.1],
    const [0.94, -0.6, 0.3, -0.86],
  ]);
  paint(p, b.c('#2b1a44'), -r * 0.9, r * 1.3);
  // robe and folds
  shape(p, [
    const [-0.34, -0.5],
    const [-0.6, 0.3, -0.62, 1.0],
    [-0.34, 1.14],
    [-0.1, 0.98],
    [0.14, 1.16],
    [0.38, 0.98],
    [0.6, 1.06],
    const [0.58, 0.3, 0.34, -0.5],
  ]);
  paint(p, b.c('#4a2c6e'), -r * 0.6, r * 1.1);
  ink(p, const [
    [-0.36, 0.3, -0.42, 0.6, -0.4, 0.92],
    [0.3, 0.42, 0.36, 0.7, 0.34, 0.92],
    [-0.04, 0.5, -0.06, 0.7, -0.02, 0.9],
  ]);
  if (ph > 0) {
    shape(p, const [
      [-0.26, -0.42],
      [-0.34, 0.1, -0.12, 0.46],
      [0.02, 0.56, 0.16, 0.44],
      [0.34, 0.08, 0.26, -0.42],
    ]);
    paint(p, '#120a1e', -r * 0.4, r * 0.5);
    // the soul caught behind the ribs
    final beat = 0.12 + 0.025 * b.wave(ph == 2 ? 9 : 5);
    ellipse(ctx, 0, r * 0.02, r * beat * 1.4, r * beat * 1.4);
    flat(p, _flame[ph]);
    ellipse(ctx, 0, r * 0.02, r * beat * 0.7, r * beat * 0.7);
    flat(p, _core[ph]);
    ink(p, const [
      [-0.24, -0.26, 0, -0.14, 0.24, -0.26],
      [-0.26, -0.08, 0, 0.06, 0.26, -0.08],
      [-0.22, 0.12, 0, 0.26, 0.22, 0.12],
      [0, -0.4, 0, 0.0, 0, 0.36],
    ], color: _bone, width: 0.075);
  } else {
    // a chain with a small skull
    ink(p, const [[-0.36, -0.34, 0, 0.16, 0.36, -0.34]], color: '#a98a4a', width: 0.07);
    b.bead(0, -0.06, 0.12, _bone);
    ink(p, const [[-0.05, -0.07, -0.05, -0.06, -0.04, -0.05], [0.05, -0.07, 0.05, -0.06, 0.04, -0.05]], width: 0.06);
  }
  // pauldrons of bone
  for (final s in [-1.0, 1.0]) {
    shape(p, [
      [s * 0.28, -0.72],
      [s * 0.8, -0.92, s * 1.0, -0.46],
      [s * 1.22, -0.62],
      [s * 1.06, -0.24],
      [s * 0.7, -0.4, s * 0.34, -0.36],
    ]);
    paint(p, '#6d6488', -r * 0.9, -r * 0.2);
    ink(p, [[s * 0.44, -0.66, s * 0.66, -0.6, s * 0.86, -0.36]], width: 0.05);
  }
  _staff(b, casting);
  _skull(b);
  // skulls keep him company
  if (e.move != 'blink') {
    for (var i = 0; i < 3; i++) {
      final a = b.t * 1.5 + i * tau / 3, x = math.cos(a) * 1.55, y = math.sin(a) * 0.5 + 0.1;
      b.bead(x, y, 0.15, _bone);
      ctx.beginPath();
      ctx.rect((x - 0.08) * r, (y + 0.09) * r, 0.16 * r, 0.1 * r);
      flat(p, _bone);
      for (final o in [-0.055, 0.055]) {
        ellipse(ctx, (x + o) * r, y * r, r * 0.035, r * 0.045);
        flat(p, i == 0 ? _glow[ph] : outline);
      }
    }
  }
  ctx.globalAlpha = 1;
}

void _staff(BossPose b, bool casting) {
  final p = b.p, r = p.r, ctx = b.ctx;
  // sleeve and hand; raised to cast
  final up = casting ? 0.34 : 0.0;
  shape(p, [
    const [0.5, -0.46],
    [0.98, -0.3 - up, 1.02, 0.02 - up],
    [1.0, 0.34 - up, 0.78, 0.24 - up],
    const [0.7, 0.0, 0.42, -0.1],
  ]);
  paint(p, b.c('#3b2359'), -r * 0.5, r * 0.4);
  ctx.save();
  ctx.translate(r * 0.98, r * (0.06 - up));
  ctx.rotate(0.07 + b.wave(1.7) * 0.03);
  ctx.beginPath();
  ctx.roundRect(-r * 0.05, -r * 1.1, r * 0.1, r * 2.1, r * 0.04);
  paint(p, '#5a4332', -r, r);
  // two horns holding the light
  for (final s in [-1.0, 1.0]) {
    shape(p, [
      const [0.0, -0.98],
      [s * 0.42, -1.1, s * 0.3, -1.66],
      [s * 0.18, -1.3, 0.0, -1.2],
    ]);
    paint(p, _bone, -r * 1.7, -r);
  }
  final s = 0.15 + (casting ? 0.05 : 0) + 0.02 * b.wave(6);
  b.bead(0, -1.46, s, _flame[b.phase]);
  ellipse(ctx, -r * 0.02, -r * 1.49, r * s * 0.5, r * s * 0.5);
  flat(p, _core[b.phase]);
  ctx.restore();
  // finger bones around the shaft
  for (var i = 0; i < 3; i++) {
    ctx.beginPath();
    ctx.roundRect(r * 0.87, r * (-0.04 - up + i * 0.08), r * 0.22, r * 0.075, r * 0.03);
    paint(p, _bone, r * (-0.1 - up), r * (0.3 - up));
  }
}

void _skull(BossPose b) {
  final p = b.p, r = p.r, ctx = b.ctx, ph = b.phase;
  final oy = b.dy * 0.03;
  if (ph < 2) {
    // hood
    shape(p, const [
      [-0.5, -0.5],
      [-0.72, -1.2, -0.14, -1.56],
      [-0.06, -1.7, -0.2, -1.84],
      [0.24, -1.72, 0.36, -1.36],
      [0.68, -1.0, 0.52, -0.48],
      [0.0, -0.26, -0.5, -0.5],
    ]);
    paint(p, b.c('#38215a'), -r * 1.8, -r * 0.3);
    shape(p, const [
      [-0.32, -0.56],
      [-0.44, -1.16, 0.08, -1.3],
      [0.52, -1.14, 0.42, -0.54],
      [0.06, -0.38, -0.32, -0.56],
    ]);
    paint(p, '#0f0818', -r * 1.3, -r * 0.4);
  } else {
    // a crown of horns
    for (final (s, h) in const [(-1.0, 0.0), (1.0, 0.0), (-0.45, 0.16), (0.5, 0.16)]) {
      shape(p, [
        [0.06 + s * 0.2, -1.04],
        [0.06 + s * 0.66, -1.24, 0.06 + s * 0.62, -1.86 - h],
        [0.06 + s * 0.36, -1.46, 0.06 + s * 0.02, -1.24],
      ]);
      paint(p, '#8d7f62', -r * 1.9, -r);
    }
  }
  // skull
  shape(p, [
    const [-0.22, -0.72],
    const [-0.36, -0.84, -0.3, -1.02],
    const [-0.2, -1.24, 0.08, -1.22],
    const [0.38, -1.22, 0.4, -0.96],
    const [0.42, -0.8, 0.3, -0.7],
    [0.28, -0.52 + (ph == 2 ? 0.08 : 0)],
    [-0.1, -0.5 + (ph == 2 ? 0.08 : 0)],
  ]);
  paint(p, _bone, -r * 1.24, -r * 0.44);
  if (p.flash) return;
  for (final x in [-0.08, 0.2]) {
    ellipse(ctx, (x + 0.02) * r, (-0.89 + oy) * r, r * 0.1, r * 0.11);
    flat(p, '#120a1e');
  }
  emberEyes(p, -0.05, -0.88 + oy, 0.28, _glow[ph], b.e.exposed > 0 ? 0.03 : 0.05);
  poly(p, const [(0.07, -0.8), (0.13, -0.72), (0.03, -0.72)]);
  flat(p, '#120a1e');
  ink(p, const [
    [-0.12, -0.63, 0.1, -0.59, 0.28, -0.63],
    [-0.04, -0.67, -0.04, -0.62, -0.03, -0.56],
    [0.06, -0.66, 0.06, -0.62, 0.06, -0.55],
    [0.16, -0.67, 0.17, -0.62, 0.17, -0.56],
  ], width: 0.035);
  if (ph > 0) ink(p, const [[0.28, -1.18, 0.2, -1.1, 0.26, -1.0]], width: 0.04);
}
