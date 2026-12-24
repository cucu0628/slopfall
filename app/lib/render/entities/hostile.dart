// Enemy projectiles and boss hazards (slams, shockwaves, lasers, meteors).

import 'dart:math' as math;
import 'dart:ui' show FilterQuality;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../heroes/shared.dart' show outline;
import '../hud_ink.dart' show tint;
import '../sprites.dart';
import 'pickups.dart';
import 'shared.dart';

String eprojColor(String kind) => switch (kind) {
      'arrow' => '#ffe9b0',
      'skull' => '#b26bff',
      'web' => '#e8e8f0',
      'ice' => '#9ad8ff',
      'stone' => '#c9b08e',
      _ => '#ff2e88',
    };

void drawEnemyProjectile(Ctx2D ctx, EnemyProjectile b, double x, double y) {
  if (b.kind == 'web') {
    ctx.strokeStyle = 'rgba(235,235,245,0.9)';
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    for (var i = 0; i < 6; i++) {
      final a = (i * tau) / 6;
      ctx.moveTo(x, y);
      ctx.lineTo(x + math.cos(a) * b.r * 1.3, y + math.sin(a) * b.r * 1.3);
    }
    ctx.stroke();
    circle(ctx, x, y, b.r * 0.55);
    ctx.stroke();
    circle(ctx, x, y, b.r);
    ctx.stroke();
    return;
  }
  if (b.kind == 'ice') {
    final a = math.atan2(b.vy, b.vx);
    ctx.fillStyle = '#c8f0ff';
    ctx.beginPath();
    ctx.moveTo(x + math.cos(a) * b.r * 2, y + math.sin(a) * b.r * 2);
    ctx.lineTo(x + math.cos(a + 1.7) * b.r * 0.7, y + math.sin(a + 1.7) * b.r * 0.7);
    ctx.lineTo(x - math.cos(a) * b.r * 1.2, y - math.sin(a) * b.r * 1.2);
    ctx.lineTo(x + math.cos(a - 1.7) * b.r * 0.7, y + math.sin(a - 1.7) * b.r * 0.7);
    ctx.closePath();
    ctx.fill();
    return;
  }
  if (b.kind == 'stone') {
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(b.life * 7);
    _chunk(ctx, b.r * 1.5, '#cdb496');
    ctx.restore();
    return;
  }
  if (b.kind == 'arrow') {
    var sp = hypot(b.vx, b.vy);
    if (sp == 0) sp = 1;
    ctx.strokeStyle = '#ffe9b0';
    ctx.lineWidth = 2.5;
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(x - (b.vx / sp) * 16, y - (b.vy / sp) * 16);
    ctx.stroke();
    ctx.fillStyle = '#ff6a6a';
    circle(ctx, x, y, 3);
    ctx.fill();
    return;
  }
  ctx.fillStyle = eprojColor(b.kind);
  circle(ctx, x, y, b.r);
  ctx.fill();
  ctx.fillStyle = '#ffffff';
  circle(ctx, x, y, b.r * 0.45);
  ctx.fill();
}

double _orOne(double v) => v == 0 ? 1 : v;

/// A rock around the origin.
void _chunk(Ctx2D ctx, double r, String color) {
  void path(double k) {
    ctx.beginPath();
    for (final (i, (px, py)) in const [(-0.9, -0.3), (-0.35, -0.95), (0.5, -0.85), (1.0, -0.1), (0.7, 0.75), (-0.2, 0.95), (-0.85, 0.5)].indexed) {
      i == 0 ? ctx.moveTo(px * r * k, py * r * k) : ctx.lineTo(px * r * k, py * r * k);
    }
    ctx.closePath();
  }

  path(1);
  ctx.fillStyle = color;
  ctx.fill();
  ctx.strokeStyle = outline;
  ctx.lineWidth = math.max(2.5, r * 0.16);
  ctx.lineJoin = 'round';
  ctx.stroke();
  path(0.55);
  ctx.fillStyle = 'rgba(255,240,214,0.22)';
  ctx.fill();
}

/// What an attack leaves in the ground, and what it looks like while falling.
String _tone(Hazard h) => switch (h.kind) {
      'glob' => h.leaves == 'venom' ? '#a8d23a' : '#58b7f0',
      'boulder' => h.leaves == 'lava' ? '#ff7a1f' : '#c9a57c',
      'icicle' || 'frost' || 'graves' => h.kind == 'graves' ? '#b48cff' : '#a9e4ff',
      'strand' => '#efeaf6',
      'fissure' => '#ff9a3d',
      'beam' || 'void' => '#ff4fa0',
      'goo' => '#2c7c94',
      'venom' => '#8fbf2c',
      'lava' => '#e8531c',
      _ => '#ff3c3c',
    };

