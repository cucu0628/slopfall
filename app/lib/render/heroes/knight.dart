// Knight: battered great helm, torn cape, heater shield, longsword.

import 'shared.dart';

void knight(Pen p, double walk, double a, double ly, String accent) {
  final ctx = p.ctx, r = p.r;
  // torn cape
  ctx.beginPath();
  ctx.moveTo(-r * 0.4, -r * 0.05);
  ctx.quadraticCurveTo(-r * 1.0, r * 0.35, -r * 1.12, r * 1.0);
  ctx.lineTo(-r * 0.9, r * 0.88);
  ctx.lineTo(-r * 0.78, r * 1.1);
  ctx.lineTo(-r * 0.55, r * 0.92);
  ctx.lineTo(-r * 0.3, r * 1.06);
  ctx.lineTo(r * 0.1, r * 0.85);
  ctx.lineTo(r * 0.2, 0);
  ctx.closePath();
  paint(p, '#263c7d', 0, r * 1.1);
  feet(p, walk, '#4d5566');
  roundBody(ctx, r, -r * 0.05, r * 0.88, r * 1.05, r * 1.2);
  paint(p, '#8f9aae', -r * 0.05, r * 0.9);
  // tabard with a frayed hem, belt and buckle
  poly(p, const [(-0.08, 0.0), (0.4, 0.0), (0.44, 0.82), (0.32, 0.74), (0.2, 0.86), (0.06, 0.75), (-0.06, 0.84)]);
  paint(p, '#3d61bd', 0, r * 0.85, false);
  ink(p, const [
    [-0.08, 0.05, -0.08, 0.4, -0.06, 0.8],
    [0.4, 0.05, 0.43, 0.4, 0.44, 0.78],
  ]);
  ctx.beginPath();
  ctx.rect(-r * 0.57, r * 0.42, r * 1.14, r * 0.13);
  flat(p, '#4b3120');
  ctx.beginPath();
  ctx.rect(r * 0.08, r * 0.39, r * 0.19, r * 0.19);
  flat(p, '#d9a94e');
  // far pauldron
  ellipse(ctx, r * 0.5, r * 0.08, r * 0.24, r * 0.2, 0.3);
  paint(p, '#a9b3c5', -r * 0.12, r * 0.3);
  // heater shield on the off hand
  ctx.beginPath();
  ctx.moveTo(-r * 1.02, r * 0.02);
  ctx.quadraticCurveTo(-r * 0.65, -r * 0.08, -r * 0.27, r * 0.02);
  ctx.quadraticCurveTo(-r * 0.26, r * 0.72, -r * 0.64, r * 1.04);
  ctx.quadraticCurveTo(-r * 1.02, r * 0.72, -r * 1.02, r * 0.02);
  ctx.closePath();
  paint(p, '#a9b3c5', -r * 0.05, r * 1.05);
  ctx.beginPath();
  ctx.moveTo(-r * 0.91, r * 0.12);
  ctx.quadraticCurveTo(-r * 0.65, r * 0.04, -r * 0.38, r * 0.12);
  ctx.quadraticCurveTo(-r * 0.38, r * 0.64, -r * 0.64, r * 0.88);
  ctx.quadraticCurveTo(-r * 0.91, r * 0.64, -r * 0.91, r * 0.12);
  ctx.closePath();
  paint(p, '#2f4fae', 0, r, false);
  poly(p, const [(-0.69, 0.14), (-0.6, 0.14), (-0.6, 0.33), (-0.41, 0.33), (-0.42, 0.43), (-0.6, 0.43), (-0.61, 0.78), (-0.65, 0.83), (-0.69, 0.78), (-0.69, 0.43), (-0.88, 0.43), (-0.89, 0.33), (-0.69, 0.33)]);
  flat(p, '#e0b45c');
  // the blow it stopped
  ink(p, const [
    [-0.88, 0.2, -0.75, 0.24, -0.66, 0.36],
    [-0.5, 0.52, -0.46, 0.55, -0.44, 0.62],
  ]);
  // plume, ragged at the end
  final hx = r * 0.04, hy = -r * 0.5;
  ctx.beginPath();
  ctx.moveTo(hx + r * 0.14, hy - r * 0.52);
  ctx.quadraticCurveTo(hx - r * 0.2, hy - r * 1.22, hx - r * 0.86, hy - r * 0.88);
  ctx.lineTo(hx - r * 0.74, hy - r * 0.78);
  ctx.lineTo(hx - r * 1.12, hy - r * 0.5);
  ctx.lineTo(hx - r * 0.86, hy - r * 0.5);
  ctx.lineTo(hx - r * 0.98, hy - r * 0.2);
  ctx.quadraticCurveTo(hx - r * 0.55, hy - r * 0.62, hx - r * 0.1, hy - r * 0.46);
  ctx.closePath();
  paint(p, accent, hy - r * 1.05, hy - r * 0.1);
  ink(p, const [
    [-0.02, -1.08, -0.35, -1.42, -0.68, -1.22],
  ], width: 0.045);
  // great helm: flat crown, narrowing to the chin
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.56, hy - r * 0.22);
  ctx.quadraticCurveTo(hx - r * 0.5, hy - r * 0.6, hx, hy - r * 0.6);
  ctx.quadraticCurveTo(hx + r * 0.54, hy - r * 0.6, hx + r * 0.6, hy - r * 0.2);
  ctx.lineTo(hx + r * 0.6, hy + r * 0.24);
  ctx.quadraticCurveTo(hx + r * 0.42, hy + r * 0.56, hx + r * 0.2, hy + r * 0.62);
  ctx.quadraticCurveTo(hx - r * 0.42, hy + r * 0.56, hx - r * 0.55, hy + r * 0.3);
  ctx.closePath();
  paint(p, '#bcc5d5', hy - r * 0.62, hy + r * 0.62);
  // visor slit with a light inside
  final sy = hy - r * 0.1 + ly * r * 0.07;
  poly(p, [(-0.06, sy / r), (0.66, sy / r - 0.03), (0.66, sy / r + 0.15), (0.24, sy / r + 0.18), (-0.06, sy / r + 0.14)]);
  flat(p, '#0d0b14');
  emberEyes(p, 0.17, sy / r + 0.065, 0.3, '#9cc0ff', 0.058);
  // brass cross down the face, rivets, breathing holes, a dent
  poly(p, const [(0.27, -1.06), (0.38, -1.05), (0.37, 0.06), (0.29, 0.08)]);
  flat(p, '#d9a94e');
  ink(p, const [
    [0.27, -1.06, 0.29, -0.5, 0.29, 0.08],
    [0.38, -1.05, 0.37, -0.5, 0.37, 0.06],
    [-0.38, -0.88, -0.28, -0.8, -0.3, -0.68],
    [-0.3, -0.68, -0.22, -0.64, -0.2, -0.56],
  ], width: 0.04);
  if (!p.flash) {
    for (final (x, y) in [(0.47, -0.2), (0.55, -0.26), (0.47, -0.08), (-0.4, -0.3), (-0.4, -0.1)]) {
      ellipse(ctx, x * r, y * r, r * 0.032, r * 0.032);
      flat(p, outline);
    }
  }
  // longsword
  held(p, r * 0.6, r * 0.35, a - 0.5, () {
    poly(p, const [(0.25, -0.12), (1.05, -0.1), (1.12, -0.05), (1.2, -0.1), (1.72, -0.08), (1.98, 0.0), (1.72, 0.08), (0.25, 0.12)]);
    paint(p, '#dfe6f2', -r * 0.12, r * 0.12);
    ink(p, const [
      [0.32, 0.0, 0.9, 0.0, 1.5, 0.0],
    ], color: '#7f8aa0', width: 0.05);
    poly(p, const [(0.13, -0.38), (0.24, -0.4), (0.3, -0.3), (0.28, 0.3), (0.24, 0.4), (0.13, 0.38)]);
    paint(p, '#d9a94e', -r * 0.38, r * 0.38);
    ctx.beginPath();
    ctx.rect(-r * 0.2, -r * 0.065, r * 0.34, r * 0.13);
    paint(p, '#4b3120', -r * 0.06, r * 0.06);
    ellipse(ctx, -r * 0.25, 0, r * 0.1, r * 0.1);
    paint(p, '#d9a94e', -r * 0.1, r * 0.1);
  });
  hand(p, r * 0.6, r * 0.35, '#7d889c');
}
