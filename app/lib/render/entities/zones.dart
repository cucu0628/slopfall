// Player area effects: slashes, novas, meteors, arrow rain, lightning, ability rings.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import 'shared.dart';

void drawZone(Ctx2D ctx, Zone z, double t) {
  final k = z.maxLife > 0 ? math.max(0.0, z.life / z.maxLife) : 0.0;
  switch (z.kind) {
    case 'vortex':
    case 'singularity':
      final big = z.kind == 'singularity';
      final color = big ? '#e08aff' : '#aa89ff';
      final core = z.r * (0.14 + 0.05 * k);
      ctx.fillStyle = withAlpha('#281443', 0.34);
      circle(ctx, z.x, z.y, z.r);
      ctx.fill();
      ctx.strokeStyle = withAlpha(color, 0.55);
      ctx.lineWidth = 1.5;
      ctx.stroke();
      for (var i = 0; i < 3; i++) {
        final phase = (t * 1.4 + i / 3) % 1;
        final a = -t * 3 + i * tau / 3;
        ctx.strokeStyle = withAlpha(color, 0.25 + phase * 0.6);
        ctx.lineWidth = 2 + phase * 3;
        ctx.beginPath();
        ctx.arc(z.x, z.y, core + (z.r - core) * (1 - phase), a, a + 3.8);
        ctx.stroke();
      }
      ctx.fillStyle = '#090418';
      circle(ctx, z.x, z.y, core);
      ctx.fill();
      ctx.strokeStyle = '#ead9ff';
      ctx.lineWidth = 2;
      ctx.stroke();
      ctx.strokeStyle = color;
      ctx.beginPath();
      ctx.ellipse(z.x, z.y, core * 1.8, core * 0.32, -0.4, 0, tau);
      ctx.stroke();
    case 'slash':
    case 'slash3':
      final a0 = z.ang - z.arc / 2, a1 = z.ang + z.arc / 2;
      final sweep = a0 + (a1 - a0) * math.min(1, (1 - k) * 2.2);
      ctx.strokeStyle = z.kind == 'slash3' ? withAlpha('#ff466e', 0.9 * k) : withAlpha('#e8f1ff', 0.85 * k);
      ctx.lineWidth = z.r * 0.28;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.arc(z.x, z.y, z.r * 0.78, a0, sweep);
      ctx.stroke();
    case 'slash2':
      ctx.strokeStyle = withAlpha('#ffe08a', 0.9 * k);
      ctx.lineWidth = z.r * 0.3;
      ctx.beginPath();
      ctx.arc(z.x, z.y, z.r * 0.8, z.ang + t * 20, z.ang + t * 20 + tau * (1 - k * 0.5));
      ctx.stroke();
    case 'nova':
    case 'nova2':
    case 'nova3':
      if (z.delay > 0) return;
      final prog = 1 - k;
      final cur = z.r0 + (z.r - z.r0) * prog;
      ctx.strokeStyle = z.kind == 'nova3'
          ? withAlpha('#fff0be', k)
          : (z.kind == 'nova2' ? withAlpha('#ff3c1e', k) : withAlpha('#ff823c', k));
      ctx.lineWidth = (z.kind == 'nova3' ? 22 : 10) + 12 * k;
      circle(ctx, z.x, z.y, cur);
      ctx.stroke();
      ctx.fillStyle = withAlpha('#ff7828', 0.12 * k);
      ctx.fill();
    case 'meteor':
      if (z.delay > 0) {
        final p = 1 - z.delay / 0.7;
        ctx.fillStyle = 'rgba(255,80,30,0.15)';
        circle(ctx, z.x, z.y, z.r);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,120,40,0.8)';
        ctx.lineWidth = 2;
        ctx.stroke();
        ctx.fillStyle = 'rgba(255,120,40,0.25)';
        circle(ctx, z.x, z.y, z.r * p);
        ctx.fill();
        final my = z.y - (1 - p) * 700, mx = z.x + (1 - p) * 250;
        ctx.strokeStyle = 'rgba(255,190,90,0.6)';
        ctx.lineWidth = 16;
        ctx.lineCap = 'round';
        ctx.beginPath();
        ctx.moveTo(mx, my);
        ctx.lineTo(mx + 60, my - 160);
        ctx.stroke();
        ctx.fillStyle = '#ffdb8a';
        circle(ctx, mx, my, 16);
        ctx.fill();
      }
    case 'rain':
      if (z.delay > 0) {
        ctx.strokeStyle = 'rgba(182,255,122,0.5)';
        ctx.lineWidth = 2;
        circle(ctx, z.x, z.y, z.r * 0.5);
        ctx.stroke();
        final h = z.delay * 900;
        ctx.strokeStyle = '#d8ffb0';
        ctx.beginPath();
        for (var i = -1; i <= 1; i++) {
          ctx.moveTo(z.x + i * 12, z.y - h);
          ctx.lineTo(z.x + i * 12, z.y - h - 30);
        }
        ctx.stroke();
      }
    case 'bolt':
      if (z.pts.length < 4) return;
      ctx.save();
      ctx.lineCap = 'round';
      for (final (w, c) in [(7.0, withAlpha('#fff36b', 0.35 * k)), (2.5, withAlpha('#ffffff', k))]) {
        ctx.strokeStyle = c;
        ctx.lineWidth = w;
        var ax = z.pts[0], ay = z.pts[1];
        for (var i = 2; i < z.pts.length; i += 2) {
          final x0 = z.pts[i - 2], y0 = z.pts[i - 1], x1 = z.pts[i], y1 = z.pts[i + 1];
          for (var j = 1; j <= 4; j++) {
            final f = j / 4;
            final jit = j == 4 ? 0 : (rnd() - 0.5) * 18;
            final bx = x0 + (x1 - x0) * f + jit, by = y0 + (y1 - y0) * f + jit;
            ctx.drawLine(ax, ay, bx, by);
            ax = bx;
            ay = by;
          }
        }
      }
      ctx.restore();
    case 'hallow':
      _hallow(ctx, z, t);
    case 'smite':
    case 'smite2':
      _smite(ctx, z, k);
    case 'iceburst':
      ctx.strokeStyle = withAlpha('#d8f3ff', k);
      ctx.lineWidth = 6 * k + 1.5;
      circle(ctx, z.x, z.y, z.r * (1 - k * 0.6));
      ctx.stroke();
    case 'bash':
    case 'raise':
      ctx.strokeStyle = withAlpha(z.kind == 'bash' ? '#5b8cff' : '#c084ff', k);
      ctx.lineWidth = 8 * k + 2;
      circle(ctx, z.x, z.y, z.r * (1 - k * 0.7));
      ctx.stroke();
  }
}

