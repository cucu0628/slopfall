// The four treasure chests, inked like the figures. The same drawing lies on
// the ground in a run and opens on the chest screen.

import 'dart:math' as math;

import 'canvas2d.dart';
import 'heroes/shared.dart';
import 'hud_ink.dart' show tint;

class _Make {
  final String wood, metal, metalLit, lining, light;
  const _Make(this.wood, this.metal, this.metalLit, this.lining, this.light);
}

const _makes = [
  _Make('#75522f', '#5f5862', '#8b828d', '#33241c', '#ffe2a6'),
  _Make('#4b3a35', '#6d7b92', '#a3b3cb', '#1d2738', '#a9d6ff'),
  _Make('#43294f', '#6b5676', '#9b83ab', '#2a1038', '#dba6ff'),
  _Make('#6b1b22', '#c9922f', '#ffdc83', '#4a0f1c', '#ffe08a'),
];

/// The light that comes out of a chest of this tier.
String chestLight(int tier) => _makes[tier].light;

const double _seam = 0.95; // height of the body, in units of r

/// Draws a chest standing on ([x], [y]), 2.7 [r] wide. [open] swings the lid
/// back (a few hundredths already let the light out of the seam); without
/// [lock] the padlock is gone.
void drawChest(Ctx2D ctx, double x, double y, double r, int tier, {double open = 0, bool lock = true, double t = 0}) {
  final m = _makes[tier], p = Pen(ctx, r, false);
  final a = open.clamp(0.0, 1.1) * math.pi / 2;
  final lift = math.sin(a) * 1.15;
  ctx.save();
  ctx.translate(x, y);
  if (tier == 3) _claws(p, m);
  if (open > 0) _inside(p, m, lift, open);
  _body(p, m, tier);
  _lid(p, m, tier, lift, math.max(0.13, math.cos(a)), open, t);
  if (lock) {
    ctx.save();
    ctx.translate(0, -(_seam + lift * 0.4) * r);
    drawChestLock(ctx, r, tier);
    ctx.restore();
  }
  ctx.restore();
}

/// The padlock on its own, centred on the seam: it flies off when it breaks.
void drawChestLock(Ctx2D ctx, double r, int tier) {
  final m = _makes[tier], p = Pen(ctx, r, false);
  if (tier == 2) {
    // a skull holds this one shut
    ctx.beginPath();
    ctx.moveTo(-0.13 * r, 0.3 * r);
    ctx.lineTo(-0.15 * r, 0.13 * r);
    ctx.bezierCurveTo(-0.42 * r, 0.02 * r, -0.34 * r, -0.36 * r, 0, -0.36 * r);
    ctx.bezierCurveTo(0.34 * r, -0.36 * r, 0.42 * r, 0.02 * r, 0.15 * r, 0.13 * r);
    ctx.lineTo(0.13 * r, 0.3 * r);
    ctx.closePath();
    paint(p, '#d8cbb8', -0.36 * r, 0.3 * r);
    emberEyes(p, -0.13, -0.06, 0.26, m.light, 0.055);
    ink(p, const [
      [-0.04, 0.16, -0.04, 0.2, -0.04, 0.29],
      [0.05, 0.16, 0.05, 0.2, 0.05, 0.29],
    ]);
    return;
  }
  poly(p, const [(-0.22, -0.2), (0.22, -0.2), (0.25, 0.16), (0, 0.36), (-0.25, 0.16)]);
  paint(p, tier == 3 ? m.metalLit : m.metalLit, -0.2 * r, 0.36 * r);
  ellipse(ctx, 0, -0.01 * r, 0.075 * r, 0.075 * r);
  flat(p, outline);
  poly(p, const [(-0.035, 0), (0.035, 0), (0.06, 0.18), (-0.06, 0.18)]);
  flat(p, outline);
}

