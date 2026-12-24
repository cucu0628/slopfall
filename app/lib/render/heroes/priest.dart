// Priest: a bone-white vestment under a wine-red mantle, a cracked mitre over
// burning eyes, and a crozier with a lantern on its hook.

import 'dart:math' as math;

import '../sprites.dart';
import 'shared.dart';

const _cloth = '#ded3ba';
const _gold = '#cf9d45';
const _wine = '#6f2230';
const _pale = '#dcb393';

void priest(Pen p, double walk, double a, double ly, String accent, double t) {
  final ctx = p.ctx, r = p.r;
  // the mitre's two ribbons, down the back
  final sway = math.sin(t * 2.6 + walk) * 0.05;
  for (final dx in [0.0, 0.2]) {
    poly(p, [(-0.44 + dx, -0.8), (-0.26 + dx, -0.8), (-0.62 + dx + sway, 0.2), (-0.74 + dx + sway, 0.1), (-0.84 + dx + sway, 0.18)]);
    paint(p, _gold, -r * 0.8, r * 0.2);
  }
  feet(p, walk, '#3a2a22');
  // vestment
  ctx.beginPath();
  ctx.moveTo(-r * 0.44, -r * 0.08);
  ctx.lineTo(r * 0.44, -r * 0.08);
  ctx.quadraticCurveTo(r * 0.54, r * 0.45, r * 0.74, r * 0.96);
  for (final (x, y) in [(0.5, 1.03), (0.34, 0.96), (0.1, 1.05), (-0.16, 0.97), (-0.38, 1.05), (-0.56, 0.97), (-0.74, 0.98)]) {
    ctx.lineTo(x * r, y * r);
  }
  ctx.quadraticCurveTo(-r * 0.54, r * 0.45, -r * 0.44, -r * 0.08);
  ctx.closePath();
  paint(p, _cloth, -r * 0.1, r * 1.05);
  ink(p, const [
    [-0.34, 0.4, -0.4, 0.66, -0.5, 0.9],
    [-0.14, 0.5, -0.18, 0.7, -0.18, 0.92],
    [0.52, 0.5, 0.56, 0.7, 0.62, 0.9],
  ], color: '#8f8069');
  // stole with a cross on it
  poly(p, const [(0.04, 0.0), (0.32, 0.0), (0.42, 0.88), (0.12, 0.92)]);
  flat(p, _gold);
  ink(p, const [
    [0.04, 0.05, 0.08, 0.5, 0.12, 0.92],
    [0.32, 0.05, 0.36, 0.5, 0.42, 0.88],
    [0.12, 0.92, 0.26, 0.92, 0.42, 0.88],
  ]);
  ink(p, const [
    [0.24, 0.46, 0.25, 0.6, 0.26, 0.76],
    [0.16, 0.56, 0.24, 0.56, 0.33, 0.55],
  ], color: _wine, width: 0.075);
  // mantle over the shoulders, torn at the edge
  shape(p, const [
    [-0.5, -0.12],
    [0.5, -0.12],
    [0.72, 0.1, 0.72, 0.36],
    [0.54, 0.28],
    [0.44, 0.42],
    [0.22, 0.24],
    [0.04, 0.38],
    [-0.16, 0.3],
    [-0.36, 0.46],
    [-0.5, 0.32],
    [-0.74, 0.42],
    [-0.72, 0.1, -0.5, -0.12],
  ]);
  paint(p, _wine, -r * 0.15, r * 0.5);
  ellipse(ctx, r * 0.18, r * 0.12, r * 0.09, r * 0.09);
  paint(p, _gold, r * 0.02, r * 0.2);

  final (hx, hy) = head(p, _pale);
  // sunken cheek and a thin mouth
  ink(p, const [
    [0.16, -0.19, 0.28, -0.16, 0.42, -0.21],
    [-0.1, -0.34, -0.04, -0.24, -0.06, -0.14],
  ], width: 0.05);
  // the mitre keeps the upper face in shadow
  ellipse(ctx, hx + r * 0.05, hy - r * 0.17, r * 0.53, r * 0.34);
  flat(p, '#2b1a1c');
  emberEyes(p, 0.12, -0.55 + ly * 0.05, 0.3, '#ffc44d', 0.072);

  // mitre: two horns of stiff cloth, the front one cracked
  shape(p, const [
    [-0.5, -0.82],
    [-0.66, -1.3, -0.3, -1.86],
    [0.06, -1.6, 0.16, -0.9],
  ]);
  paint(p, '#a4977c', -r * 1.85, -r * 0.8);
  shape(p, const [
    [-0.42, -0.78],
    [-0.52, -1.36, 0.02, -2.02],
    [0.16, -1.86],
    [0.13, -1.74],
    [0.24, -1.76],
    [0.68, -1.3, 0.56, -0.76],
  ]);
  paint(p, _cloth, -r * 2.0, -r * 0.75);
  ink(p, const [
    [0.13, -1.74, 0.2, -1.62, 0.14, -1.52],
    [0.14, -1.52, 0.24, -1.46, 0.22, -1.36],
  ]);
  ink(p, const [
    [0.06, -1.66, 0.08, -1.3, 0.09, -1.0],
    [-0.14, -1.34, 0.08, -1.36, 0.32, -1.3],
  ], color: _gold, width: 0.11);
  shape(p, const [
    [-0.5, -0.94],
    [0.06, -1.06, 0.62, -0.9],
    [0.62, -0.7],
    [0.06, -0.84, -0.5, -0.72],
  ]);
  paint(p, _gold, hy - r * 0.56, hy - r * 0.2);
  for (final (x, y) in [(-0.24, -0.86), (0.08, -0.94), (0.4, -0.86)]) {
    ellipse(ctx, hx + (x - 0.04) * r, y * r, r * 0.055, r * 0.055);
    flat(p, _wine);
  }

  // crozier
  final tilt = a * 0.35 - 1.3;
  held(p, r * 0.64, r * 0.4, tilt, () {
    for (final (color, w) in [(outline, 0.24), (p.flash ? '#ffffff' : _gold, 0.11)]) {
      ctx.strokeStyle = color;
      ctx.lineWidth = r * w;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(-r * 0.72, 0);
      ctx.lineTo(r * 1.35, 0);
      ctx.bezierCurveTo(r * 1.95, -r * 0.02, r * 1.98, r * 0.62, r * 1.52, r * 0.58);
      ctx.stroke();
    }
    ctx.lineCap = 'butt';
    // the lantern always hangs straight down
    ctx.translate(r * 1.52, r * 0.58);
    ctx.rotate(-tilt + math.sin(t * 2.6 + walk) * 0.12);
    ink(p, const [
      [0, 0, 0, 0.08, 0, 0.16],
    ], width: 0.08);
    poly(p, const [(-0.1, 0.14), (0.1, 0.14), (0.18, 0.28), (0.14, 0.58), (-0.14, 0.58), (-0.18, 0.28)]);
    paint(p, '#3b2c22', r * 0.14, r * 0.58);
    final k = 1 + math.sin(t * 9) * 0.1;
    shape(p, [
      [0, 0.5],
      [-0.12, 0.46, 0, 0.5 - 0.24 * k],
      [0.12, 0.46, 0, 0.5],
    ]);
    if (!p.flash) {
      flat(p, accent);
      ellipse(ctx, 0, r * 0.38, r * 0.3, r * 0.3);
      flat(p, rgba(accent, 0.22));
    }
  });
  hand(p, r * 0.64, r * 0.4, _pale);
}
