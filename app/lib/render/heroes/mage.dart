// Mage: patched robe, long beard, a crooked hat over burning eyes, and a
// gnarled staff clutching a crystal.

import 'dart:math' as math;

import '../sprites.dart';
import 'shared.dart';

void mage(Pen p, double walk, double a, double ly, String accent, double t) {
  final ctx = p.ctx, r = p.r;
  feet(p, walk, '#2b2140');
  // robe, worn to threads along the hem
  ctx.beginPath();
  ctx.moveTo(-r * 0.42, -r * 0.08);
  ctx.lineTo(r * 0.42, -r * 0.08);
  ctx.quadraticCurveTo(r * 0.56, r * 0.45, r * 0.78, r * 0.94);
  for (final (x, y) in [(0.6, 1.04), (0.44, 0.93), (0.22, 1.08), (0.04, 0.95), (-0.2, 1.08), (-0.4, 0.94), (-0.58, 1.05), (-0.78, 0.94)]) {
    ctx.lineTo(x * r, y * r);
  }
  ctx.quadraticCurveTo(-r * 0.56, r * 0.45, -r * 0.42, -r * 0.08);
  ctx.closePath();
  paint(p, '#45309c', -r * 0.1, r * 1.05);
  // front panel and folds
  poly(p, const [(0.0, 0.0), (0.3, 0.0), (0.42, 0.9), (0.22, 1.02), (0.04, 0.9)]);
  flat(p, '#2c2068');
  ink(p, const [
    [0.0, 0.1, 0.0, 0.5, 0.04, 0.9],
    [0.3, 0.1, 0.33, 0.5, 0.42, 0.88],
    [-0.3, 0.45, -0.38, 0.7, -0.44, 0.88],
    [-0.16, 0.55, -0.2, 0.75, -0.2, 0.95],
    [0.56, 0.6, 0.62, 0.75, 0.66, 0.9],
  ]);
  // rope belt with its tail
  ctx.beginPath();
  ctx.roundRect(-r * 0.5, r * 0.33, r * 1.02, r * 0.1, r * 0.05);
  flat(p, '#cf9d45');
  ink(p, const [
    [-0.1, 0.42, -0.16, 0.56, -0.12, 0.72],
  ], color: '#cf9d45', width: 0.075);
  // runes stitched in the crystal's colour
  if (!p.flash) {
    ink(p, const [
      [0.14, 0.52, 0.2, 0.55, 0.26, 0.52],
      [0.2, 0.5, 0.2, 0.58, 0.21, 0.66],
      [0.16, 0.76, 0.21, 0.72, 0.28, 0.77],
    ], color: rgba(accent, 0.9), width: 0.045);
  }
  final (hx, hy) = head(p, '#d9a988');
  // the brim keeps the upper face in shadow
  ctx.beginPath();
  ctx.ellipse(hx + r * 0.04, hy - r * 0.2, r * 0.55, r * 0.36, 0, 0, tau);
  flat(p, '#2a1c3a');
  emberEyes(p, 0.1, -0.5 + ly * 0.05, 0.3, accent);
  // nose over a long, forked beard
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.3, hy + r * 0.1);
  ctx.quadraticCurveTo(hx + r * 0.2, hy + r * 0.3, hx + r * 0.62, hy + r * 0.1);
  ctx.quadraticCurveTo(hx + r * 0.6, hy + r * 0.7, hx + r * 0.34, hy + r * 1.12);
  ctx.lineTo(hx + r * 0.24, hy + r * 0.92);
  ctx.lineTo(hx + r * 0.08, hy + r * 1.2);
  ctx.quadraticCurveTo(hx - r * 0.26, hy + r * 0.72, hx - r * 0.3, hy + r * 0.1);
  ctx.closePath();
  paint(p, '#d6d3e0', hy, hy + r * 1.2);
  ink(p, const [
    [0.02, -0.12, 0.0, 0.2, 0.12, 0.45],
    [0.24, -0.1, 0.24, 0.1, 0.25, 0.3],
    [0.46, -0.14, 0.48, 0.1, 0.38, 0.36],
  ], color: '#8b87a0', width: 0.05);
  ellipse(ctx, hx + r * 0.27, hy + r * 0.12, r * 0.12, r * 0.09);
  paint(p, '#c08a6c', hy, hy + r * 0.22);
  // hat: a tall cone broken twice, patched, tip swaying
  final sway = math.sin(t * 3) * r * 0.06;
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.6, hy - r * 0.42);
  ctx.quadraticCurveTo(hx - r * 0.42, hy - r * 1.0, hx - r * 0.24, hy - r * 1.32);
  ctx.lineTo(hx - r * 0.34, hy - r * 1.42);
  ctx.quadraticCurveTo(hx - r * 0.4, hy - r * 1.78, hx - r * 0.98 + sway, hy - r * 1.72);
  ctx.quadraticCurveTo(hx - r * 0.5 + sway, hy - r * 2.12, hx + r * 0.1, hy - r * 1.72);
  ctx.quadraticCurveTo(hx + r * 0.3, hy - r * 1.4, hx + r * 0.3, hy - r * 1.2);
  ctx.quadraticCurveTo(hx + r * 0.5, hy - r * 0.8, hx + r * 0.66, hy - r * 0.42);
  ctx.closePath();
  paint(p, '#3a2a86', hy - r * 1.95, hy - r * 0.4);
  ink(p, const [
    [-0.2, -1.82, 0.0, -1.76, 0.12, -1.8],
    [-0.28, -1.9, -0.12, -2.02, 0.02, -2.0],
  ]);
  // patch with its stitches
  poly(p, const [(0.18, -1.5), (0.36, -1.44), (0.36, -1.26), (0.16, -1.3)]);
  flat(p, '#6a4fb8');
  ink(p, const [
    [0.14, -1.46, 0.18, -1.45, 0.22, -1.44],
    [0.28, -1.5, 0.28, -1.46, 0.27, -1.42],
    [0.32, -1.34, 0.36, -1.33, 0.4, -1.33],
    [0.24, -1.32, 0.24, -1.28, 0.23, -1.24],
  ], width: 0.04);
  // band and drooping brim
  poly(p, const [(-0.52, -1.08), (0.56, -1.08), (0.64, -0.92), (-0.58, -0.92)]);
  flat(p, '#cf9d45');
  ctx.beginPath();
  ctx.moveTo(hx - r * 1.04, hy - r * 0.26);
  ctx.quadraticCurveTo(hx - r * 0.6, hy - r * 0.62, hx, hy - r * 0.62);
  ctx.quadraticCurveTo(hx + r * 0.7, hy - r * 0.62, hx + r * 1.02, hy - r * 0.34);
  ctx.quadraticCurveTo(hx + r * 0.5, hy - r * 0.3, hx + r * 0.05, hy - r * 0.32);
  ctx.quadraticCurveTo(hx - r * 0.5, hy - r * 0.32, hx - r * 1.04, hy - r * 0.26);
  ctx.closePath();
  paint(p, '#2f2273', hy - r * 0.64, hy - r * 0.24);
  // staff
  held(p, r * 0.62, r * 0.4, a * 0.35 - 1.3, () {
    ctx.beginPath();
    ctx.moveTo(-r * 0.78, -r * 0.05);
    ctx.quadraticCurveTo(-r * 0.2, -r * 0.13, r * 0.3, -r * 0.07);
    ctx.quadraticCurveTo(r * 0.7, 0, r * 1.05, -r * 0.1);
    ctx.quadraticCurveTo(r * 1.3, -r * 0.42, r * 1.66, -r * 0.3);
    ctx.quadraticCurveTo(r * 1.4, -r * 0.24, r * 1.28, -r * 0.02);
    ctx.quadraticCurveTo(r * 1.4, r * 0.24, r * 1.64, r * 0.32);
    ctx.quadraticCurveTo(r * 1.28, r * 0.42, r * 1.04, r * 0.1);
    ctx.quadraticCurveTo(r * 0.7, r * 0.15, r * 0.3, r * 0.07);
    ctx.quadraticCurveTo(-r * 0.2, r * 0.03, -r * 0.78, r * 0.09);
    ctx.closePath();
    paint(p, '#6b4a31', -r * 0.3, r * 0.3);
    final k = 1 + math.sin(t * 5) * 0.07;
    poly(p, [(1.5 - 0.24 * k, 0), (1.5, -0.19 * k), (1.5 + 0.4 * k, -0.02), (1.52, 0.19 * k)]);
    paint(p, accent, -r * 0.2, r * 0.2);
    ink(p, const [
      [1.32, 0.0, 1.5, -0.02, 1.78, -0.01],
    ], color: 'rgba(255,255,255,0.75)', width: 0.045);
  });
  hand(p, r * 0.62, r * 0.4, '#d9a988');
}
