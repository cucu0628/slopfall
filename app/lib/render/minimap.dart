import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:nightfall_sim/nightfall_sim.dart';

import 'canvas2d.dart';
import 'heroes/shared.dart' show outline;
import 'hud_ink.dart';
import 'map.dart';
import 'map_ground.dart';
import 'sprites.dart';

const double _range = 1500; // world units from the player to the minimap edge
const double _sample = 48; // world units per terrain sample
const double _margin = 400; // terrain is rendered a bit larger so it can scroll before a refresh

final Map<String, List<int>> _rgb = {
  for (final e in minimapRgb.entries)
    e.key: [
      (int.parse(e.value.substring(1), radix: 16) >> 16) & 255,
      (int.parse(e.value.substring(1), radix: 16) >> 8) & 255,
      int.parse(e.value.substring(1), radix: 16) & 255,
    ],
};

/// Top-right minimap: terrain, obstacles, enemies, bosses, pickups and players.
///
/// The terrain (thousands of biome samples) is re-sampled a slice per frame
/// while the old one is still shown. A colour mesh and the obstacles then become
/// one small image: thousands of triangles and hundreds of squares are nothing
/// to send to the graphics card in every frame.
class Minimap {
  bool _winter = false;
  set winter(bool value) {
    if (_winter == value) return;
    _winter = value;
    _job = null;
    _mesh?.dispose();
    _mesh = null;
    _ground?.dispose();
    _ground = null;
    _groundDirty = true;
  }

  final SquareBatch _dots = SquareBatch();
  static const _dot = 0xd9ff505a;
  static const _cut = 9.0; // of the corners
  ui.Vertices? _mesh;
  Image2D? _ground;
  bool _groundDirty = true;
  bool _groundBaking = false;
  bool _disposed = false;
  double _groundTx = double.nan, _groundTy = double.nan;
  final Paint _groundPaint = Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.low;
  double _groundK = 0; // its pixels per world unit
  double _tx = double.nan;
  double _ty = double.nan;
  int _seed = -1;
  _Sampling? _job;

  static const double _half = _range + _margin;
  static final int _n = ((_half * 2) / _sample).ceil();

  bool _needsRefresh(int seed, Player me) =>
      _mesh == null || seed != _seed || !((me.x - _tx).abs() <= _margin * 0.5) || !((me.y - _ty).abs() <= _margin * 0.5);

  void _advance(int budget) {
    final j = _job!;
    final n = _n;
    while (budget-- > 0 && j.next < n * n) {
      final i = j.next % n, k = j.next ~/ n;
      final rgb = (_winter ? winterBiomeRgb : _rgb)[biomeAt(j.seed, j.cx - _half + (i + 0.5) * _sample, j.cy - _half + (k + 0.5) * _sample)]!;
      j.colors[j.next] = (0xe6 << 24) | (rgb[0] << 16) | (rgb[1] << 8) | rgb[2]; // 90 % opaque
      j.next++;
    }
    if (j.next < n * n) return;
    // the obstacles come next: have their chunks laid out, a few at a time
    final c0x = ((j.cx - _half) / chunkSize).floor(), c0y = ((j.cy - _half) / chunkSize).floor();
    final w = ((j.cx + _half) / chunkSize).floor() - c0x + 1, h = ((j.cy + _half) / chunkSize).floor() - c0y + 1;
    for (var i = 0; i < 4 && j.chunks < w * h; i++, j.chunks++) {
      getChunk(j.seed, c0x + j.chunks % w, c0y + j.chunks ~/ w);
    }
    if (j.chunks < w * h) return;
    // done: a mesh around the sampled centre, in world units relative to it
    final pos = Float32List(n * n * 2);
    for (var k = 0; k < n; k++) {
      for (var i = 0; i < n; i++) {
        final v = k * n + i;
        pos[v * 2] = -_half + (i + 0.5) * _sample;
        pos[v * 2 + 1] = -_half + (k + 0.5) * _sample;
      }
    }
    final idx = Uint16List((n - 1) * (n - 1) * 6);
    var q = 0;
    for (var k = 0; k < n - 1; k++) {
      for (var i = 0; i < n - 1; i++) {
        final a = k * n + i, b = a + 1, c = a + n, d = c + 1;
        idx.setAll(q, [a, b, c, b, d, c]);
        q += 6;
      }
    }
    _mesh?.dispose();
    _mesh = ui.Vertices.raw(VertexMode.triangles, pos, colors: j.colors, indices: idx);
    _tx = j.cx;
    _ty = j.cy;
    _seed = j.seed;
    // Keep the previous _ground visible while the replacement bakes asynchronously.
    _groundDirty = true;
    _job = null;
  }