/// The danger zone of something about to land: the rim is always the same
/// red, the fill grows until it hits.
void _target(Ctx2D ctx, Hazard h, double t) {
  final p = (1 - h.warn / _orOne(h.maxWarn)).clamp(0.0, 1.0), color = _tone(h);
  ctx.fillStyle = withAlpha(color, 0.14);
  circle(ctx, h.x, h.y, h.r);
  ctx.fill();
  ctx.fillStyle = withAlpha(color, 0.3);
  circle(ctx, h.x, h.y, h.r * p);
  ctx.fill();
  circle(ctx, h.x, h.y, h.r);
  ctx.strokeStyle = 'rgba(11,9,16,0.55)';
  ctx.lineWidth = 6;
  ctx.stroke();
  ctx.strokeStyle = withAlpha('#ff4a3c', 0.72 + math.sin(t * 20) * 0.25);
  ctx.lineWidth = 3;
  ctx.stroke();
}

/// Seconds a thrown thing can be seen falling.
const double _fall = 0.5;

/// What falls on a target, drawn above the figures.
void _falling(Ctx2D ctx, Hazard h, double t) {
  if (h.warn <= 0 || h.warn > _fall) return;
  final k = h.warn / _fall, y = h.y - k * 520, size = h.r * 0.42;
  ctx.save();
  ctx.translate(h.x + k * 40, y);
  switch (h.kind) {
    case 'boulder':
      ctx.rotate(t * 5 + h.id);
      _chunk(ctx, size, h.leaves == 'lava' ? '#6a4038' : '#a08c74');
      if (h.leaves == 'lava') {
        ctx.fillStyle = '#ff9a2a';
        circle(ctx, 0, 0, size * 0.4);
        ctx.fill();
      }
    case 'icicle':
      ctx.beginPath();
      ctx.moveTo(-size * 0.42, -size * 1.5);
      ctx.lineTo(size * 0.42, -size * 1.5);
      ctx.lineTo(0, size * 1.1);
      ctx.closePath();
      ctx.fillStyle = '#9fd8f4';
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 3.5;
      ctx.lineJoin = 'round';
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(-size * 0.3, -size * 1.38);
      ctx.lineTo(-size * 0.02, -size * 1.38);
      ctx.lineTo(0, size * 0.7);
      ctx.closePath();
      ctx.fillStyle = '#eafaff';
      ctx.fill();
    default:
      ctx.beginPath();
      ctx.moveTo(0, -size * 1.7);
      ctx.quadraticCurveTo(size * 1.1, 0, 0, size * 0.8);
      ctx.quadraticCurveTo(-size * 1.1, 0, 0, -size * 1.7);
      ctx.closePath();
      ctx.fillStyle = _tone(h);
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 3.5;
      ctx.stroke();
      ctx.fillStyle = 'rgba(255,255,255,0.6)';
      ctx.beginPath();
      ctx.ellipse(-size * 0.2, size * 0.1, size * 0.13, size * 0.24, 0.3, 0, tau);
      ctx.fill();
  }
  ctx.restore();
}

/// Pre-baked puddle sprites (one 128×128 cell per pool kind = 320 KB total),
/// replacing 60-80 per-frame quadratic-bezier GPU path tessellations on boss
/// waves with a single drawRawAtlas call.
class PoolBatch {
  static const List<String> _kinds = ['goo', 'venom', 'lava', 'void', 'frost'];
  static const double _cell = 128;
  static const double _refR = 50;

  SpriteBatch? _batch;
  final List<(double, double, double, Object)> _bubbles = [];

  SpriteBatch _build() {
    final img = offscreen((_cell * _kinds.length).toInt(), _cell.toInt(), (g) {
      for (var i = 0; i < _kinds.length; i++) {
        final kind = _kinds[i];
        final h = Hazard(id: i + 1, kind: kind, x: i * _cell + _cell / 2, y: _cell / 2, r: _refR, dmg: 0, life: 1);
        _drawPoolBody(g, h, 0);
      }
    });
    return SpriteBatch(img);
  }

  void prepare() => _batch ??= _build();