/// Hallowed Ground: a disc of candlelight with a cross drawn on it, and motes
/// of light rising from it.
void _hallow(Ctx2D ctx, Zone z, double t) {
  final age = z.maxLife - z.life;
  final r = z.r * math.min(1.0, 0.4 + age * 3);
  final fade = math.min(1.0, z.life * 1.6); // goes out in the end
  ctx.fillStyle = withAlpha('#ffdf8c', 0.15 * fade);
  circle(ctx, z.x, z.y, r);
  ctx.fill();
  for (final (color, width) in [(withAlpha('#0b0910', 0.55 * fade), 6.0), (withAlpha('#ffe39a', 0.85 * fade), 2.6)]) {
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.beginPath();
    ctx.arc(z.x, z.y, r, 0, tau);
    // the cross, its arms widening towards the ring
    for (var i = 0; i < 4; i++) {
      final a = i * tau / 4, cos = math.cos(a), sin = math.sin(a);
      final len = r * (i == 1 ? 0.84 : 0.66);
      for (final side in [-1.0, 1.0]) {
        final x0 = r * 0.09, y0 = side * r * 0.09, y1 = side * r * 0.15;
        ctx.moveTo(z.x + x0 * cos - y0 * sin, z.y + x0 * sin + y0 * cos);
        ctx.lineTo(z.x + len * cos - y1 * sin, z.y + len * sin + y1 * cos);
      }
      ctx.lineTo(z.x + len * cos + r * 0.15 * sin, z.y + len * sin - r * 0.15 * cos);
    }
    ctx.stroke();
  }
  ctx.fillStyle = withAlpha('#fff3cc', 0.9 * fade);
  ctx.beginPath();
  for (var i = 0; i < 22; i++) {
    final up = (t * 0.55 + i * 0.381966) % 1;
    final a = i * 2.39996, d = r * math.sqrt((i + 0.5) / 22) * 0.95;
    final x = z.x + math.cos(a) * d, y = z.y + math.sin(a) * d - up * 46, s = 3.4 * (1 - up);
    ctx.moveTo(x, y - s * 1.6);
    ctx.lineTo(x + s, y);
    ctx.lineTo(x, y + s * 1.6);
    ctx.lineTo(x - s, y);
    ctx.closePath();
  }
  ctx.fill();
}

/// Smite: a ring closes on the spot, then a shaft of light stands on it.
void _smite(Ctx2D ctx, Zone z, double k) {
  final gold = z.kind == 'smite2' ? '#ffb347' : '#ffe39a';
  if (z.delay > 0) {
    ctx.strokeStyle = withAlpha(gold, 0.7);
    ctx.lineWidth = 2;
    circle(ctx, z.x, z.y, z.r * math.min(1.0, 0.35 + z.delay * 2));
    ctx.stroke();
    return;
  }
  ctx.fillStyle = withAlpha(gold, 0.3 * k);
  circle(ctx, z.x, z.y, z.r);
  ctx.fill();
  // narrow, and pointed at the top: it must not hide the fight behind it
  final wide = math.min(20.0, z.r * 0.24), top = z.y - 430;
  for (final (w, c) in [(wide, withAlpha(gold, 0.5 * k)), (wide * 0.42, withAlpha('#fffbe8', 0.9 * k))]) {
    final half = w * (0.35 + 0.65 * k);
    ctx.fillStyle = c;
    ctx.beginPath();
    ctx.moveTo(z.x, top);
    ctx.lineTo(z.x + half, z.y);
    ctx.quadraticCurveTo(z.x, z.y + half * 0.8, z.x - half, z.y);
    ctx.closePath();
    ctx.fill();
  }
}

/// Soul Chain between two heroes: the band it sears, and links of iron over a
/// glowing thread. [r] is half its width.
void drawTether(Ctx2D ctx, double x0, double y0, double x1, double y1, double r, String evo, double t) {
  final color = switch (evo) { 'lifeline' => '#a8f0b4', 'wrath' => '#ff8a3d', _ => '#ffc9e8' };
  void line(Object style, double width, [List<double> dash = const [], double offset = 0]) {
    ctx.strokeStyle = style;
    ctx.lineWidth = width;
    ctx.setLineDash(dash);
    ctx.lineDashOffset = offset;
    ctx.beginPath();
    ctx.moveTo(x0, y0);
    ctx.lineTo(x1, y1);
    ctx.stroke();
  }

  ctx.lineCap = 'round';
  line(withAlpha(color, 0.13 + 0.03 * math.sin(t * 6)), r * 2);
  ctx.lineCap = 'butt';
  final w = evo == 'wrath' ? 12.0 : 9.0;
  line('#0b0910', w, const [17, 5]);
  line(color, w - 5, const [11, 11], -3);
  line(color, 2.2);
  ctx.setLineDash(const []);
}
