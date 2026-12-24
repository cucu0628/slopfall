// Drawing primitives for the hero figures: shaded, outlined shapes, feet,
// eyes, head, hands and a helper to draw held weapons.

import 'dart:math' as math;
import 'dart:ui' show Color;

import '../canvas2d.dart';
import '../sprites.dart' show rgba;

const double tau = math.pi * 2;

const String outline = '#0b0910';

const String skin = '#f0c39d';

class Pen {
  final Ctx2D ctx;
  final double r;
  final bool flash;

  /// Outline width in units of r; big figures take a finer one.
  final double line;
  const Pen(this.ctx, this.r, this.flash, [this.line = 0.115]);
}

final Map<(Color?, double, double), Gradient2D> _shades = {};

const _bands = [
  (0.0, Color(0x33fff0d6)),
  (0.2, Color(0x33fff0d6)),
  (0.23, Color(0x00fff0d6)),
  (0.6, Color(0x000a0618)),
  (0.63, Color(0x570a0618)),
  (1.0, Color(0x6b0a0618)),
];

/// The bands of light and shade between [y0] and [y1], on [color] if that is
/// given. The same few come back in every frame.
Gradient2D _shade(Ctx2D ctx, Color? color, double y0, double y1) {
  if (_shades.length > 600) _shades.clear();
  final key = (color, y0, y1);
  final cached = _shades[key];
  if (cached != null) return cached;
  // tilted, so the band edges never lie flat across a figure
  final g = _shades[key] = ctx.createLinearGradient(0, y0, (y1 - y0) * 0.3, y1);
  for (final (at, band) in _bands) {
    g.addColorStop(at, color == null ? band : Color.alphaBlend(band, color));
  }
  return g;
}

/// Fills the current path with a colour, inks its lit and shaded side in flat
/// bands (hard edges, like a drawing, no soft gradient) and outlines it.
void paint(Pen p, Object color, double y0, double y1, [bool withOutline = true]) {
  final ctx = p.ctx;
  final plain = color is Color ? color : color is String ? cssColor(color) : null;
  if (p.flash) {
    ctx.fillStyle = '#ffffff';
    ctx.fill();
  } else if (plain != null && plain.a == 1) {
    // colour and bands in one go: figures are made of dozens of shapes
    ctx.fillStyle = _shade(ctx, plain, y0, y1);
    ctx.fill();
  } else {
    ctx.fillStyle = color;
    ctx.fill();
    ctx.fillStyle = _shade(ctx, null, y0, y1);
    ctx.fill();
  }
  if (withOutline) {
    ctx.strokeStyle = outline;
    ctx.lineWidth = p.r * p.line;
    ctx.lineJoin = 'round';
    ctx.stroke();
  }
}

/// Flat detail in the current path (trims, straps, markings).
void flat(Pen p, Object color) {
  p.ctx.fillStyle = p.flash ? '#ffffff' : color;
  p.ctx.fill();
}

/// Thin pen strokes inside a shape: folds, seams, scratches, hair. Each line
/// is `[x0, y0, cx, cy, x1, y1]` in units of r.
void ink(Pen p, List<List<double>> lines, {Object color = outline, double width = 0.055}) {
  if (p.flash) return;
  final ctx = p.ctx, r = p.r;
  ctx.strokeStyle = color;
  ctx.lineWidth = r * width;
  ctx.lineCap = 'round';
  ctx.beginPath();
  for (final l in lines) {
    ctx.moveTo(l[0] * r, l[1] * r);
    ctx.quadraticCurveTo(l[2] * r, l[3] * r, l[4] * r, l[5] * r);
  }
  ctx.stroke();
  ctx.lineCap = 'butt';
}

/// A closed polygon through [pts] (x, y in units of r).
void poly(Pen p, List<(double, double)> pts) {
  final ctx = p.ctx, r = p.r;
  ctx.beginPath();
  for (final (i, (x, y)) in pts.indexed) {
    i == 0 ? ctx.moveTo(x * r, y * r) : ctx.lineTo(x * r, y * r);
  }
  ctx.closePath();
}

/// A closed curve in units of r: the first entry is the start, then every
/// entry is a line (2 numbers), a quadratic (4) or a cubic (6) to its end.
void shape(Pen p, List<List<double>> path) {
  final ctx = p.ctx, r = p.r;
  ctx.beginPath();
  for (final (i, c) in path.indexed) {
    if (i == 0) {
      ctx.moveTo(c[0] * r, c[1] * r);
    } else if (c.length == 2) {
      ctx.lineTo(c[0] * r, c[1] * r);
    } else if (c.length == 4) {
      ctx.quadraticCurveTo(c[0] * r, c[1] * r, c[2] * r, c[3] * r);
    } else {
      ctx.bezierCurveTo(c[0] * r, c[1] * r, c[2] * r, c[3] * r, c[4] * r, c[5] * r);
    }
  }
  ctx.closePath();
}