/// The lining of the lid, the lit mouth and what lies in it.
void _inside(Pen p, _Make m, double lift, double open) {
  final ctx = p.ctx, r = p.r;
  poly(p, [(-1.24, -_seam - 0.08), (1.24, -_seam - 0.08), (1.34, -_seam - lift), (-1.34, -_seam - lift)]);
  ctx.fillStyle = m.lining;
  ctx.fill();
  if (lift > 0.4) {
    // light on the lining, cut off in a straight edge
    poly(p, [(-1.0, -_seam - 0.08), (1.0, -_seam - 0.08), (0.72, -_seam - lift * 0.62), (-0.72, -_seam - lift * 0.62)]);
    ctx.fillStyle = tint(m.light, m.lining, 0.42);
    ctx.fill();
  }
  poly(p, const [(-1.28, -_seam + 0.1), (1.28, -_seam + 0.1), (1.22, -_seam - 0.12), (-1.22, -_seam - 0.12)]);
  ctx.fillStyle = m.light;
  ctx.fill();
  if (open < 0.4) return;
  // a heap that nearly spills over the rim
  final up = math.min(1.0, (open - 0.4) / 0.4);
  ctx.beginPath();
  ctx.moveTo(-1.16 * r, -(_seam - 0.1) * r);
  for (final (x, h) in const [(-0.85, 0.16), (-0.5, 0.26), (-0.12, 0.22), (0.28, 0.32), (0.7, 0.2), (1.16, -0.1)]) {
    ctx.quadraticCurveTo((x - 0.2) * r, -(_seam + h * up + 0.06) * r, x * r, -(_seam + h * up) * r);
  }
  ctx.closePath();
  paint(p, '#d9a136', -(_seam + 0.3) * r, -(_seam - 0.1) * r);
  for (final (x, h) in const [(-0.7, 0.13), (-0.28, 0.2), (0.1, 0.17), (0.48, 0.2)]) {
    ellipse(ctx, x * r, -(_seam + h * up) * r, 0.13 * r, 0.09 * r, -0.2);
    flat(p, '#ffdf86');
    ctx.strokeStyle = outline;
    ctx.lineWidth = r * 0.045;
    ctx.stroke();
  }
}

void _body(Pen p, _Make m, int tier) {
  final ctx = p.ctx, r = p.r;
  poly(p, const [(-1.18, 0), (-1.3, -_seam), (1.3, -_seam), (1.18, 0)]);
  paint(p, m.wood, -_seam * r, 0);
  ink(p, const [
    [-1.24, -0.52, 0, -0.49, 1.24, -0.53],
    [-1.2, -0.25, 0.1, -0.28, 1.2, -0.24],
  ]);
  ink(p, const [
    [-0.5, -0.39, -0.3, -0.42, -0.12, -0.38],
    [0.3, -0.64, 0.42, -0.62, 0.55, -0.65],
    [0.36, -0.13, 0.48, -0.15, 0.56, -0.12],
  ], width: 0.035);
  if (tier == 0) {
    // years in the rain: a split plank and a hole gnawed at the foot
    ink(p, const [
      [0.05, -0.74, 0.16, -0.6, 0.1, -0.52],
      [-0.42, -0.24, -0.34, -0.12, -0.4, 0],
    ], width: 0.07);
    poly(p, const [(0.22, 0), (0.28, -0.16), (0.42, -0.11), (0.5, -0.19), (0.58, 0)]);
    flat(p, outline);
  }
  if (tier == 3) {
    // gilt scrolls between the straps
    ink(p, const [
      [-0.55, -0.2, -0.6, -0.62, -0.3, -0.55],
      [-0.3, -0.55, -0.1, -0.44, -0.34, -0.33],
      [0.55, -0.2, 0.6, -0.62, 0.3, -0.55],
      [0.3, -0.55, 0.1, -0.44, 0.34, -0.33],
    ], color: m.metalLit, width: 0.06);
  }
  // straps
  for (final s in const [-1.0, 1.0]) {
    poly(p, [(s * 0.7, 0), (s * 0.73, -_seam), (s * 0.97, -_seam), (s * 0.92, 0)]);
    paint(p, m.metal, -_seam * r, 0);
    if (tier == 1 || tier == 3) {
      poly(p, [(s * 1.18, 0), (s * 1.23, -0.36), (s * 0.99, -0.2), (s * 0.8, 0)]);
      paint(p, m.metal, -0.36 * r, 0);
    }
    for (final y in const [-0.6, -0.17]) {
      _rivet(p, m, s * 0.83, y);
    }
  }
  if (tier == 1) {
    // plated all along the foot
    poly(p, const [(-0.72, 0), (-0.72, -0.15), (0.72, -0.15), (0.72, 0)]);
    paint(p, m.metal, -0.15 * r, 0);
    for (final x in const [-0.45, 0.0, 0.45]) {
      _rivet(p, m, x, -0.075);
    }
  }
  // the rim the lid closes on
  poly(p, const [(-1.36, -_seam), (1.36, -_seam), (1.33, -_seam + 0.17), (-1.33, -_seam + 0.17)]);
  paint(p, m.metal, -_seam * r, (-_seam + 0.17) * r);
  if (tier == 2) _teeth(p, -_seam + 0.02, -1);
  if (tier == 3) {
    for (final x in const [-0.84, 0.84]) {
      _gem(p, x, -0.42, 0.12);
    }
  }
  ctx.lineCap = 'butt';
}

