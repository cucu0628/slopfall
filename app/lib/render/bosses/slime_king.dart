// Slime King: a heap of jelly that has swallowed knights and wears one's
// crown. Each phase tears his mouth wider and fouls the jelly.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart' show kingAir, kingCrouch, kingHop;

import '../heroes/shared.dart';
import 'pose.dart';

const _jelly = ['#2f7fd6', '#256ab8', '#1c7a72'];
const _deep = ['#1d5296', '#1a4580', '#125048'];
const _lit = ['#8fd0ff', '#7fbcf2', '#8df0bd'];

void slimeKing(BossPose b) {
  final p = b.p, ctx = b.ctx, r = p.r, e = b.e, ph = b.phase;
  var squash = b.wave(4) * 0.035, lift = 0.0;
  if (b.on('leap', 1)) squash = 0.24 * b.step(e.t3 > 1 ? kingHop : kingCrouch);
  if (b.on('leap', 2)) {
    final k = b.step(kingAir);
    lift = math.sin(k * math.pi) * 150;
    squash = -0.16 * math.sin(k * math.pi);
  }
  if (b.on('slide')) squash = e.state == 1 ? 0.3 * b.step(0.7) : 0.34;
  if (b.on('spit')) squash = 0.16 * math.sin(b.step(0.5) * math.pi * 2);
  if (e.exposed > 0) squash = 0.2 + b.wave(9) * 0.03;
  b.shadow(0.62, 1.2 * (1 - lift / 420), 0.36 * (1 - lift / 420));
  ctx.translate(0, r * 0.6 - lift);
  ctx.scale(1 + squash, 1 - squash);
  ctx.translate(0, -r * 0.6);

  _crown(b);
  shape(p, const [
    [-1.2, 0.5],
    [-1.36, -0.22, -0.76, -0.68],
    [-0.4, -1.02, 0.06, -0.96],
    [0.62, -0.92, 0.86, -0.48],
    [1.34, 0.02, 1.22, 0.52],
    [1.04, 0.78, 0.8, 0.6],
    [0.6, 0.84, 0.36, 0.66],
    [0.1, 0.88, -0.16, 0.68],
    [-0.42, 0.88, -0.66, 0.64],
    [-0.98, 0.8, -1.2, 0.5],
  ]);
  paint(p, b.c(_jelly[ph]), -r, r * 0.8);

  // those he swallowed: a skull, ribs and a sword, drowned in the jelly
  if (!p.flash) {
    final deep = b.c(_deep[ph]);
    ctx.save();
    ctx.translate(r * -0.62, r * (0.3 + b.wave(1.3) * 0.03));
    ctx.rotate(-0.4);
    poly(p, const [(-0.05, -0.42), (0.05, -0.42), (0.06, 0.1), (0.18, 0.1), (0.18, 0.17), (0.05, 0.17), (0.04, 0.34), (-0.04, 0.34), (-0.05, 0.17), (-0.18, 0.17), (-0.18, 0.1), (-0.06, 0.1)]);
    flat(p, deep);
    ctx.restore();
    ctx.save();
    ctx.translate(r * 0.76, r * (0.24 + b.wave(1.1, 2) * 0.03));
    ctx.rotate(0.35);
    ellipse(ctx, 0, 0, r * 0.19, r * 0.17);
    flat(p, deep);
    ctx.beginPath();
    ctx.rect(-r * 0.09, r * 0.1, r * 0.18, r * 0.15);
    flat(p, deep);
    for (final x in [-0.07, 0.08]) {
      ellipse(ctx, x * r, r * 0.01, r * 0.045, r * 0.055);
      flat(p, b.c(_jelly[ph]));
    }
    ctx.restore();
    for (final (x, y, s, sp) in [(-0.2, 0.42, 0.06, 0.5), (0.3, 0.46, 0.045, 0.7), (-0.88, 0.1, 0.05, 0.6), (0.96, 0.2, 0.05, 0.4)]) {
      final k = (b.t * sp + x) % 1;
      ellipse(ctx, x * r, (y - k * 0.4) * r, s * r, s * r);
      flat(p, deep);
    }
  }
  // wet light along the shoulder
  shape(p, const [
    [-0.92, -0.1],
    [-0.92, -0.5, -0.5, -0.72],
    [-0.74, -0.44, -0.76, -0.04],
    [-0.84, 0.04, -0.92, -0.1],
  ]);
  flat(p, b.c(_lit[ph]));
  ellipse(ctx, -r * 0.36, -r * 0.76, r * 0.07, r * 0.045, -0.4);
  flat(p, b.c(_lit[ph]));
  _face(b);
}