/// Two eyes burning out of a shadowed face or a visor.
void emberEyes(Pen p, double x, double y, double gap, String color, [double size = 0.075]) {
  final ctx = p.ctx, r = p.r;
  for (final dx in [0.0, gap]) {
    if (!p.flash) {
      ellipse(ctx, (x + dx) * r, y * r, r * size * 1.9, r * size * 1.7);
      flat(p, rgba(color, 0.28));
    }
    ellipse(ctx, (x + dx) * r, y * r, r * size, r * size * 1.15);
    flat(p, color);
  }
}

void ellipse(Ctx2D ctx, double x, double y, double rx, double ry, [double rot = 0]) {
  ctx.beginPath();
  ctx.ellipse(x, y, rx, ry, rot, 0, tau);
}

void roundBody(Ctx2D ctx, double r, double top, double bottom, double wTop, double wBottom) {
  ctx.beginPath();
  ctx.moveTo(-wTop / 2, top + r * 0.12);
  ctx.quadraticCurveTo(-wTop / 2, top, -wTop / 2 + r * 0.15, top);
  ctx.lineTo(wTop / 2 - r * 0.15, top);
  ctx.quadraticCurveTo(wTop / 2, top, wTop / 2, top + r * 0.12);
  ctx.lineTo(wBottom / 2, bottom - r * 0.1);
  ctx.quadraticCurveTo(wBottom / 2, bottom, wBottom / 2 - r * 0.15, bottom);
  ctx.lineTo(-wBottom / 2 + r * 0.15, bottom);
  ctx.quadraticCurveTo(-wBottom / 2, bottom, -wBottom / 2, bottom - r * 0.1);
  ctx.closePath();
}

void feet(Pen p, double walk, String color) {
  final ctx = p.ctx, r = p.r;
  final s = math.sin(walk);
  for (final (side, ph) in [(-1.0, s), (1.0, -s)]) {
    ellipse(ctx, side * r * 0.3 + ph * r * 0.18, r * 0.95 - math.max(0, ph) * r * 0.1, r * 0.26, r * 0.17);
    paint(p, color, r * 0.76, r * 1.12);
  }
}

void eyes(Pen p, double hx, double hy, double ly, [String color = '#141824']) {
  final ctx = p.ctx, r = p.r;
  // Looking down moves the eyes down; looking up barely moves them so they
  // never slide under a hat brim. The glint shows the look direction instead.
  final ey = hy + (ly > 0 ? ly * 0.1 : ly * 0.03) * r;
  ctx.fillStyle = p.flash ? '#ffffff' : color;
  for (final dx in [0.02, 0.32]) {
    ellipse(ctx, hx + dx * r, ey, r * 0.07, r * 0.11);
    ctx.fill();
  }
  if (!p.flash) {
    ctx.fillStyle = 'rgba(255,255,255,0.9)';
    for (final dx in [0.04, 0.34]) {
      ellipse(ctx, hx + dx * r, ey - r * 0.04 + math.min(0, ly) * r * 0.035, r * 0.025, r * 0.035);
      ctx.fill();
    }
  }
}

(double, double) head(Pen p, [String color = skin]) {
  final ctx = p.ctx, r = p.r;
  final hx = r * 0.04, hy = -r * 0.5;
  ellipse(ctx, hx, hy, r * 0.6, r * 0.57);
  paint(p, color, hy - r * 0.6, hy + r * 0.6);
  // cheek blush
  if (!p.flash && color == skin) {
    ctx.fillStyle = 'rgba(230,110,110,0.3)';
    ellipse(ctx, hx + r * 0.35, hy + r * 0.18, r * 0.1, r * 0.06);
    ctx.fill();
  }
  return (hx, hy);
}

void hand(Pen p, double x, double y, [String color = skin]) {
  ellipse(p.ctx, x, y, p.r * 0.15, p.r * 0.15);
  paint(p, color, y - p.r * 0.15, y + p.r * 0.15);
}

/// Runs [fn] in a frame rotated around the weapon grip.
void held(Pen p, double gx, double gy, double a, void Function() fn) {
  final ctx = p.ctx;
  ctx.save();
  ctx.translate(gx, gy);
  ctx.rotate(a);
  fn();
  ctx.restore();
}