  void _bakeGroundAsync(double k, double res) {
    if (_groundBaking || _mesh == null) return;
    final px = (_half * 2 * res).ceil();
    final rec = ui.PictureRecorder();
    _paintGround(Canvas(rec, Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble())), k, res);
    final pic = rec.endRecording();
    final tx = _tx, ty = _ty;
    _groundBaking = true;
    _groundDirty = false;
    pic.toImage(px, px).then((img) {
      pic.dispose();
      _groundBaking = false;
      if (_disposed) {
        img.dispose();
        return;
      }
      _ground?.dispose();
      _ground = Image2D(img);
      _groundTx = tx;
      _groundTy = ty;
      _groundK = res;
    }, onError: (Object _) {
      pic.dispose();
      _groundBaking = false;
    });
  }

  /// The mesh and, as small squares (at least 1 minimap pixel), the obstacles
  /// around the sampled centre. [k] is minimap pixels per world unit.
  void _paintGround(Canvas c, double k, double res) {
    c
      ..scale(res)
      ..translate(_half, _half)
      ..drawVertices(_mesh!, BlendMode.dst, Paint());
    final paint = Paint()..color = const Color.fromRGBO(150, 155, 175, 0.55);
    final c0x = ((_tx - _half) / chunkSize).floor(), c1x = ((_tx + _half) / chunkSize).floor();
    final c0y = ((_ty - _half) / chunkSize).floor(), c1y = ((_ty + _half) / chunkSize).floor();
    for (var gx = c0x; gx <= c1x; gx++) {
      for (var gy = c0y; gy <= c1y; gy++) {
        for (final o in getChunk(_seed, gx, gy).obstacles) {
          final r = math.max(1 / k, o.r);
          c.drawRect(Rect.fromLTWH(o.x - _tx - r, o.y - _ty - r, r * 2, r * 2), paint);
        }
      }
    }
  }

  void draw(Ctx2D ctx, GameState s, Player me, double x, double y, double size, double t, double dpr) {
    final seed = s.mapSeed;
    if (_job == null && _needsRefresh(seed, me)) _job = _Sampling(seed, me.x, me.y, Int32List(_n * _n));
    if (_job != null) _advance(_mesh == null || _job!.seed != _seed ? 600 : 250);
    final k = size / (_range * 2); // world -> minimap pixels
    final cx = x + size / 2, cy = y + size / 2;
    (double, double) map(double wx, double wy) => (cx + (wx - me.x) * k, cy + (wy - me.y) * k);

    ctx.save();
    // No clip: the ground is painted in the map's shape and what lies outside
    // is left out. Every single thing drawn under a clip costs more.
    bool inside(double px, double py) {
      final dx = (px - cx).abs(), dy = (py - cy).abs(), h = size / 2;
      return dx < h && dy < h && dx + dy < size - _cut;
    }

    // terrain and obstacles
    if (_mesh != null) {
      final res = k * dpr * 1.5;
      if (res != _groundK) _groundDirty = true;
      if (_ground == null) {
        // First draw (and snapshot tests): bake once synchronously so terrain is never blank.
        final px = (_half * 2 * res).ceil();
        _ground = offscreen(px, px, (g) => _paintGround(g.canvas, k, res));
        _groundTx = _tx;
        _groundTy = _ty;
        _groundK = res;
        _groundDirty = false;
      } else if (_groundDirty) {
        // Subsequent refreshes bake asynchronously so moving never stalls a frame.
        _bakeGroundAsync(k, res);
      }
      final img = _ground!;
      final gRes = _groundK;
      final left = cx + (_groundTx - _half - me.x) * k, top = cy + (_groundTy - _half - me.y) * k;
      // narrower at the top and the bottom: the frame's ink covers the steps in the corners
      const step = _cut / 2;
      for (final (inset, y0, y1) in [(step, 0.0, step), (0.0, step, size - step), (step, size - step, size)]) {
        final to = Rect.fromLTRB(x + inset, y + y0, x + size - inset, y + y1);
        final from = Rect.fromLTRB((to.left - left) * gRes / k, (to.top - top) * gRes / k, (to.right - left) * gRes / k, (to.bottom - top) * gRes / k);
        ctx.canvas.drawImageRect(img.image, from, to, _groundPaint);
      }
    }

    // view rectangle hint
    ctx.strokeStyle = 'rgba(255,255,255,0.12)';
    ctx.lineWidth = 1;
    ctx.strokeRect(cx - 700 * k, cy - 400 * k, 1400 * k, 800 * k);

    // Defer chests until after the enemy dots without scanning all XP twice.
    List<Pickup>? chests;
    for (final p in s.pickups) {
      if (p.kind == 'xp' || p.kind == 'coin' || p.dead) continue;
      if (p.kind == 'chest') {
        if ((p.x - me.x).abs() <= _range && (p.y - me.y).abs() <= _range) (chests ??= []).add(p);
        continue;
      }
      final (px, py) = map(p.x, p.y);
      if (!inside(px, py)) continue;
      ctx.fillStyle = p.kind == 'relic'
          ? '#ffd166'
          : p.kind == 'heal'
              ? '#ff4d6d'
              : p.kind == 'magnet'
                  ? '#5d9bff'
                  : '#ffb347';
      final r = p.kind == 'relic' ? 3.5 : 2.5;
      ctx.fillRect(px - r, py - r, r * 2, r * 2);
    }

    // Single pass over enemies: batch regular dots, collect elites and bosses.
    List<(double, double)>? elites;
    List<(double, double)>? bosses;
    for (final e in s.enemies) {
      if (e.boss) {
        (bosses ??= []).add((e.x, e.y));
        continue;
      }
      final ex = cx + (e.x - me.x) * k, ey = cy + (e.y - me.y) * k;
      if (!inside(ex, ey)) continue;
      if (e.elite) {
        (elites ??= []).add((ex, ey));
      } else {
        _dots.add(_dot, ex, ey, 2.4);
      }
    }
    _dots.flush(ctx.canvas, blend: BlendMode.srcOver);
    if (elites != null) {
      ctx.fillStyle = '#ffd166';
      for (final (ex, ey) in elites) {
        ctx.fillRect(ex - 2.5, ey - 2.5, 5, 5);
      }
    }
    if (chests != null) {
      for (final p in chests) {
        final (px, py) = map(p.x, p.y);
        // Keep the lid and lock inside the cut corners at the edge of the map.
        final inset = math.min(size / 2, p.big ? 15.0 : 14.0);
        _chest(ctx, px.clamp(x + inset, x + size - inset), py.clamp(y + inset, y + size - inset), p.big, chestTiers[p.tier].color);
      }
    }
    if (bosses != null) {
      for (final (bx, by) in bosses) {
        var (ex, ey) = map(bx, by);
        ex = math.max(x + 6, math.min(x + size - 6, ex));
        ey = math.max(y + 6, math.min(y + size - 6, ey));
        _skull(ctx, ex, ey, 6 + math.sin(t * 6) * 0.7);
      }
    }

    // players (local one is an arrow in the centre)
    for (final p in s.players) {
      if (p.dead || identical(p, me)) continue;
      final (px, py) = map(p.x, p.y);
      if (!inside(px, py)) continue;
      ctx.fillStyle = '#7ae7ff';
      ctx.beginPath();
      ctx.arc(px, py, 3.5, 0, math.pi * 2);
      ctx.fill();
    }
    final a = math.atan2(me.fy, me.fx);
    ctx.translate(cx, cy);
    ctx.rotate(a);
    ctx.fillStyle = '#f0e6d4';
    ctx.beginPath();
    ctx.moveTo(8, 0);
    ctx.lineTo(-5, -4.5);
    ctx.lineTo(-2.5, 0);
    ctx.lineTo(-5, 4.5);
    ctx.closePath();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 3;
    ctx.lineJoin = 'round';
    ctx.stroke();
    ctx.fill();
    ctx.restore();
  }

  static void drawFrame(Ctx2D ctx, double x, double y, double size) {
    // forged like the other frames: iron between two lines of ink
    for (final (color, width) in const [(outline, 9.0), (iron, 4.6)]) {
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.lineJoin = 'round';
      _chamfer(ctx, x, y, size, _cut);
      ctx.stroke();
    }
    ctx.strokeStyle = ironLit;
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(x - 1.4, y + size * 0.6);
    ctx.lineTo(x - 1.4, y + 8.4);
    ctx.lineTo(x + 8.4, y - 1.4);
    ctx.lineTo(x + size * 0.7, y - 1.4);
    ctx.stroke();
  }

  /// A boss: a blood-red skull, the only one on the map.
  static void _skull(Ctx2D ctx, double x, double y, double r) {
    ctx.beginPath();
    ctx.arc(x, y - r * 0.15, r, math.pi * 0.86, math.pi * 2.14);
    ctx.lineTo(x + r * 0.5, y + r * 0.95);
    ctx.lineTo(x - r * 0.5, y + r * 0.95);
    ctx.closePath();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 3.4;
    ctx.lineJoin = 'round';
    ctx.stroke();
    ctx.fillStyle = '#e8412f';
    ctx.fill();
    ctx.fillStyle = outline;
    for (final d in const [-1.0, 1.0]) {
      ctx.beginPath();
      ctx.arc(x + d * r * 0.4, y, r * 0.27, 0, math.pi * 2);
      ctx.fill();
    }
  }

  /// A bright lid in the tier's colour, a dark seam and a brass lock read
  /// even at phone resolution.
  static void _chest(Ctx2D ctx, double x, double y, bool big, String color) {
    final w = big ? 8.0 : 7.0;
    final h = big ? 6.0 : 5.0;
    ctx.save();
    ctx.translate(x.roundToDouble(), y.roundToDouble());
    glow(ctx, color, 0, 0, w + 9, 0.65);
    ctx.globalAlpha = 1;
    ctx.fillStyle = '#160d09';
    ctx.fillRect(-w - 1, -h + 1, 2 * w + 2, 2 * h);
    ctx.fillRect(-w + 1, -h - 1, 2 * w - 2, 3);
    ctx.fillStyle = color;
    ctx.fillRect(-w, -h + 2, 2 * w, h - 2);
    ctx.fillRect(-w, 1, 2 * w, h - 1);
    ctx.fillStyle = '#fff4af';
    ctx.fillRect(-w + 2, -h, 2 * w - 4, 2);
    ctx.fillStyle = '#6e3215';
    ctx.fillRect(-w + 2, 1, 2 * w - 4, h - 2);
    ctx.fillStyle = '#160d09';
    ctx.fillRect(-3, -2, 6, 6);
    ctx.fillStyle = '#fff4af';
    ctx.fillRect(-2, -1, 4, 4);
    ctx.restore();
  }

  /// A square path with its corners cut by [c].
  static void _chamfer(Ctx2D ctx, double x, double y, double size, double c) {
    ctx.beginPath();
    ctx.moveTo(x + c, y);
    ctx.lineTo(x + size - c, y);
    ctx.lineTo(x + size, y + c);
    ctx.lineTo(x + size, y + size - c);
    ctx.lineTo(x + size - c, y + size);
    ctx.lineTo(x + c, y + size);
    ctx.lineTo(x, y + size - c);
    ctx.lineTo(x, y + c);
    ctx.closePath();
  }

  void dispose() {
    _disposed = true;
    _mesh?.dispose();
    _ground?.dispose();
    _dots.clear();
  }
}

/// A terrain re-sample in progress.
class _Sampling {
  final int seed;
  final double cx, cy;
  final Int32List colors;
  int next = 0, chunks = 0;
  _Sampling(this.seed, this.cx, this.cy, this.colors);
}