void _crown(BossPose b) {
  final p = b.p, r = p.r, ctx = b.ctx;
  ctx.save();
  // it slips and sinks into the jelly
  ctx.translate(r * (0.06 + 0.08 * b.phase), -r * (0.92 - 0.03 * b.phase));
  ctx.rotate(0.06 + 0.13 * b.phase);
  poly(p, b.phase == 0
      ? const [(-0.5, 0.12), (-0.58, -0.5), (-0.3, -0.2), (-0.02, -0.66), (0.26, -0.2), (0.56, -0.5), (0.48, 0.12)]
      // one point has broken off
      : const [(-0.5, 0.12), (-0.58, -0.5), (-0.3, -0.2), (-0.02, -0.66), (0.24, -0.2), (0.32, -0.3), (0.38, -0.2), (0.46, -0.26), (0.48, 0.12)]);
  paint(p, '#d9a334', -r * 0.66, r * 0.12);
  ctx.beginPath();
  ctx.rect(-r * 0.51, -r * 0.05, r * 1.0, r * 0.17);
  paint(p, '#a8741f', -r * 0.05, r * 0.12);
  b.bead(-0.3, 0.035, 0.07, '#b0283c');
  b.bead(0.0, 0.035, 0.085, '#5fd08a');
  b.bead(0.3, 0.035, 0.07, '#b0283c');
  ctx.restore();
}

void _face(BossPose b) {
  final p = b.p, r = p.r, ctx = b.ctx, ph = b.phase;
  final ox = b.dx * 0.07, oy = b.dy * 0.05;
  final eye = ph == 2 ? '#ffe45e' : '#f3f0dc';
  if (b.e.exposed > 0) {
    ink(p, [
      for (final x in [-0.36, 0.34]) ...[
        [x - 0.14, -0.38, x, -0.26, x + 0.14, -0.12],
        [x + 0.14, -0.38, x, -0.26, x - 0.14, -0.12],
      ],
    ], width: 0.08);
  } else {
    for (final s in [-1.0, 1.0]) {
      shape(p, [
        [s * 0.58 + 0.0, -0.42],
        [s * 0.62, -0.08, s * 0.34, -0.06],
        [s * 0.12, -0.08, s * 0.14, -0.26],
      ]);
      paint(p, eye, -r * 0.42, r * 0.1);
      ellipse(ctx, (s * 0.35 + ox) * r, (-0.18 + oy) * r, r * 0.065, r * 0.09);
      flat(p, outline);
    }
    ink(p, const [
      [-0.68, -0.52, -0.4, -0.46, -0.1, -0.24],
      [0.68, -0.52, 0.4, -0.46, 0.1, -0.24],
    ], width: 0.1);
  }
  // the mouth: a smirk, then a maw
  final open = [0.1, 0.24, 0.4][ph] + (b.on('spit') || b.on('flood') ? 0.1 : 0) + b.wave(4) * 0.015;
  final w = [0.44, 0.56, 0.74][ph];
  shape(p, [
    [-w, 0.06],
    [0, 0.2 - open * 0.3, w, 0.04],
    [w * 0.86, 0.12 + open, 0.02, 0.14 + open],
    [-w * 0.9, 0.12 + open, -w, 0.06],
  ]);
  paint(p, '#160a1c', 0, r);
  if (p.flash) return;
  final n = 4 + ph;
  for (var i = 0; i < n; i++) {
    final x = -w * 0.72 + i * w * 1.44 / (n - 1), d = 0.07 + 0.04 * ph;
    poly(p, [(x - 0.06, 0.11), (x + 0.06, 0.11), (x + 0.01, 0.12 + d)]);
    flat(p, '#e9f3e6');
    if (ph > 0 && i.isEven && i > 0 && i < n - 1) {
      poly(p, [(x - 0.06, 0.1 + open), (x + 0.06, 0.1 + open), (x, 0.12 + open - d)]);
      flat(p, '#c9dccb');
    }
  }
}
