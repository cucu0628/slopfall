// Stone Golem: a walking ruin. Plates fall off in the second phase; what is
// left in the last is a molten core holding burnt slabs together.

import 'dart:math' as math;

import '../heroes/shared.dart';
import 'pose.dart';

const _stone = ['#94836d', '#85735f', '#4b4048'], _dark = ['#6f6151', '#64564a', '#382f38'];

void stoneGolem(BossPose b) {
  final p = b.p, ctx = b.ctx, r = p.r, e = b.e, ph = b.phase;
  final stone = b.c(_stone[ph]), dark = b.c(_dark[ph]);
  final glow = 0.5 + 0.5 * b.wave(ph == 2 ? 6 : 3);
  final hot = ph == 0 ? '#e0913a' : '#ff7a1f';
  // fists up for a slam, then down
  var raise = 0.0, lean = 0.0;
  if (b.on('slam')) raise = e.t < 0.88 ? b.step(0.5) : math.max(-0.35, 1 - (e.t - 0.88) * 14);
  if (b.on('boulders') || b.on('eruption')) raise = 0.4 + 0.4 * b.wave(10);
  if (b.on('fissures')) raise = -0.35 + 0.5 * b.wave(9).abs();
  if (b.on('charge')) lean = e.state == 1 ? -0.14 * b.step(0.5) : 0.24;
  if (e.exposed > 0) {
    lean = 0.16 + b.wave(3) * 0.03;
    raise = -0.4;
  }
  final walk = b.on('charge', 2) ? b.t * 22 : b.t * 5;
  final resting = e.exposed > 0 || b.on('slam') || b.on('charge', 1);
  final step = resting ? 0.0 : math.sin(walk), shake = b.on('charge', 1) ? b.wave(60) * 0.03 : 0.0;
  b.shadow(0.98, 1.25, 0.32);
  ctx.scale(b.on('charge') ? (e.tx < 0 ? -1 : 1) : b.side, 1);
  ctx.translate(shake * r, 0);

  for (final (s, k) in [(-1.0, step), (1.0, -step)]) {
    final up = math.max(0.0, k) * 0.12;
    poly(p, [(s * 0.2, 0.5), (s * 0.62, 0.44), (s * 0.74, 0.98 - up), (s * 0.5, 1.08 - up), (s * 0.16, 1.02 - up)]);
    paint(p, dark, r * 0.4, r * 1.1);
  }
  ctx.save();
  ctx.translate(0, r * 0.7);
  ctx.rotate(lean);
  ctx.translate(0, -r * (0.7 + step.abs() * 0.03));

  _arm(b, -1, raise, dark, hot, step);
  if (ph == 2) {
    // the core burns through the gaps
    ellipse(ctx, 0, -r * 0.1, r * 0.74, r * 0.8);
    paint(p, '#d8401a', -r * 0.9, r * 0.7);
    ellipse(ctx, r * 0.04, -r * 0.06, r * (0.4 + 0.04 * glow), r * (0.46 + 0.04 * glow));
    flat(p, '#ff9a2a');
    ellipse(ctx, r * 0.06, -r * 0.04, r * 0.22, r * 0.26);
    flat(p, '#ffe08a');
    for (final (i, x) in const [-0.5, -0.12, 0.3].indexed) {
      b.flame(x, -0.76, 0.17, 0.62 + (i == 1 ? 0.24 : 0), '#e0481c', '#ffc24a', i * 2.1);
    }
    for (final slab in const [
      [(-0.94, -0.62), (-0.42, -0.98), (-0.24, -0.54), (-0.56, -0.18), (-0.98, -0.2)],
      [(0.36, -0.94), (0.92, -0.6), (0.96, -0.12), (0.5, -0.22), (0.3, -0.56)],
      [(-0.84, -0.02), (-0.44, 0.06), (-0.3, 0.44), (-0.6, 0.66), (-0.86, 0.42)],
      [(0.4, 0.14), (0.86, 0.06), (0.84, 0.46), (0.5, 0.7), (0.22, 0.46)],
      [(-0.2, 0.34), (0.14, 0.3), (0.3, 0.62), (0.0, 0.8), (-0.3, 0.66)],
    ]) {
      poly(p, slab);
      paint(p, stone, -r, r * 0.8);
    }
  } else {
    poly(p, const [(-1.0, -0.56), (-0.62, -0.98), (0.1, -1.04), (0.74, -0.92), (1.02, -0.44), (0.86, 0.24), (0.62, 0.74), (0.04, 0.84), (-0.58, 0.76), (-0.9, 0.22)]);
    paint(p, stone, -r * 1.05, r * 0.85);
    // slabs of the old wall he is made of
    ink(p, const [
      [-0.94, -0.3, -0.5, -0.34, -0.3, -0.18],
      [-0.3, -0.18, -0.2, 0.2, -0.36, 0.72],
      [0.94, -0.18, 0.6, -0.1, 0.44, 0.06],
      [0.44, 0.06, 0.5, 0.4, 0.4, 0.76],
      [-0.2, -0.98, -0.24, -0.6, -0.3, -0.2],
      [-0.84, 0.24, -0.6, 0.2, -0.36, 0.26],
    ], width: 0.05);
    // moss
    shape(p, const [
      [-1.0, -0.56],
      [-0.62, -0.98],
      [-0.2, -1.02],
      [-0.3, -0.82, -0.46, -0.86],
      [-0.52, -0.62, -0.68, -0.72],
      [-0.78, -0.46, -1.0, -0.56],
    ]);
    paint(p, b.c('#5d7340'), -r, -r * 0.4);
    if (!p.flash) {
      final cracks = ph == 0
          ? const [[0.04, -0.3, -0.02, -0.1, 0.06, 0.02], [0.06, 0.02, 0.2, 0.1, 0.1, 0.3], [0.06, 0.02, -0.08, 0.1, -0.12, 0.2]]
          : const [
              [0.04, -0.5, -0.1, -0.2, 0.06, 0.02], [0.06, 0.02, 0.3, 0.2, 0.12, 0.66], [0.06, 0.02, -0.2, 0.1, -0.56, 0.02], //
              [0.06, 0.02, 0.4, -0.1, 0.72, -0.5], [-0.24, 0.08, -0.3, 0.3, -0.5, 0.46],
            ];
      ink(p, cracks, width: ph == 0 ? 0.13 : 0.19);
      ink(p, cracks, color: hot, width: ph == 0 ? 0.06 : 0.11);
      ink(p, cracks, color: '#ffd27a', width: 0.02 + 0.03 * glow);
    }
  }
  // a small head sunk between the shoulders
  final hx = 0.12, hy = -0.86 + b.dy * 0.03;
  poly(p, [(hx - 0.34, hy - 0.2), (hx - 0.2, hy - 0.42), (hx + 0.24, hy - 0.44), (hx + 0.4, hy - 0.18), (hx + 0.36, hy + 0.24), (hx + 0.08, hy + 0.36), (hx - 0.26, hy + 0.24)]);
  paint(p, ph == 2 ? dark : stone, (hy - 0.44) * r, (hy + 0.36) * r);
  poly(p, [(hx - 0.32, hy - 0.14), (hx + 0.42, hy - 0.16), (hx + 0.36, hy + 0.0), (hx - 0.26, hy + 0.02)]);
  flat(p, outline);
  emberEyes(p, hx - 0.06, hy - 0.06, 0.26, e.exposed > 0 ? '#8a5a34' : (ph == 0 ? '#ffc35c' : '#ff6a1a'), 0.06);
  ink(p, [
    [hx - 0.12, hy + 0.16, hx + 0.04, hy + 0.13, hx + 0.24, hy + 0.17],
    [hx - 0.38, hy - 0.2, hx + 0.02, hy - 0.12, hx + 0.44, hy - 0.22],
  ], width: 0.06);
  _arm(b, 1, raise, stone, hot, -step);
  ctx.restore();
}