/// The lid, its front foreshortened by [f] while it swings back.
void _lid(Pen p, _Make m, int tier, double lift, double f, double open, double t) {
  final ctx = p.ctx, r = p.r;
  ctx.save();
  ctx.translate(0, -(_seam + lift) * r);
  ctx.scale(1, f);
  if (tier == 3) _crown(p, m);
  ctx.beginPath();
  ctx.moveTo(-1.34 * r, 0);
  ctx.bezierCurveTo(-1.4 * r, -0.62 * r, -1.1 * r, -0.8 * r, -0.62 * r, -0.85 * r);
  ctx.quadraticCurveTo(0, -0.9 * r, 0.62 * r, -0.85 * r);
  ctx.bezierCurveTo(1.1 * r, -0.8 * r, 1.4 * r, -0.62 * r, 1.34 * r, 0);
  ctx.closePath();
  paint(p, m.wood, -0.88 * r, 0);
  ink(p, const [
    [-1.3, -0.32, 0, -0.36, 1.3, -0.31],
    [-1.12, -0.61, 0, -0.66, 1.12, -0.6],
  ]);
  if (tier == 0) {
    ink(p, const [
      [-0.3, -0.85, -0.18, -0.74, -0.26, -0.62],
      [0.3, -0.33, 0.42, -0.22, 0.36, -0.14],
    ], width: 0.07);
  }
  for (final s in const [-1.0, 1.0]) {
    poly(p, [(s * 0.73, 0), (s * 0.68, -0.85), (s * 0.9, -0.81), (s * 0.97, 0)]);
    paint(p, m.metal, -0.85 * r, 0);
    _rivet(p, m, s * 0.82, -0.5);
  }
  if (tier == 1) {
    poly(p, const [(-0.14, 0), (-0.14, -0.88), (0.14, -0.88), (0.14, 0)]);
    paint(p, m.metal, -0.88 * r, 0);
    _rivet(p, m, 0, -0.6);
  }
  if (tier == 2 && open < 0.5) {
    // something is awake in there
    final squint = 0.75 + 0.25 * math.sin(t * 2.6);
    for (final s in const [-1.0, 1.0]) {
      poly(p, [(s * 0.12, -0.36), (s * 0.52, -0.36 - 0.24 * squint), (s * 0.5, -0.3), (s * 0.3, -0.24)]);
      ctx.fillStyle = m.light;
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = r * 0.07;
      ctx.stroke();
    }
  }
  poly(p, const [(-1.37, 0), (1.37, 0), (1.36, -0.15), (-1.36, -0.15)]);
  paint(p, m.metal, -0.15 * r, 0);
  ctx.restore();
  if (tier == 2 && open > 0.02) {
    ctx.save();
    ctx.translate(0, -(_seam + lift) * r);
    _teeth(p, 0, 1);
    ctx.restore();
  }
}

void _teeth(Pen p, double y, double dir) {
  for (final (i, x) in const [-1.08, -0.84, -0.58, -0.34, 0.34, 0.58, 0.84, 1.08].indexed) {
    final h = i.isEven ? 0.24 : 0.17;
    poly(p, [(x - 0.1, y), (x + 0.1, y), (x + 0.02, y + dir * h)]);
    p.ctx.fillStyle = '#e4d8c3';
    p.ctx.fill();
    p.ctx.strokeStyle = outline;
    p.ctx.lineWidth = p.r * 0.05;
    p.ctx.stroke();
  }
}

void _rivet(Pen p, _Make m, double x, double y) {
  ellipse(p.ctx, x * p.r, y * p.r, p.r * 0.055, p.r * 0.055);
  flat(p, m.metalLit);
  p.ctx.strokeStyle = outline;
  p.ctx.lineWidth = p.r * 0.035;
  p.ctx.stroke();
}

void _gem(Pen p, double x, double y, double s) {
  poly(p, [(x, y - s * 1.2), (x + s, y), (x, y + s * 1.2), (x - s, y)]);
  paint(p, '#e8354a', (y - s) * p.r, (y + s) * p.r);
}

void _crown(Pen p, _Make m) {
  poly(p, const [
    (-0.5, -0.8), (-0.6, -1.2), (-0.32, -1.02), (-0.2, -1.32), (0, -1.06), //
    (0.2, -1.32), (0.32, -1.02), (0.6, -1.2), (0.5, -0.8),
  ]);
  paint(p, m.metal, -1.32 * p.r, -0.8 * p.r);
  _gem(p, 0, -0.96, 0.08);
}

void _claws(Pen p, _Make m) {
  for (final s in const [-1.0, 1.0]) {
    poly(p, [(s * 0.86, -0.12), (s * 1.24, -0.2), (s * 1.42, 0.14), (s * 1.16, 0.08), (s * 1.08, 0.18), (s * 0.94, 0.08)]);
    paint(p, m.metal, -0.2 * p.r, 0.18 * p.r);
  }
}
