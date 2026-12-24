// Shapes the HUD, the minimap and the touch controls are made of, inked like
// the figures and the map: a heavy outline, flat bands of light and shade,
// edges cut by hand. No gradients, no blurs, no hairlines.

import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/painting.dart' show Offset, Path, Radius;
import 'package:nightfall_sim/nightfall_sim.dart' show hash;

import 'canvas2d.dart';
import 'heroes/index.dart';
import 'heroes/shared.dart' show ellipse, outline, tau;

const String iron = '#574a55';
const String ironLit = '#85747f';
const String ironDark = '#352c38';
const String hollow = '#17121b'; // inside of a gauge, a slot, a socket

/// [color] painted over [under] with strength [k], opaque.
Color tint(String color, String under, double k) => Color.lerp(cssColor(under), cssColor(color), k)!;

/// A rectangle with its corners knocked off unevenly. The same [seed] always
/// gives the same cut, so nothing trembles from frame to frame.
void cutPath(Ctx2D ctx, double x, double y, double w, double h, double c, int seed) {
  double j(int i) => hash(seed, i, 3) / 4294967296;
  double cut(int i) => c * (0.55 + j(i) * 0.75);
  final wob = math.min(1.6, c * 0.3);
  double o(int i) => (j(i + 20) - 0.5) * wob;
  ctx.beginPath();
  ctx.moveTo(x + cut(0), y + o(0));
  ctx.lineTo(x + w - cut(1), y + o(1));
  ctx.lineTo(x + w + o(2), y + cut(2));
  ctx.lineTo(x + w + o(3), y + h - cut(3));
  ctx.lineTo(x + w - cut(4), y + h + o(4));
  ctx.lineTo(x + cut(5), y + h + o(5));
  ctx.lineTo(x + o(6), y + h - cut(6));
  ctx.lineTo(x + o(7), y + cut(7));
  ctx.closePath();
}

void _inkLine(Ctx2D ctx, double width) {
  ctx.strokeStyle = outline;
  ctx.lineWidth = width;
  ctx.lineJoin = 'round';
  ctx.stroke();
}

/// A forged frame: ink, iron with a lit upper edge, and the [face] inside.
void inkFrame(Ctx2D ctx, double x, double y, double w, double h, {double rim = 3, double cut = 6, int seed = 1, Object face = hollow, Object metal = iron, Object lit = ironLit}) {
  cutPath(ctx, x, y, w, h, cut, seed);
  _inkLine(ctx, 4);
  ctx.fillStyle = metal;
  ctx.fill();
  ctx.fillStyle = lit;
  ctx.fillRect(x + cut, y + 0.6, w - cut * 2, math.max(1.2, rim * 0.45));
  cutPath(ctx, x + rim, y + rim, w - rim * 2, h - rim * 2, cut * 0.7, seed + 1);
  ctx.fillStyle = face;
  ctx.fill();
  _inkLine(ctx, 1.4);
}

/// A gauge filled to [k] with flat [color]; the liquid ends in a slanted edge.
void inkGauge(Ctx2D ctx, double x, double y, double w, double h, double k, String color, {int seed = 1, bool frame = true}) {
  if (frame) inkFrame(ctx, x - 3, y - 3, w + 6, h + 6, cut: 5, seed: seed);
  final fw = w * k.clamp(0.0, 1.0);
  if (fw <= 0) return;
  final slant = k >= 1 ? 0.0 : math.min(4.0, fw);
  void band(double y0, double y1, Object c) {
    ctx.fillStyle = c;
    ctx.beginPath();
    ctx.moveTo(x, y + h * y0);
    ctx.lineTo(x + fw - slant * y0, y + h * y0);
    ctx.lineTo(x + fw - slant * y1, y + h * y1);
    ctx.lineTo(x, y + h * y1);
    ctx.fill();
  }

  band(0, 1, color);
  band(0.08, 0.3, tint('#ffe9d6', color, 0.36));
  band(0.68, 1, tint(outline, color, 0.4));
  // the ink line where the liquid ends
  if (slant > 0) {
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(x + fw, y);
    ctx.lineTo(x + fw - slant, y + h);
    ctx.stroke();
  }
}

/// A brush stroke centred on ([cx], [cy]), the menu's mark for what matters.
/// [reach] (0..1) draws it outwards from the middle.
void swash(Ctx2D ctx, double cx, double cy, double w, double h, Object color, {double rag = 20, double reach = 1}) {
  if (reach <= 0.02) return;
  final l = cx - w / 2 * reach, r = cx + w / 2 * reach, t = cy - h / 2, e = rag * reach;
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.moveTo(l - e * 0.2, t + h * 0.3);
  ctx.lineTo(l + e * 0.25, t + h * 0.13);
  ctx.quadraticCurveTo(cx, t - h * 0.02, r + e * 0.1, t + h * 0.08);
  ctx.lineTo(r + e * 0.85, t + h * 0.05);
  ctx.lineTo(r + e * 0.4, t + h * 0.24);
  ctx.lineTo(r + e * 1.15, t + h * 0.31);
  ctx.lineTo(r + e * 0.5, t + h * 0.45);
  ctx.lineTo(r + e * 0.95, t + h * 0.57);
  ctx.lineTo(r + e * 0.3, t + h * 0.67);
  ctx.lineTo(r + e * 0.6, t + h * 0.83);
  ctx.lineTo(r, t + h * 0.88);
  ctx.quadraticCurveTo(cx, t + h * 1.02, l + e * 0.1, t + h * 0.92);
  ctx.lineTo(l - e * 0.7, t + h * 0.86);
  ctx.lineTo(l - e * 0.15, t + h * 0.68);
  ctx.lineTo(l - e, t + h * 0.55);
  ctx.closePath();
  ctx.fill();
}

