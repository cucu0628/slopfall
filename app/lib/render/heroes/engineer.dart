// Engineer: soot, leather apron, riveted brass cap and goggles, a boiler on
// the back, a wrench.

import 'dart:math' as math;

import 'shared.dart';

const _brass = '#d3a044', _iron = '#6f7686';

void engineer(Pen p, double walk, double a, double ly, double t) {
  final ctx = p.ctx, r = p.r;
  // boiler with a chimney and a fire door
  poly(p, const [(-0.86, -0.72), (-0.62, -0.72), (-0.64, 0.0), (-0.84, 0.0)]);
  paint(p, _iron, -r * 0.7, 0);
  ctx.beginPath();
  ctx.rect(-r * 0.92, -r * 0.78, r * 0.36, r * 0.12);
  paint(p, _brass, -r * 0.78, -r * 0.66);
  ctx.beginPath();
  ctx.roundRect(-r * 1.0, -r * 0.12, r * 0.66, r * 0.86, r * 0.16);
  paint(p, '#7d5a3a', -r * 0.12, r * 0.74);
  ctx.beginPath();
  ctx.rect(-r * 1.0, r * 0.06, r * 0.66, r * 0.08);
  flat(p, _brass);
  ellipse(ctx, -r * 0.76, r * 0.4, r * 0.15, r * 0.15);
  paint(p, '#2a1a14', r * 0.25, r * 0.55);
  ellipse(ctx, -r * 0.76, r * 0.4, r * 0.09, r * 0.09);
  flat(p, (t * 3).floor() % 2 != 0 ? '#ffb14a' : '#ff7a2c');
  if (!p.flash) {
    for (var i = 0; i < 3; i++) {
      final k = (t * 0.5 + i / 3) % 1;
      ellipse(ctx, r * (-0.76 - k * 0.3 + math.sin(t * 2 + i) * 0.05), -r * (0.86 + k * 0.6), r * (0.08 + k * 0.1), r * (0.08 + k * 0.1));
      ctx.fillStyle = 'rgba(190,180,185,${(0.45 * (1 - k)).toStringAsFixed(2)})';
      ctx.fill();
    }
  }
  feet(p, walk, '#33291f');
  roundBody(ctx, r, -r * 0.05, r * 0.88, r * 1.0, r * 1.12);
  paint(p, '#c1702c', -r * 0.05, r * 0.9);
  // scorched apron with a pocket of tools
  poly(p, const [(-0.14, 0.08), (0.36, 0.08), (0.46, 0.4), (0.5, 0.86), (0.36, 0.8), (0.14, 0.9), (-0.08, 0.82), (-0.24, 0.88), (-0.22, 0.4)]);
  paint(p, '#6e4a2c', 0, r * 0.95, false);
  ink(p, const [
    [-0.14, 0.08, -0.22, 0.4, -0.24, 0.86],
    [0.36, 0.08, 0.46, 0.4, 0.5, 0.84],
    [-0.14, 0.08, 0.1, 0.1, 0.36, 0.08],
    [0.02, 0.62, 0.16, 0.66, 0.34, 0.62],
  ]);
  ctx.beginPath();
  ctx.rect(-r * 0.54, r * 0.4, r * 1.08, r * 0.12);
  flat(p, '#3f2a1b');
  ctx.beginPath();
  ctx.rect(r * 0.05, r * 0.37, r * 0.17, r * 0.17);
  flat(p, _brass);
  ink(p, const [
    [-0.36, -0.02, -0.28, 0.1, -0.14, 0.12],
    [0.42, -0.02, 0.42, 0.06, 0.36, 0.12],
  ], color: '#3f2a1b', width: 0.09);
  final (hx, hy) = head(p, '#dba883');
  eyes(p, hx, hy + r * 0.12, ly);
  // soot and a heavy moustache
  if (!p.flash) {
    ctx.fillStyle = 'rgba(40,26,26,0.3)';
    ellipse(ctx, hx - r * 0.2, hy + r * 0.24, r * 0.16, r * 0.08, 0.4);
    ctx.fill();
  }
  ctx.beginPath();
  ctx.moveTo(hx + r * 0.2, hy + r * 0.24);
  ctx.quadraticCurveTo(hx - r * 0.06, hy + r * 0.26, hx - r * 0.12, hy + r * 0.48);
  ctx.quadraticCurveTo(hx + r * 0.1, hy + r * 0.46, hx + r * 0.21, hy + r * 0.38);
  ctx.quadraticCurveTo(hx + r * 0.36, hy + r * 0.48, hx + r * 0.56, hy + r * 0.44);
  ctx.quadraticCurveTo(hx + r * 0.46, hy + r * 0.24, hx + r * 0.2, hy + r * 0.24);
  ctx.closePath();
  paint(p, '#7a3f1f', hy + r * 0.2, hy + r * 0.5);
  // riveted cap
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.63, hy - r * 0.18);
  ctx.quadraticCurveTo(hx - r * 0.62, hy - r * 0.84, hx, hy - r * 0.86);
  ctx.quadraticCurveTo(hx + r * 0.62, hy - r * 0.84, hx + r * 0.64, hy - r * 0.18);
  ctx.closePath();
  paint(p, _brass, hy - r * 0.86, hy - r * 0.16);
  poly(p, const [(-0.02, -1.34), (0.12, -1.34), (0.13, -0.9), (-0.03, -0.9)]);
  flat(p, '#9c7030');
  if (!p.flash) {
    for (final (x, y) in [(-0.4, -1.0), (-0.24, -1.2), (0.32, -1.18), (0.48, -1.0), (0.05, -1.24)]) {
      ellipse(ctx, x * r, y * r, r * 0.04, r * 0.04);
      flat(p, '#5d3f18');
    }
  }
  // goggle strap and lenses
  ctx.beginPath();
  ctx.roundRect(hx - r * 0.66, hy - r * 0.34, r * 1.34, r * 0.18, r * 0.06);
  paint(p, '#4b3120', hy - r * 0.34, hy - r * 0.16);
  for (final dx in [0.03, 0.42]) {
    ellipse(ctx, hx + dx * r, hy - r * 0.27, r * 0.2, r * 0.19);
    paint(p, '#a87a34', hy - r * 0.46, hy - r * 0.08);
    ellipse(ctx, hx + dx * r, hy - r * 0.27, r * 0.115, r * 0.11);
    flat(p, '#7dffcf');
    ink(p, [
      [dx - 0.02, -0.8, dx + 0.01, -0.84, dx + 0.06, -0.83],
    ], color: '#ffffff', width: 0.04);
  }
  // wrench: an open jaw, worn edges
  held(p, r * 0.62, r * 0.38, a - 0.3, () {
    poly(p, const [
      (-0.18, -0.09), (0.86, -0.1), (0.98, -0.3), (1.28, -0.36), (1.48, -0.2), (1.24, -0.13), (1.16, 0.0), //
      (1.24, 0.13), (1.48, 0.2), (1.28, 0.36), (0.98, 0.3), (0.86, 0.1), (-0.18, 0.09),
    ]);
    paint(p, '#a7afc0', -r * 0.34, r * 0.34);
    ctx.beginPath();
    ctx.rect(-r * 0.16, -r * 0.09, r * 0.44, r * 0.18);
    flat(p, '#7a3f1f');
    ink(p, const [
      [0.42, 0.0, 0.6, 0.0, 0.8, 0.0],
    ], color: '#5d6473', width: 0.05);
  });
  hand(p, r * 0.62, r * 0.38, '#4b3a2c');
}
