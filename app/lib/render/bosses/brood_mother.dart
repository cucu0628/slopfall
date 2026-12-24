// Brood Mother: seen from above, eight barbed legs and a skull marking on the
// abdomen. Spines break through in the second phase, venom in the last.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart' show broodFall;

import '../heroes/shared.dart';
import 'pose.dart';

const _shell = ['#6b2a48', '#5c2140', '#48203a'];

void broodMother(BossPose b) {
  final p = b.p, ctx = b.ctx, r = p.r, e = b.e, ph = b.phase;
  var lift = 0.0;
  if (b.on('drop', 1)) lift = e.t * 1500;
  if (b.on('drop', 2)) lift = math.max(0, broodFall - 0.02 - e.t) * 2600;
  final high = (lift / 700).clamp(0.0, 1.0);
  b.shadow(0.55, 1.35 * (1 - high * 0.55), 0.6 * (1 - high * 0.55));
  if (lift > 760) return;
  if (lift > 0) {
    // the thread she hangs on
    ctx.strokeStyle = 'rgba(236,232,244,0.8)';
    ctx.lineWidth = 2.5;
    ctx.beginPath();
    ctx.moveTo(0, -lift);
    ctx.lineTo(0, -lift - 800);
    ctx.stroke();
    ctx.translate(0, -lift);
  }
  final lunge = b.on('pounce', 1) || b.on('pounce', 2);
  final ang = lunge ? math.atan2(e.ty, e.tx) : math.atan2(b.dy, b.dx);
  final still = e.exposed > 0 || b.on('webs') || b.on('eggs') || b.on('strands');
  if (b.on('venom')) ctx.rotate(b.t * 7);
  ctx.rotate(ang);
  ctx.translate(r * 0.4, 0);
  // she backs up before a leap
  if (b.on('pounce', 1)) ctx.translate(-r * 0.3 * b.step(0.4), 0);

  for (final s in [-1.0, 1.0]) {
    for (var i = 0; i < 4; i++) {
      final a = s * (0.5 + i * 0.58) + (still || lift > 0 ? b.wave(3, i + s) * 0.03 : b.wave(14, i * 1.7 + s) * 0.14);
      _leg(p, a, lift > 0 ? 0.75 : (e.exposed > 0 ? 1.12 : 1), i, b.c('#3a1728'));
    }
  }
  // abdomen
  if (ph > 0) {
    for (final (x, y, a) in const [(-1.0, -0.68, -2.3), (-1.42, -0.5, -2.7), (-1.62, 0.0, 3.14), (-1.42, 0.5, 2.7), (-1.0, 0.68, 2.3)]) {
      final c = math.cos(a), sn = math.sin(a), l = 0.36;
      poly(p, [(x - sn * 0.13, y + c * 0.13), (x + c * l, y + sn * l), (x + sn * 0.13, y - c * 0.13)]);
      paint(p, '#c9b08e', (y - 0.3) * r, (y + 0.3) * r);
    }
  }
  final swell = 1 + b.wave(b.on('eggs') ? 16 : 3) * 0.025;
  ellipse(ctx, -r * 0.86, 0, r * 0.84 * swell, r * 0.76 * swell);
  paint(p, b.c(_shell[ph]), -r * 0.8, r * 0.8);
  if (!p.flash) {
    // hairs along the rim
    ink(p, [
      for (var i = 0; i < 9; i++)
        [
          -0.86 + math.cos(1 + i * 0.54) * 0.76, math.sin(1 + i * 0.54) * 0.68, //
          -0.86 + math.cos(1.05 + i * 0.54) * 0.7, math.sin(1.05 + i * 0.54) * 0.6,
          -0.86 + math.cos(1.1 + i * 0.54) * 0.62, math.sin(1.1 + i * 0.54) * 0.56,
        ],
    ], width: 0.04);
    if (ph < 2) {
      // a skull, nature's warning
      final mark = ph == 0 ? '#d9b9a0' : '#e0596a';
      ellipse(ctx, -r * 0.98, 0, r * 0.3, r * 0.32);
      flat(p, mark);
      ctx.beginPath();
      ctx.rect(-r * 0.76, -r * 0.19, r * 0.2, r * 0.38);
      flat(p, mark);
      for (final s in [-1.0, 1.0]) {
        ellipse(ctx, -r * 0.92, s * r * 0.13, r * 0.1, r * 0.09);
        flat(p, b.c(_shell[ph]));
      }
      ink(p, const [[-0.58, -0.08, -0.64, -0.08, -0.7, -0.08], [-0.58, 0.08, -0.64, 0.08, -0.7, 0.08]], width: 0.05);
    } else {
      // split open, venom glowing inside
      final glow = 0.05 + 0.012 * b.wave(8);
      for (final (c, w) in [(outline, glow * 4.6), ('#7fae1e', glow * 3), ('#dcff6e', glow * 1.2)]) {
        ink(p, const [
          [-1.56, 0.06, -1.2, -0.1, -0.9, 0.04],
          [-0.9, 0.04, -0.6, 0.12, -0.24, -0.04],
          [-1.2, -0.03, -1.14, -0.34, -0.96, -0.5],
          [-0.92, 0.04, -0.94, 0.34, -1.12, 0.54],
          [-0.62, 0.06, -0.52, -0.2, -0.56, -0.44],
        ], color: c, width: w);
      }
    }
  }
  // thorax and head
  ellipse(ctx, 0, 0, r * 0.46, r * 0.42);
  paint(p, b.c('#7e3354'), -r * 0.42, r * 0.42);
  ink(p, const [[-0.26, 0.0, -0.1, 0.0, 0.08, 0.0], [-0.12, -0.24, 0.0, -0.12, 0.1, -0.08], [-0.12, 0.24, 0.0, 0.12, 0.1, 0.08]], width: 0.045);
  // fangs, wide apart when she is about to bite
  final gape = lunge ? 0.12 : 0.03 + 0.02 * b.wave(5);
  for (final s in [-1.0, 1.0]) {
    shape(p, [
      [0.6, s * 0.12],
      [0.98, s * (0.34 + gape), 1.1, s * (0.04 + gape)],
      [0.86, s * (0.16 + gape), 0.66, s * 0.02],
    ]);
    paint(p, ph == 2 ? '#a8c43c' : '#d8c6a4', -r * 0.3, r * 0.3);
  }
  ellipse(ctx, r * 0.5, 0, r * 0.32, r * 0.34);
  paint(p, b.c('#8e3b5e'), -r * 0.34, r * 0.34);
  if (p.flash) return;
  final eye = ph == 2 ? '#d9ff5a' : (ph == 1 ? '#ff5a5a' : '#ff8aa0');
  for (final (x, y, s) in const [(0.66, -0.1, 0.075), (0.66, 0.1, 0.075), (0.56, -0.22, 0.055), (0.56, 0.22, 0.055), (0.46, -0.1, 0.045), (0.46, 0.1, 0.045)]) {
    ellipse(ctx, x * r, y * r, s * r * 1.5, s * r * 1.5);
    flat(p, outline);
    ellipse(ctx, x * r, y * r, s * r, s * r * (e.exposed > 0 ? 0.3 : 1));
    flat(p, eye);
  }
}

/// A jointed leg pointing in direction [a]; [i] counts from the front.
void _leg(Pen p, double a, double reach, int i, Object color) {
  final ctx = p.ctx;
  final bend = a > 0 ? 0.26 : -0.26, l = (i == 0 || i == 3 ? 1.0 : 0.9) * reach;
  ctx.save();
  ctx.rotate(a);
  // thigh up to the knee, then the shin tapering to a claw
  poly(p, [(0.86 * l, bend - 0.09), (0.98 * l, bend + 0.09), (1.78 * l, -bend * 0.5 + 0.02), (1.76 * l, -bend * 0.5 - 0.03)]);
  paint(p, color, -p.r * 0.3, p.r * 0.3);
  poly(p, [(0.3, -0.09), (0.3, 0.09), (0.96 * l, bend + 0.1), (0.98 * l, bend - 0.1)]);
  paint(p, color, -p.r * 0.3, p.r * 0.3);
  ellipse(ctx, 0.95 * l * p.r, bend * p.r, p.r * 0.1, p.r * 0.1);
  paint(p, '#a8506e', (bend - 0.1) * p.r, (bend + 0.1) * p.r);
  ctx.restore();
}