/// A round socket for something with a cooldown ([cd] of it left, 0 = ready).
/// Ready, its face takes the [ready] colour.
void inkSocket(Ctx2D ctx, double cx, double cy, double r, double cd, String ready, {bool lit = true}) {
  final on = cd <= 0 && lit;
  ellipse(ctx, cx, cy, r, r);
  _inkLine(ctx, 4);
  ctx.fillStyle = iron;
  ctx.fill();
  // the rim catches the moon on the upper left
  ctx.strokeStyle = ironLit;
  ctx.lineWidth = r * 0.07;
  ctx.beginPath();
  ctx.arc(cx, cy, r * 0.94, math.pi * 0.95, math.pi * 1.6);
  ctx.stroke();
  final q = r * 0.82;
  ellipse(ctx, cx, cy, q, q);
  ctx.fillStyle = on ? tint(ready, hollow, 0.34) : hollow;
  ctx.fill();
  if (cd > 0) {
    // the part already recovered
    ctx.fillStyle = tint(ready, hollow, 0.24);
    ctx.beginPath();
    ctx.moveTo(cx, cy);
    ctx.arc(cx, cy, q, -math.pi / 2, -math.pi / 2 + tau * (1 - cd.clamp(0.0, 1.0)));
    ctx.closePath();
    ctx.fill();
  } else if (on) {
    // a flat crescent of shade, like on every round thing in this world
    ctx.fillStyle = 'rgba(10,6,24,0.34)';
    ctx.beginPath();
    ctx.arc(cx, cy, q, -0.35, math.pi * 0.85);
    ctx.quadraticCurveTo(cx + q * 0.25, cy + q * 0.6, cx + math.cos(-0.35) * q, cy + math.sin(-0.35) * q);
    ctx.fill();
  }
  ellipse(ctx, cx, cy, q, q);
  _inkLine(ctx, 1.8);
  if (on) {
    ctx.strokeStyle = ready;
    ctx.lineWidth = math.max(1.6, r * 0.07);
    ellipse(ctx, cx, cy, q - r * 0.08, q - r * 0.08);
    ctx.stroke();
  }
}

/// A blank keycap; the caller writes the key's name on it.
void inkKey(Ctx2D ctx, double x, double y, double w, double h) {
  cutPath(ctx, x, y + 2, w, h, 3, 9);
  _inkLine(ctx, 3);
  ctx.fillStyle = ironDark;
  ctx.fill();
  cutPath(ctx, x, y, w, h - 1, 3, 9);
  ctx.fillStyle = iron;
  ctx.fill();
  _inkLine(ctx, 1.4);
}

/// The hero's portrait in a medallion. Drawn once, then only copied.
class HudPortrait {
  Image2D? _image;
  String _key = '';

  static const _box = 3.4; // side of the image, in medallion radii

  void draw(Ctx2D ctx, String charId, String accent, double cx, double cy, double r, double dpr) {
    final key = '$charId/$r/$dpr';
    if (key != _key) {
      _image?.dispose();
      _key = key;
      final side = (_box * r * dpr).ceil();
      _image = offscreen(side, side, (g) {
        g.scale(dpr, dpr);
        g.translate(_box * r / 2, _box * r / 2);
        _paint(g, charId, accent, r);
      });
    }
    final s = _box * r;
    ctx.drawImage(_image!, cx - s / 2, cy - s / 2, s, s);
  }

  void _paint(Ctx2D g, String charId, String accent, double r) {
    ellipse(g, 0, 0, r, r);
    _inkLine(g, 4);
    g.fillStyle = iron;
    g.fill();
    g.strokeStyle = ironLit;
    g.lineWidth = r * 0.08;
    g.beginPath();
    g.arc(0, 0, r * 0.94, math.pi * 0.95, math.pi * 1.6);
    g.stroke();
    ellipse(g, 0, 0, r * 0.83, r * 0.83);
    g.fillStyle = tint(accent, '#1a1524', 0.26);
    g.fill();
    _inkLine(g, 1.8);
    // the bust is cut off by the ring below, but hats and hoods rise over it
    g.save();
    final q = r * 0.79;
    g.canvas.clipPath(Path()
      ..moveTo(-q, -r * 1.7)
      ..lineTo(q, -r * 1.7)
      ..lineTo(q, 0)
      ..arcToPoint(Offset(-q, 0), radius: Radius.circular(q))
      ..close());
    drawCharacterBody(g, charId, -r * 0.04, r * 0.52, r * 0.98, 1, 0.12, 0);
    g.restore();
  }

  void dispose() {
    _image?.dispose();
    _image = null;
    _key = '';
  }
}