  void add(Hazard h, double t, {required bool bubbles}) {
    final idx = _kinds.indexOf(h.kind);
    if (idx < 0) return;
    final k = math.min(1.0, h.life / 0.7);
    if (k <= 0.01) return;
    final pulse = 1.0 + 0.02 * math.sin(t * 3 + h.id * 1.9);
    final ang = (h.id * 1.7) % tau;
    final scale = (h.r * k * pulse) / _refR;
    (_batch ??= _build()).add(
      idx * _cell,
      0,
      _cell,
      _cell,
      h.x,
      h.y,
      scale,
      cos: math.cos(ang),
      sin: math.sin(ang),
    );
    if (bubbles && h.kind != 'frost') {
      for (var i = 0; i < 3; i++) {
        final b = (t * 0.8 + i * 0.37 + h.id * 0.13) % 1, a = i * 2.2 + h.id;
        _bubbles.add((
          h.x + math.cos(a) * h.r * 0.45 * k,
          h.y + math.sin(a) * h.r * 0.4 * k - b * 6,
          2 + b * 3.5,
          withAlpha(h.kind == 'void' ? '#ff7ac0' : '#ffffff', 0.5 * (1 - b)),
        ));
      }
    }
  }

  void flush(Ctx2D ctx) {
    _batch?.flush(ctx.canvas, quality: FilterQuality.low);
    for (final (x, y, r, color) in _bubbles) {
      ctx.fillStyle = color;
      circle(ctx, x, y, r);
      ctx.fill();
    }
    _bubbles.clear();
  }

  void clear() {
    _batch?.dispose();
    _batch = null;
    _bubbles.clear();
  }
}

/// The three layered uneven blobs of a puddle (used both live and for baking).
void _drawPoolBody(Ctx2D ctx, Hazard h, double t) {
  final k = math.min(1.0, h.life / 0.7);
  const n = 9;
  void path(double scale) {
    double at(int i) => h.r * k * scale * (0.93 + 0.1 * math.sin(i * 2.4 + h.id * 1.7) + 0.02 * math.sin(t * 3 + i * 1.9));
    (double, double) pt(int i) {
      final a = (i % n) * tau / n, r = at(i % n);
      return (h.x + math.cos(a) * r, h.y + math.sin(a) * r * 0.94);
    }

    ctx.beginPath();
    for (var i = 0; i <= n; i++) {
      final (x0, y0) = pt(i);
      final (x1, y1) = pt(i + 1);
      i == 0 ? ctx.moveTo((x0 + x1) / 2, (y0 + y1) / 2) : ctx.quadraticCurveTo(x0, y0, (x0 + x1) / 2, (y0 + y1) / 2);
    }
    ctx.closePath();
  }

  final color = _tone(h);
  path(1);
  ctx.fillStyle = h.kind == 'void' ? '#1a0626' : tint(outline, color, 0.45).withValues(alpha: 0.85);
  ctx.fill();
  ctx.strokeStyle = outline;
  ctx.lineWidth = 4;
  ctx.lineJoin = 'round';
  ctx.stroke();
  path(0.8);
  ctx.fillStyle = withAlpha(color, h.kind == 'void' ? 0.35 : (h.kind == 'goo' ? 0.6 : 0.85));
  ctx.fill();
  path(h.kind == 'void' ? 0.6 : 0.5);
  ctx.fillStyle = switch (h.kind) {
    'lava' => 'rgba(255,190,70,0.9)',
    'void' => '#0a020f',
    'frost' => 'rgba(236,250,255,0.55)',
    _ => 'rgba(255,255,255,0.14)',
  };
  ctx.fill();
}

/// A puddle with an uneven edge, the same one from frame to frame.
void _pool(Ctx2D ctx, Hazard h, double t) {
  final k = math.min(1.0, h.life / 0.7);
  _drawPoolBody(ctx, h, t);
  if (h.kind == 'frost') return;
  for (var i = 0; i < 3; i++) {
    final b = (t * 0.8 + i * 0.37 + h.id * 0.13) % 1, a = i * 2.2 + h.id;
    ctx.fillStyle = withAlpha(h.kind == 'void' ? '#ff7ac0' : '#ffffff', 0.5 * (1 - b));
    circle(ctx, h.x + math.cos(a) * h.r * 0.45 * k, h.y + math.sin(a) * h.r * 0.4 * k - b * 6, 2 + b * 3.5);
    ctx.fill();
  }
}

