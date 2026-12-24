// Snowman: three stacked snowballs, coal eyes with something awake in them,
// a jagged grin, a torn scarf, a crushed top hat with holly, and a stick arm
// holding an ice crystal.

import 'dart:math' as math;

import '../sprites.dart';
import 'shared.dart';

const _snow = '#dfe8f3';
const _coal = '#1b1f2a';
const _stick = '#6b4a2b';

void snowman(Pen p, double walk, double a, double ly, String accent, double t) {
  final ctx = p.ctx, r = p.r;
  // no legs: the bottom ball squashes and rocks instead
  final step = math.sin(walk);
  final squash = 1 - step.abs() * 0.06;

  // back stick arm
  _stickArm(p, -r * 0.45, r * 0.05, math.pi + 0.5 + step * 0.15);

  // scarf tail flapping behind
  final flap = math.sin(t * 6 + walk) * r * 0.08;
  ctx.beginPath();
  ctx.moveTo(-r * 0.2, -r * 0.04);
  ctx.quadraticCurveTo(-r * 0.6, r * 0.05 + flap, -r * 0.72, r * 0.38 + flap);
  ctx.lineTo(-r * 0.66, r * 0.34 + flap);
  ctx.lineTo(-r * 0.6, r * 0.46 + flap);
  ctx.lineTo(-r * 0.54, r * 0.35 + flap);
  ctx.lineTo(-r * 0.46, r * 0.43 + flap);
  ctx.quadraticCurveTo(-r * 0.4, r * 0.1, -r * 0.02, -r * 0.02);
  ctx.closePath();
  paint(p, '#a92a3c', -r * 0.1, r * 0.4);

  // bottom and middle balls
  ellipse(ctx, step * r * 0.04, r * 0.55 + (1 - squash) * r * 0.4, r * 0.78, r * 0.48 * squash);
  paint(p, _snow, r * 0.05, r * 1.05);
  ellipse(ctx, r * 0.02, r * 0.02, r * 0.56, r * 0.42);
  paint(p, _snow, -r * 0.4, r * 0.45);
  if (!p.flash) {
    ctx.fillStyle = _coal;
    for (final by in [0.14, 0.32, 0.64]) {
      ellipse(ctx, r * 0.3, by * r, r * 0.065, r * 0.065);
      ctx.fill();
    }
  }

  // old cracks and packed ridges
  ink(p, const [
    [-0.54, 0.42, -0.42, 0.5, -0.46, 0.62],
    [-0.46, 0.62, -0.34, 0.66, -0.34, 0.76],
    [0.36, 0.84, 0.5, 0.8, 0.6, 0.68],
    [-0.36, 0.0, -0.3, 0.1, -0.2, 0.14],
  ], color: '#7f93ad', width: 0.05);

  // head
  final (hx, hy) = head(p, _snow);
  // deep coal sockets, each with a cold point of light
  final ey = -0.63 + ly * 0.05;
  for (final (dx, s) in [(0.08, 1.0), (0.42, 0.88)]) {
    poly(p, [(dx - 0.13 * s, ey + 0.02), (dx - 0.04, ey - 0.14 * s), (dx + 0.1 * s, ey - 0.08), (dx + 0.12 * s, ey + 0.07), (dx, ey + 0.14 * s)]);
    flat(p, _coal);
  }
  if (!p.flash) emberEyes(p, 0.09, ey, 0.33, accent, 0.04);
  // a grin broken into the ice
  poly(p, const [(-0.1, -0.33), (0.02, -0.25), (0.1, -0.29), (0.2, -0.22), (0.3, -0.27), (0.4, -0.22), (0.54, -0.34), (0.42, -0.14), (0.32, -0.18), (0.22, -0.11), (0.12, -0.17), (0.02, -0.14)]);
  flat(p, _coal);
  // carrot nose
  final ny = hy + r * 0.04 + ly * r * 0.04;
  ctx.beginPath();
  ctx.moveTo(hx + r * 0.2, ny - r * 0.1);
  ctx.quadraticCurveTo(hx + r * 0.6, ny - r * 0.1, hx + r * 0.9, ny + r * 0.06);
  ctx.quadraticCurveTo(hx + r * 0.5, ny + r * 0.12, hx + r * 0.2, ny + r * 0.1);
  ctx.closePath();
  paint(p, '#d9722a', ny - r * 0.1, ny + r * 0.1, false);
  ctx.strokeStyle = outline;
  ctx.lineWidth = r * 0.05;
  ctx.stroke();

  // scarf around the neck
  ctx.beginPath();
  ctx.roundRect(-r * 0.5, -r * 0.12, r * 1.04, r * 0.19, r * 0.09);
  paint(p, '#a92a3c', -r * 0.12, r * 0.07);
  if (!p.flash) {
    ctx.fillStyle = 'rgba(255,255,255,0.75)';
    for (final sx in [-0.3, 0.0, 0.3]) {
      ctx.fillRect(sx * r, -r * 0.12, r * 0.07, r * 0.19);
    }
  }

  // top hat with a holly sprig
  final hatY = hy - r * 0.42;
  ellipse(ctx, hx, hatY, r * 0.62, r * 0.13);
  paint(p, '#20232e', hatY - r * 0.13, hatY + r * 0.13);
  // the crown is dented and leans back
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.38, hatY);
  ctx.quadraticCurveTo(hx - r * 0.38, hatY - r * 0.36, hx - r * 0.54, hatY - r * 0.66);
  ctx.lineTo(hx - r * 0.2, hatY - r * 0.74);
  ctx.lineTo(hx - r * 0.06, hatY - r * 0.64);
  ctx.lineTo(hx + r * 0.3, hatY - r * 0.72);
  ctx.quadraticCurveTo(hx + r * 0.42, hatY - r * 0.4, hx + r * 0.38, hatY);
  ctx.closePath();
  paint(p, '#2c2f3d', hatY - r * 0.72, hatY);
  ink(p, const [
    [-0.02, -1.56, 0.0, -1.42, 0.08, -1.34],
  ], color: '#0b0910', width: 0.045);
  ctx.fillStyle = p.flash ? '#fff' : '#a92a3c';
  ctx.fillRect(hx - r * 0.38, hatY - r * 0.2, r * 0.76, r * 0.12);
  if (!p.flash) {
    ctx.fillStyle = '#2f9e4f';
    for (final (lx, rot) in [(-0.2, -0.5), (-0.02, 0.5)]) {
      ellipse(ctx, hx + lx * r, hatY - r * 0.16, r * 0.14, r * 0.06, rot);
      ctx.fill();
    }
    ctx.fillStyle = '#ff3b4f';
    for (final (bx, by) in [(-0.1, -0.2), (-0.03, -0.12), (-0.16, -0.1)]) {
      ellipse(ctx, hx + bx * r, hatY + by * r, r * 0.045, r * 0.045);
      ctx.fill();
    }
  }

  // front stick arm with an ice crystal, pointing along the aim
  held(p, r * 0.48, r * 0.16, a + 0.1, () {
    _branch(p);
    final pulse = 1 + math.sin(t * 5) * 0.08;
    final cx = r * 1.08;
    ctx.beginPath();
    ctx.moveTo(cx - r * 0.2 * pulse, 0);
    ctx.lineTo(cx, -r * 0.3 * pulse);
    ctx.lineTo(cx + r * 0.2 * pulse, 0);
    ctx.lineTo(cx, r * 0.3 * pulse);
    ctx.closePath();
    paint(p, accent, -r * 0.3, r * 0.3);
    if (!p.flash) {
      ctx.fillStyle = rgba('#ffffff', 0.85);
      ellipse(ctx, cx - r * 0.04, -r * 0.08, r * 0.05, r * 0.08);
      ctx.fill();
    }
  });
}

void _stickArm(Pen p, double x, double y, double a) => held(p, x, y, a, () => _branch(p));

/// A twig arm drawn along +x from the shoulder, with a small fork.
void _branch(Pen p) {
  final ctx = p.ctx, r = p.r;
  ctx.lineCap = 'round';
  ctx.strokeStyle = outline;
  ctx.lineWidth = r * 0.17;
  _twig(p);
  ctx.strokeStyle = p.flash ? '#fff' : _stick;
  ctx.lineWidth = r * 0.08;
  _twig(p);
}

void _twig(Pen p) {
  final ctx = p.ctx, r = p.r;
  ctx.beginPath();
  ctx.moveTo(0, 0);
  ctx.lineTo(r * 0.85, 0);
  ctx.moveTo(r * 0.5, 0);
  ctx.lineTo(r * 0.68, -r * 0.2);
  ctx.stroke();
}
