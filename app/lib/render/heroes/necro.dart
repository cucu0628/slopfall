// Necromancer: tattered robe, skull face in a ragged hood, scythe, wisps.

import 'dart:math' as math;

import '../sprites.dart';
import 'shared.dart';

void necro(Pen p, double walk, double a, double ly, String accent, double t) {
  final ctx = p.ctx, r = p.r;
  // scythe behind the body
  held(p, r * 0.55, r * 0.4, a * 0.3 - 1.45, () {
    ctx.beginPath();
    ctx.moveTo(-r * 0.82, -r * 0.05);
    ctx.quadraticCurveTo(r * 0.3, -r * 0.18, r * 1.68, -r * 0.05);
    ctx.lineTo(r * 1.68, r * 0.08);
    ctx.quadraticCurveTo(r * 0.3, -r * 0.05, -r * 0.82, r * 0.09);
    ctx.closePath();
    paint(p, '#4a3527', -r * 0.1, r * 0.08);
    ctx.beginPath();
    ctx.moveTo(r * 1.72, -r * 0.16);
    ctx.quadraticCurveTo(r * 1.72, r * 0.95, r * 0.5, r * 1.32);
    ctx.quadraticCurveTo(r * 0.98, r * 0.94, r * 1.12, r * 0.62);
    ctx.lineTo(r * 1.2, r * 0.66);
    ctx.lineTo(r * 1.2, r * 0.48);
    ctx.quadraticCurveTo(r * 1.34, r * 0.24, r * 1.36, -r * 0.12);
    ctx.closePath();
    paint(p, '#b9bfcc', -r * 0.1, r * 1.5);
    ink(p, const [
      [1.56, -0.02, 1.56, 0.8, 0.86, 1.14],
    ], color: '#6f7688', width: 0.05);
    ctx.beginPath();
    ctx.rect(r * 1.3, -r * 0.17, r * 0.48, r * 0.24);
    paint(p, '#5b4231', -r * 0.17, r * 0.07);
  });
  feet(p, walk, '#17101f');
  // tattered robe
  ctx.beginPath();
  ctx.moveTo(-r * 0.45, -r * 0.08);
  ctx.lineTo(r * 0.45, -r * 0.08);
  ctx.lineTo(r * 0.8, r * 0.98);
  for (final (x, y) in [(0.62, 0.86), (0.5, 1.12), (0.3, 0.9), (0.12, 1.08), (-0.06, 0.88), (-0.26, 1.14), (-0.42, 0.9), (-0.6, 1.08), (-0.82, 0.96)]) {
    ctx.lineTo(x * r, y * r);
  }
  ctx.closePath();
  paint(p, '#352548', -r * 0.1, r * 1.1);
  ink(p, const [
    [-0.3, 0.3, -0.38, 0.6, -0.42, 0.86],
    [-0.1, 0.5, -0.1, 0.7, -0.06, 0.84],
    [0.44, 0.3, 0.5, 0.6, 0.6, 0.8],
  ]);
  // stole marked in soul light
  poly(p, const [(0.06, 0.0), (0.26, 0.0), (0.34, 0.86), (0.26, 0.78), (0.16, 0.9)]);
  flat(p, '#1d1329');
  if (!p.flash) {
    ink(p, const [
      [0.12, 0.4, 0.18, 0.34, 0.25, 0.4],
      [0.18, 0.34, 0.19, 0.45, 0.2, 0.54],
      [0.16, 0.66, 0.22, 0.62, 0.28, 0.66],
    ], color: rgba(accent, 0.95), width: 0.05);
  }
  // hood with a hooked, torn peak
  ctx.beginPath();
  ctx.moveTo(-r * 0.66, r * 0.06);
  ctx.quadraticCurveTo(-r * 0.9, -r * 0.6, -r * 0.5, -r * 1.02);
  ctx.quadraticCurveTo(-r * 0.72, -r * 1.24, -r * 1.0, -r * 1.16);
  ctx.quadraticCurveTo(-r * 0.7, -r * 1.6, -r * 0.12, -r * 1.3);
  ctx.quadraticCurveTo(r * 0.6, -r * 1.2, r * 0.74, -r * 0.5);
  ctx.quadraticCurveTo(r * 0.76, -r * 0.16, r * 0.6, r * 0.08);
  ctx.lineTo(r * 0.42, -r * 0.02);
  ctx.lineTo(r * 0.22, r * 0.16);
  ctx.lineTo(-r * 0.04, r * 0.02);
  ctx.lineTo(-r * 0.3, r * 0.18);
  ctx.lineTo(-r * 0.44, r * 0.02);
  ctx.closePath();
  paint(p, '#2b1d3c', -r * 1.35, r * 0.15);
  ink(p, const [
    [-0.5, -1.02, -0.36, -1.02, -0.26, -0.94],
    [-0.54, -0.2, -0.46, -0.46, -0.5, -0.7],
  ], color: '#0b0910');
  ellipse(ctx, r * 0.18, -r * 0.46, r * 0.48, r * 0.5);
  flat(p, '#0b0713');
  // skull: cranium, cheekbones, a row of teeth
  ctx.beginPath();
  ctx.moveTo(-r * 0.18, -r * 0.5);
  ctx.quadraticCurveTo(-r * 0.16, -r * 0.88, r * 0.2, -r * 0.88);
  ctx.quadraticCurveTo(r * 0.56, -r * 0.86, r * 0.56, -r * 0.48);
  ctx.quadraticCurveTo(r * 0.54, -r * 0.32, r * 0.44, -r * 0.27);
  ctx.lineTo(r * 0.42, -r * 0.06);
  ctx.lineTo(r * 0.04, -r * 0.06);
  ctx.lineTo(r * 0.0, -r * 0.27);
  ctx.quadraticCurveTo(-r * 0.16, -r * 0.34, -r * 0.18, -r * 0.5);
  ctx.closePath();
  paint(p, '#e3dbc4', -r * 0.9, -r * 0.02, false);
  final ey = -0.5 + ly * 0.05;
  for (final dx in [0.06, 0.36]) {
    ellipse(ctx, r * dx, ey * r, r * 0.115, r * 0.13);
    flat(p, '#0b0713');
  }
  poly(p, [(0.21, ey + 0.24), (0.25, ey + 0.12), (0.29, ey + 0.24)]);
  flat(p, '#0b0713');
  ink(p, const [
    [0.06, -0.17, 0.22, -0.15, 0.42, -0.17],
    [0.14, -0.22, 0.14, -0.14, 0.14, -0.08],
    [0.23, -0.22, 0.23, -0.14, 0.23, -0.08],
    [0.32, -0.22, 0.32, -0.14, 0.32, -0.08],
    [0.3, -0.86, 0.36, -0.78, 0.32, -0.7],
  ], width: 0.035);
  if (!p.flash) {
    emberEyes(p, 0.06, ey, 0.3, accent, 0.05 + 0.008 * math.sin(t * 6));
  }
  hand(p, r * 0.55, r * 0.4, '#d8d2bd');
  // soul wisps with tails
  if (!p.flash) {
    for (var i = 0; i < 2; i++) {
      final wa = t * 2.2 + i * math.pi;
      for (var k = 3; k >= 0; k--) {
        final b = wa - k * 0.2;
        ellipse(ctx, math.cos(b) * r * 1.05, -r * 0.3 + math.sin(b) * r * 0.45, r * (0.12 - k * 0.022), r * (0.12 - k * 0.022));
        flat(p, rgba(accent, 0.85 - k * 0.2));
      }
    }
  }
}