/// A strip that is about to strike, then does (in its own frame, along +x).
void _lane(Ctx2D ctx, Hazard h, double t) {
  final color = _tone(h);
  ctx.save();
  ctx.translate(h.x, h.y);
  ctx.rotate(h.ang);
  if (h.warn > 0) {
    final p = 1 - h.warn / _orOne(h.maxWarn);
    ctx.fillStyle = withAlpha(color, 0.13);
    ctx.fillRect(0, -h.w / 2, h.len, h.w);
    ctx.fillStyle = withAlpha(color, 0.3);
    ctx.fillRect(0, -h.w / 2 * p, h.len, h.w * p);
    ctx.fillStyle = withAlpha('#ff4a3c', 0.6 + math.sin(t * 20) * 0.25);
    ctx.fillRect(0, -h.w / 2 - 1.2, h.len, 2.4);
    ctx.fillRect(0, h.w / 2 - 1.2, h.len, 2.4);
    ctx.restore();
    return;
  }
  // struck: out and gone within its short life
  final k = (h.life / 0.3).clamp(0.0, 1.0), w = h.w * (0.35 + 0.65 * k);
  void bolt(double width, Object c, double jag) {
    ctx.beginPath();
    final n = (h.len / 46).ceil();
    ctx.moveTo(0, 0);
    for (var i = 1; i < n; i++) {
      final x = i * h.len / n, off = (i.isEven ? 1 : -1) * jag * (0.6 + 0.4 * math.sin(i * 1.7 + h.id));
      ctx.lineTo(x, off - width / 2);
    }
    ctx.lineTo(h.len, 0);
    for (var i = n - 1; i > 0; i--) {
      final x = i * h.len / n, off = (i.isEven ? 1 : -1) * jag * (0.6 + 0.4 * math.sin(i * 1.7 + h.id));
      ctx.lineTo(x, off + width / 2);
    }
    ctx.closePath();
    ctx.fillStyle = c;
    ctx.fill();
  }

  switch (h.kind) {
    case 'graves':
      // a row of bony hands clawing upwards, whatever way the row runs
      final n = (h.len / 62).floor();
      for (var i = 0; i <= n; i++) {
        ctx.save();
        ctx.translate(i * 62.0 + 8, (i.isEven ? 6 : -6));
        ctx.rotate(-h.ang);
        final up = 12 + 26 * k;
        for (final (width, c) in const [(9.0, outline), (4.5, '#ddd3b8')]) {
          ctx.strokeStyle = c;
          ctx.lineWidth = width;
          ctx.lineCap = 'round';
          ctx.beginPath();
          ctx.moveTo(0, 14);
          ctx.lineTo(0, 14 - up * 0.6);
          for (final s in const [-1.0, -0.35, 0.35, 1.0]) {
            ctx.moveTo(0, 14 - up * 0.6);
            ctx.lineTo(s * 9, 14 - up);
            ctx.lineTo(s * 7, 8 - up);
          }
          ctx.stroke();
        }
        ctx.lineCap = 'butt';
        ctx.restore();
      }
    case 'strand':
      bolt(w * 0.5, outline, 1);
      bolt(w * 0.3, '#efeaf6', 1);
    case 'fissure':
      bolt(w, outline, w * 0.16);
      bolt(w * 0.62, '#e0551c', w * 0.16);
      bolt(w * 0.26, '#ffd27a', w * 0.16);
    default:
      bolt(w * 1.1, withAlpha('#ff2e88', 0.35), 0);
      bolt(w * 0.72, '#ff4fa0', 0);
      bolt(w * 0.2, '#ffd9ec', 0);
  }
  ctx.restore();
}

/// Where a boss is about to go: arrows running down its way.
void _path(Ctx2D ctx, Hazard h, double t) {
  final p = 1 - h.warn / _orOne(h.maxWarn);
  ctx.save();
  ctx.translate(h.x, h.y);
  ctx.rotate(h.ang);
  ctx.fillStyle = 'rgba(255,60,44,0.13)';
  ctx.fillRect(0, -h.w / 2, h.len, h.w);
  ctx.fillStyle = 'rgba(255,60,44,0.16)';
  ctx.fillRect(0, -h.w / 2, h.len * p, h.w);
  ctx.fillStyle = withAlpha('#ff5a44', 0.6 + 0.3 * p);
  ctx.beginPath();
  final s = h.w * 0.3;
  for (var x = (t * 260) % 90; x < h.len - s; x += 90) {
    ctx.moveTo(x, -s);
    ctx.lineTo(x + s * 0.5, -s);
    ctx.lineTo(x + s * 1.1, 0);
    ctx.lineTo(x + s * 0.5, s);
    ctx.lineTo(x, s);
    ctx.lineTo(x + s * 0.6, 0);
    ctx.closePath();
  }
  ctx.fill();
  ctx.restore();
}

