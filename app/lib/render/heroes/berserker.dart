// Berserker: war paint, wolf pelt, horned helmet, braided beard, great axe.

import 'shared.dart';

const _hide = '#cf946f', _beard = '#c2562a';

void berserker(Pen p, double walk, double a, double ly) {
  final ctx = p.ctx, r = p.r;
  // great axe behind the body
  held(p, r * 0.6, r * 0.35, a - 0.9, () {
    ctx.beginPath();
    ctx.roundRect(-r * 0.42, -r * 0.085, r * 2.2, r * 0.17, r * 0.06);
    paint(p, '#5f4029', -r * 0.08, r * 0.08);
    ctx.beginPath();
    ctx.moveTo(r * 1.1, -r * 0.1);
    ctx.quadraticCurveTo(r * 1.08, -r * 0.52, r * 0.82, -r * 0.8);
    ctx.quadraticCurveTo(r * 1.32, -r * 1.04, r * 1.86, -r * 0.82);
    ctx.quadraticCurveTo(r * 1.58, -r * 0.52, r * 1.56, -r * 0.1);
    ctx.closePath();
    paint(p, '#aeb7c7', -r * 0.95, -r * 0.05);
    ink(p, const [
      [0.98, -0.78, 1.32, -0.92, 1.7, -0.78],
    ], color: '#eef2f9', width: 0.07);
    poly(p, const [(1.12, 0.08), (1.54, 0.08), (1.44, 0.4), (1.33, 0.52), (1.22, 0.4)]);
    paint(p, '#8590a4', 0, r * 0.5);
    ink(p, const [
      [1.33, -0.62, 1.33, -0.4, 1.33, -0.2],
      [1.22, -0.46, 1.33, -0.36, 1.44, -0.46],
      [0.1, -0.08, 0.14, 0.0, 0.2, 0.08],
      [0.3, -0.08, 0.34, 0.0, 0.4, 0.08],
    ], width: 0.05);
  });
  feet(p, walk, '#4a3222');
  roundBody(ctx, r, -r * 0.05, r * 0.9, r * 1.22, r * 1.12);
  paint(p, _hide, -r * 0.05, r * 0.9);
  // scars and the shape of the chest
  ink(p, const [
    [-0.2, 0.26, 0.06, 0.36, 0.1, 0.24],
    [0.12, 0.24, 0.3, 0.36, 0.48, 0.24],
  ], color: '#8f5740');
  // torn kilt, wide belt, skull buckle
  poly(p, const [(-0.62, 0.46), (0.62, 0.46), (0.68, 0.84), (0.5, 0.96), (0.36, 0.82), (0.16, 0.98), (-0.02, 0.82), (-0.24, 0.98), (-0.4, 0.82), (-0.58, 0.94), (-0.68, 0.8)]);
  paint(p, '#7a2018', r * 0.4, r);
  ink(p, const [
    [-0.36, 0.58, -0.38, 0.7, -0.4, 0.8],
    [0.36, 0.58, 0.36, 0.7, 0.36, 0.8],
  ]);
  ctx.beginPath();
  ctx.rect(-r * 0.63, r * 0.42, r * 1.26, r * 0.15);
  flat(p, '#38241a');
  ellipse(ctx, r * 0.16, r * 0.49, r * 0.15, r * 0.14);
  paint(p, '#e3dbc4', r * 0.35, r * 0.63);
  if (!p.flash) {
    for (final dx in [0.1, 0.21]) {
      ellipse(ctx, dx * r, r * 0.48, r * 0.035, r * 0.045);
      flat(p, outline);
    }
  }
  // wolf pelt, in tufts
  poly(p, const [
    (-0.76, 0.02), (-0.6, -0.2), (0.56, -0.2), (0.78, 0.0), (0.7, 0.22), (0.56, 0.12), (0.5, 0.28), (0.34, 0.1), (0.22, 0.22), //
    (0.06, 0.08), (-0.1, 0.24), (-0.22, 0.1), (-0.38, 0.3), (-0.5, 0.14), (-0.68, 0.32), (-0.7, 0.14), (-0.86, 0.16),
  ]);
  paint(p, '#6e5744', -r * 0.2, r * 0.32);
  final (hx, hy) = head(p, _hide);
  // three fingers of war paint dragged over the eyes
  if (!p.flash) {
    ink(p, const [
      [0.0, -0.66, 0.02, -0.4, -0.02, -0.18],
      [0.34, -0.66, 0.38, -0.4, 0.36, -0.2],
      [0.5, -0.62, 0.55, -0.42, 0.52, -0.26],
    ], color: '#a3261f', width: 0.1);
  }
  eyes(p, hx, hy + r * 0.06, ly);
  ink(p, const [
    [-0.06, -0.62, 0.06, -0.6, 0.16, -0.54],
    [0.5, -0.62, 0.38, -0.6, 0.3, -0.54],
  ], width: 0.08);
  // beard in two braids
  for (final (x, d) in [(0.08, 0.0), (0.42, -0.06)]) {
    ellipse(ctx, r * x, r * (0.34 + d), r * 0.1, r * 0.17);
    paint(p, _beard, r * (0.16 + d), r * (0.52 + d));
    ctx.beginPath();
    ctx.rect(r * (x - 0.09), r * (0.36 + d), r * 0.18, r * 0.07);
    flat(p, '#d3a044');
  }
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.34, hy + r * 0.14);
  ctx.quadraticCurveTo(hx + r * 0.22, hy + r * 0.42, hx + r * 0.62, hy + r * 0.12);
  ctx.quadraticCurveTo(hx + r * 0.62, hy + r * 0.56, hx + r * 0.42, hy + r * 0.7);
  ctx.lineTo(hx + r * 0.26, hy + r * 0.62);
  ctx.lineTo(hx + r * 0.08, hy + r * 0.78);
  ctx.quadraticCurveTo(hx - r * 0.3, hy + r * 0.6, hx - r * 0.34, hy + r * 0.14);
  ctx.closePath();
  paint(p, _beard, hy + r * 0.1, hy + r * 0.8);
  ink(p, const [
    [-0.06, -0.1, -0.02, 0.06, 0.06, 0.16],
    [0.48, -0.14, 0.48, 0.0, 0.42, 0.12],
    [0.18, -0.12, 0.28, -0.08, 0.4, -0.14],
  ], width: 0.05);
  // horns, ringed and chipped, then the iron cap with a nose guard
  for (final s in [-1.0, 1.0]) {
    ctx.beginPath();
    ctx.moveTo(hx + s * r * 0.42, hy - r * 0.34);
    ctx.quadraticCurveTo(hx + s * r * 1.12, hy - r * 0.36, hx + s * r * 1.04, hy - r * 1.42);
    ctx.quadraticCurveTo(hx + s * r * 0.82, hy - r * 0.86, hx + s * r * 0.36, hy - r * 0.76);
    ctx.closePath();
    paint(p, '#ddd0b0', hy - r * 1.42, hy - r * 0.34);
    ink(p, [
      [0.04 + s * 0.6, -1.21, 0.04 + s * 0.68, -1.02, 0.04 + s * 0.66, -0.88],
      [0.04 + s * 0.78, -1.32, 0.04 + s * 0.88, -1.18, 0.04 + s * 0.9, -1.06],
    ], color: '#8c7a58', width: 0.05);
  }
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.62, hy - r * 0.16);
  ctx.quadraticCurveTo(hx - r * 0.6, hy - r * 0.86, hx + r * 0.02, hy - r * 0.92);
  ctx.quadraticCurveTo(hx + r * 0.62, hy - r * 0.84, hx + r * 0.64, hy - r * 0.16);
  ctx.lineTo(hx + r * 0.32, hy - r * 0.2);
  ctx.lineTo(hx + r * 0.25, hy + r * 0.14);
  ctx.lineTo(hx + r * 0.16, hy + r * 0.14);
  ctx.lineTo(hx + r * 0.1, hy - r * 0.2);
  ctx.closePath();
  paint(p, '#8590a4', hy - r * 0.92, hy);
  ink(p, const [
    [-0.54, -0.82, 0.1, -0.88, 0.64, -0.82],
    [0.24, -1.4, 0.26, -1.1, 0.25, -0.86],
  ], width: 0.05);
  if (!p.flash) {
    for (final (x, y) in [(-0.44, -0.74), (-0.2, -0.76), (0.54, -0.74), (0.02, -0.76)]) {
      ellipse(ctx, x * r, y * r, r * 0.035, r * 0.035);
      flat(p, '#d3a044');
    }
  }
  hand(p, r * 0.6, r * 0.35, _hide);
}