void _arm(BossPose b, double s, double raise, Object color, String hot, double swing) {
  final p = b.p, r = p.r, ctx = b.ctx;
  final sx = s * 0.98, fx = s * (1.32 - raise.abs() * 0.18), fy = 0.5 - raise * 1.7 + swing * 0.08;
  // shoulder to fist
  final my = (-0.42 + fy) / 2;
  if (b.phase == 2) {
    ink(p, [[sx, -0.42, s * 1.4, my, fx, fy]], width: 0.42);
    ink(p, [[sx, -0.42, s * 1.4, my, fx, fy]], color: '#e0551c', width: 0.28);
    b.bead(s * 1.27, my, 0.24, color);
  } else {
    ink(p, [[sx, -0.42, s * 1.46, my, fx, fy]], width: 0.5);
    ink(p, [[sx, -0.42, s * 1.46, my, fx, fy]], color: color, width: 0.38);
  }
  poly(p, [(sx - s * 0.36, -0.62), (sx - s * 0.02, -0.94), (sx + s * 0.34, -0.7), (sx + s * 0.4, -0.3), (sx + s * 0.06, -0.12), (sx - s * 0.28, -0.24)]);
  paint(p, color, -r * 0.94, -r * 0.1);
  ctx.save();
  ctx.translate(fx * r, fy * r);
  poly(p, [(-0.36, -0.22), (-0.1, -0.38), (0.26, -0.34), (0.42, -0.04), (0.34, 0.3), (0.0, 0.42), (-0.32, 0.28), (-0.42, 0.02)]);
  paint(p, color, -r * 0.4, r * 0.42);
  ink(p, const [[-0.14, 0.4, -0.16, 0.2, -0.12, 0.08], [0.12, 0.38, 0.12, 0.2, 0.14, 0.08]], width: 0.055);
  if (b.phase > 0) ink(p, const [[-0.24, -0.16, 0.0, -0.06, 0.24, -0.18]], color: hot, width: 0.07);
  ctx.restore();
}