/// Danger on the ground, beneath every figure.
void drawHazardGround(Ctx2D ctx, Hazard h, double t) {
  if (poolKinds.contains(h.kind)) return h.warn > 0 ? _target(ctx, h, t) : _pool(ctx, h, t);
  if (laneKinds.contains(h.kind)) return h.warn > 0 ? _lane(ctx, h, t) : null;
  switch (h.kind) {
    case 'path':
      if (h.warn > 0) _path(ctx, h, t);
    case 'slam' || 'glob' || 'boulder' || 'icicle':
      if (h.warn > 0) _target(ctx, h, t);
    case 'skyfall' || 'coin':
      _drawHazard(ctx, h, t);
  }
}

/// Danger in the air, above every figure.
void drawHazardAir(Ctx2D ctx, Hazard h, double t) {
  if (laneKinds.contains(h.kind)) return h.warn > 0 ? null : _lane(ctx, h, t);
  switch (h.kind) {
    case 'glob' || 'boulder' || 'icicle':
      _falling(ctx, h, t);
    case 'ring' || 'laser':
      _drawHazard(ctx, h, t);
  }
}

void _drawHazard(Ctx2D ctx, Hazard h, double t) {
  switch (h.kind) {
    case 'skyfall':
      if (h.warn <= 0) break;
      final p = 1 - h.warn / _orOne(h.maxWarn);
      ctx.fillStyle = 'rgba(255,110,30,0.14)';
      circle(ctx, h.x, h.y, h.r);
      ctx.fill();
      ctx.strokeStyle = withAlpha('#ff8c28', 0.6 + math.sin(t * 24) * 0.3);
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.fillStyle = 'rgba(255,110,30,0.28)';
      circle(ctx, h.x, h.y, h.r * p);
      ctx.fill();
      // the falling rock
      final my = h.y - (1 - p) * 650, mx = h.x + (1 - p) * 220;
      ctx.strokeStyle = 'rgba(255,170,80,0.55)';
      ctx.lineWidth = 14;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(mx, my);
      ctx.lineTo(mx + 55, my - 150);
      ctx.stroke();
      ctx.fillStyle = '#5a4030';
      circle(ctx, mx, my, 15);
      ctx.fill();
      ctx.strokeStyle = '#ffb347';
      ctx.lineWidth = 3;
      ctx.stroke();
    case 'coin':
      // a fake coin looks exactly like a real one until a player steps close
      final yy = h.y + math.sin(t * 4 + h.id) * 2;
      if (h.speed == 0) {
        drawCoin(ctx, h.x, yy, 7, t + h.id);
        break;
      }
      final p = 1 - h.warn / _orOne(h.maxWarn);
      ctx.fillStyle = 'rgba(255,60,40,0.14)';
      circle(ctx, h.x, h.y, h.r);
      ctx.fill();
      ctx.strokeStyle = withAlpha('#ff503c', 0.5 + math.sin(t * 30) * 0.4);
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.fillStyle = 'rgba(255,60,40,0.28)';
      circle(ctx, h.x, h.y, h.r * p);
      ctx.fill();
      drawCoin(ctx, h.x, yy, 7 + p * 4, t * 3, math.sin(t * 40) > 0 ? '#ff4d4d' : '#ffc83d');
    case 'ring':
      if (h.warn > 0) return;
      // an opening of half angle `len` lets you through
      for (final (w, c) in [(h.w * 2 + 5, 'rgba(11,9,16,0.7)'), (h.w * 2.0, 'rgba(255,90,60,0.9)'), (3.0, 'rgba(255,226,190,0.95)')]) {
        ctx.strokeStyle = c;
        ctx.lineWidth = w;
        ctx.beginPath();
        ctx.arc(h.x, h.y, h.r, h.ang + h.len, h.ang + tau - h.len);
        ctx.stroke();
      }
    case 'laser':
      final x2 = h.x + math.cos(h.ang) * h.len, y2 = h.y + math.sin(h.ang) * h.len;
      ctx.lineCap = 'round';
      if (h.warn > 0) {
        ctx.strokeStyle = withAlpha('#ff2e88', 0.25 + math.sin(t * 25) * 0.15);
        ctx.lineWidth = h.w;
        ctx.setLineDash([16, 12]);
        ctx.beginPath();
        ctx.moveTo(h.x, h.y);
        ctx.lineTo(x2, y2);
        ctx.stroke();
        ctx.setLineDash([]);
      } else {
        for (final (w, c) in [(h.w * 2.2, 'rgba(255,46,136,0.25)'), (h.w, 'rgba(255,90,170,0.85)'), (h.w * 0.35, '#ffffff')]) {
          ctx.strokeStyle = c;
          ctx.lineWidth = w;
          ctx.beginPath();
          ctx.moveTo(h.x, h.y);
          ctx.lineTo(x2, y2);
          ctx.stroke();
        }
      }
  }
}
