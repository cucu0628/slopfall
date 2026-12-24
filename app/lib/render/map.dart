// Draws the procedural map: caches the painted ground (with everything that
// lies below the characters) per chunk, and draws the tall parts of obstacles,
// flames, snow and the vignette every frame.

import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/painting.dart';

import 'package:nightfall_sim/nightfall_sim.dart';

import 'canvas2d.dart';
import 'map_ground.dart';
import 'map_props.dart';
import 'sprites.dart';

const int _chunk = 512;

/// Brighter biome colours for the minimap.
const Map<String, String> minimapRgb = {
  'meadow': '#2c4a38',
  'forest': '#1a3a30',
  'graveyard': '#3a3150',
  'ruins': '#444656',
};

/// GPU memory budget for cached ground chunks, in 512×512 (1×) chunks.
const int _cacheBudget = 48;

/// Bitmaps being made on the raster thread at once.
const int _maxRasterizing = 2;

/// Web splits each chunk into 2×4 parts so synchronous WebGL readbacks never
/// stall a frame. Native rasterizes asynchronously on the raster thread, so a
/// single bitmap per chunk avoids 8× ground draw calls (~63 -> ~12).
const int _across = kIsWeb ? 2 : 1;
const int _down = kIsWeb ? 4 : 1;
const int _partW = _chunk ~/ _across, _partH = _chunk ~/ _down;

int _chunkKey(int cx, int cy) => (cx + 32768) * 65536 + (cy + 32768);

/// One cached ground chunk: drawn from its vector recording right away and
/// replaced by bitmaps, part by part, as they get ready.
class _GroundTile {
  ui.Picture? picture;
  final List<Image2D?> parts = List.filled(_across * _down, null);
  final double res;
  bool disposed = false;
  int asked = 0, ready = 0; // parts
  _GroundTile(this.picture, this.res);

  void dispose() {
    disposed = true;
    picture?.dispose();
    picture = null;
    for (final p in parts) {
      p?.dispose();
    }
    parts.fillRange(0, parts.length, null);
  }
}

/// A tile being painted. [urgent]: it is in view already.
class _GroundJob {
  final int cx, cy;
  final bool urgent;
  final GroundPainter painter;
  late final Iterator<void> steps = painter.record().iterator;
  _GroundJob(int seed, this.cx, this.cy, bool winter, this.urgent) : painter = GroundPainter(seed, cx, cy, winter);
}

class WorldRenderer {
  _GroundJob? _job;
  bool _worked = false; // in the last frame
  bool winter = false;
  bool _cachedWinter = false;
  final OverheadSprites _overhead = OverheadSprites();
  final FlameBatch _flames = FlameBatch();

  // insertion order = LRU order
  final LinkedHashMap<int, _GroundTile> _ground = LinkedHashMap();
  int _seed = -1;
  double _res = 1; // pixels per world unit of the cached ground
  int _rasterizing = 0;
  Image2D? _vignetteImg;

  /// Benchmarks: time (µs) spent recording new chunks / starting rasterization.
  Map<String, int>? profile;
  Map<String, int>? profileWorst;
  final Stopwatch _sw = Stopwatch();

  /// GPU memory budget for cached ground chunks (in 512×512 1× chunks).
  int cacheBudget = _cacheBudget;

  void _recordPhase(String key, int us) {
    final p = profile;
    if (p == null) return;
    p[key] = (p[key] ?? 0) + us;
    final pw = profileWorst;
    if (pw != null && us > (pw[key] ?? 0)) pw[key] = us;
  }

  // -------------------------------------------------------------- ground

  /// Turns the next part of the tile's recording into a bitmap on the raster thread.
  void _rasterize(_GroundTile t) {
    final pic = t.picture;
    if (pic == null) return;
    final i = t.asked++;
    final w = (_partW * t.res).round(), h = (_partH * t.res).round();
    final all = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    final rec = ui.PictureRecorder();
    Canvas(rec, all)
      ..clipRect(all)
      ..scale(t.res)
      ..translate(-(i % _across * _partW).toDouble(), -(i ~/ _across * _partH).toDouble())
      ..drawPicture(pic);
    final scaled = rec.endRecording();
    _rasterizing++;
    scaled.toImage(w, h).then((img) {
      scaled.dispose();
      _rasterizing--;
      if (t.disposed) {
        img.dispose();
        return;
      }
      t.parts[i] = Image2D(img);
      if (++t.ready < t.parts.length) return;
      t.picture?.dispose();
      t.picture = null;
    }, onError: (Object _) {
      // stays a recording: slower, but it is there
      scaled.dispose();
      _rasterizing--;
    });
  }

  /// Works on the missing tile nearest to the middle of the view, those in
  /// view first: a few ms per frame, so walking never stutters.
  void _make(int seed, double res, int ax, int bx, int ay, int by, double minX, double minY, double maxX, double maxY, int maxCached, {bool hurry = false}) {
    // One bit of work, then a frame without any: at 144 Hz a frame has little
    // time to spare. What is in view already does not wait.
    if (!hurry && _worked && !(_job?.urgent ?? false)) {
      _worked = false;
      return;
    }
    _sw
      ..reset()
      ..start();
    final mx = (minX + maxX) / 2, my = (minY + maxY) / 2;
    while (true) {
      var job = _job;
      if (job == null || job.cx < ax || job.cx > bx || job.cy < ay || job.cy > by) {
        job = null;
        var best = double.infinity;
        for (var cx = ax; cx <= bx; cx++) {
          for (var cy = ay; cy <= by; cy++) {
            if (_ground.containsKey(_chunkKey(cx, cy))) continue;
            final seen = cx * _chunk < maxX && (cx + 1) * _chunk > minX && cy * _chunk < maxY && (cy + 1) * _chunk > minY;
            final d = hypot((cx + 0.5) * _chunk - mx, (cy + 0.5) * _chunk - my) + (seen ? 0 : 1e6);
            if (d >= best) continue;
            best = d;
            job = _GroundJob(seed, cx, cy, winter, seen);
          }
        }
        _job = job;
        if (job == null) break;
      }
      final budget = hurry ? 16000 : (job.urgent ? 9000 : 2000);
      _worked = true;
      var more = true;
      while (more && _sw.elapsedMicroseconds < budget) {
        more = job.steps.moveNext();
      }
      if (more) break;
      _job = null;
      _ground[_chunkKey(job.cx, job.cy)] = _GroundTile(job.painter.picture, res);
      while (_ground.length > maxCached) {
        _ground.remove(_ground.keys.first)?.dispose();
      }
    }
    _recordPhase('chunk record', _sw.elapsedMicroseconds);
    if (_worked && !hurry) return;
    // Rasterize visible chunks FIRST so on-screen tiles never linger as slow
    // vector recordings behind off-screen prefetched chunks (visible chunks sit
    // at the tail of the LRU map, not the head!).
    _sw.reset();
    final limit = hurry ? 16 : _maxRasterizing;
    bool rasterOne(_GroundTile t) {
      while (t.picture != null && t.asked < t.parts.length && _rasterizing < limit) {
        _rasterize(t);
        _worked = true;
        _recordPhase('chunk raster start', _sw.elapsedMicroseconds);
        if (!hurry || _sw.elapsedMicroseconds > 16000) return true;
      }
      return false;
    }

    for (var cx = (minX / _chunk).floor(); cx * _chunk < maxX; cx++) {
      for (var cy = (minY / _chunk).floor(); cy * _chunk < maxY; cy++) {
        final t = _ground[_chunkKey(cx, cy)];
        if (t != null && rasterOne(t)) return;
      }
    }
    // Then rasterize the most-recently-touched prefetched chunks.
    final values = _ground.values.toList(growable: false);
    for (var i = values.length - 1; i >= 0; i--) {
      if (rasterOne(values[i])) return;
    }
  }

  /// [pixelScale] is screen pixels per world unit (view scale × device pixel ratio).
  void drawGround(Ctx2D ctx, int seed, double minX, double minY, double maxX, double maxY, double pixelScale, [double maxRes = 2]) {
    _update(seed, minX, minY, maxX, maxY, pixelScale, maxRes);
    // Tiles are already close to screen resolution. Avoid per-tile mipmaps.
    ctx.imageSmoothingQuality = 'low';
    for (var cx = (minX / _chunk).floor(); cx * _chunk < maxX; cx++) {
      for (var cy = (minY / _chunk).floor(); cy * _chunk < maxY; cy++) {
        final key = _chunkKey(cx, cy);
        final t = _ground.remove(key);
        if (t != null) _ground[key] = t; // refresh LRU order
        if (t != null) {
          final pic = t.picture;
          if (pic != null && t.ready == 0) {
            ctx.canvas
              ..save()
              ..translate((cx * _chunk).toDouble(), (cy * _chunk).toDouble())
              ..drawPicture(pic)
              ..restore();
            continue;
          }
          for (var i = 0; i < t.parts.length; i++) {
            final x = cx * _chunk + i % _across * _partW, y = cy * _chunk + i ~/ _across * _partH;
            if (x > maxX || x + _partW < minX || y > maxY || y + _partH < minY) continue;
            final img = t.parts[i];
            if (img != null) {
              ctx.drawImage(img, x, y, _partW + 0.5, _partH + 0.5);
            } else if (pic != null) {
              ctx.canvas
                ..save()
                ..clipRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), _partW + 0.5, _partH + 0.5), doAntiAlias: false)
                ..translate((cx * _chunk).toDouble(), (cy * _chunk).toDouble())
                ..drawPicture(pic)
                ..restore();
            }
          }
        } else {
          ctx.fillStyle = (winter ? winterBiomes : nightBiomes)[biomeAt(seed, (cx + 0.5) * _chunk, (cy + 0.5) * _chunk)]!.base;
          ctx.fillRect(cx * _chunk, cy * _chunk, _chunk, _chunk);
        }
      }
    }
    ctx.imageSmoothingQuality = 'medium';
  }

  /// Paints the ground around the view, a slice per call. How much of it is
  /// there: 1 once all of it is.
  double prepare(int seed, double minX, double minY, double maxX, double maxY, double pixelScale, double maxRes) {
    final (ax, bx, ay, by) = _update(seed, minX, minY, maxX, maxY, pixelScale, maxRes, hurry: true);
    var have = 0;
    for (final t in _ground.values) {
      have += t.ready;
    }
    return math.min(1, have / ((bx - ax + 1) * (by - ay + 1) * _across * _down));
  }

  bool prepareOverhead() => _overhead.prepare(winter, _res);

  /// Makes the next bit of what is missing; the chunks it looks after.
  (int, int, int, int) _update(int seed, double minX, double minY, double maxX, double maxY, double pixelScale, double maxRes, {bool hurry = false}) {
    // cache the ground at (about) the resolution it is shown at, up to maxRes
    final res = (pixelScale * 2).ceil().clamp(2, (maxRes * 2).round()) / 2;
    if (seed == _seed && winter == _cachedWinter && res != _res) {
      // Avoid mid-run VRAM wipe storms: only discard old tiles when resolution
      // jumped significantly upward (e.g. window resized much larger).
      if (res > _res + 0.51) {
        _ground.removeWhere((_, t) {
          if (t.res < res) t.dispose();
          return t.disposed;
        });
      }
      _res = res;
    } else if (seed != _seed || winter != _cachedWinter) {
      _cachedWinter = winter;
      for (final t in _ground.values) {
        t.dispose();
      }
      _ground.clear();
      _job = null;
      _overhead.clear();
      _seed = seed;
      _res = res;
    }
    // what is about to come into view is made ahead of time
    const ahead = _chunk * 0.75;
    final ax = ((minX - ahead) / _chunk).floor(), bx = ((maxX + ahead) / _chunk).floor();
    final ay = ((minY - ahead) / _chunk).floor(), by = ((maxY + ahead) / _chunk).floor();
    final maxCached = math.max((bx - ax + 1) * (by - ay + 1) + 4, cacheBudget ~/ (res * res));
    _make(seed, res, ax, bx, ay, by, minX, minY, maxX, maxY, maxCached, hurry: hurry);
    return (ax, bx, ay, by);
  }

  // -------------------------------------------------------------- overhead

  /// Crowns, bare branches and pillar shafts, above the characters; they fade
  /// when the player walks behind them.
  void drawOverhead(Ctx2D ctx, int seed, double minX, double minY, double maxX, double maxY, double px, double py, double t, {bool sway = true}) {
    final front = <(Obstacle, String)>[];
    // sprites reach up to 4.6 radii above the foot
    for (var cx = ((minX - 40) / _chunk).floor(); cx * _chunk < maxX + 40; cx++) {
      for (var cy = (minY / _chunk).floor(); cy * _chunk < maxY + 60; cy++) {
        final chunk = getChunk(seed, cx, cy);
        for (final o in chunk.obstacles) {
          if (!hasOverhead(o) || o.x + o.r * 2.2 < minX || o.x - o.r * 2.2 > maxX || o.y + o.r < minY || o.y - o.r * 4.6 > maxY) continue;
          front.add((o, chunk.biome));
        }
      }
    }
    front.sort((a, b) => a.$1.y.compareTo(b.$1.y));
    for (final (o, biome) in front) {
      final tall = o.kind != 'pillar', dy = o.y - py;
      final behind = (px - o.x).abs() < o.r * (tall ? 1.6 : 1.2) && dy > 0 && dy < o.r * (tall ? 3.4 : 3);
      _overhead.add(o, biome, winter, _res, sway && tall ? math.sin(t * 0.8 + o.v * 10) * 0.018 : 0, behind ? 0.4 : 1.0);
    }
    _overhead.flush(ctx);
  }

  // -------------------------------------------------------------- lights

  void _forVisibleDecor(int seed, double minX, double minY, double maxX, double maxY, void Function(Decor d) fn) {
    for (var cx = (minX / _chunk).floor(); cx * _chunk < maxX; cx++) {
      for (var cy = (minY / _chunk).floor(); cy * _chunk < maxY; cy++) {
        for (final d in getChunk(seed, cx, cy).decor) {
          if (d.kind == 'torch' || d.kind == 'candles') fn(d);
        }
      }
    }
  }

  /// Flames of torches and candles (their bodies are part of the ground).
  void drawFlameLayer(Ctx2D ctx, int seed, double minX, double minY, double maxX, double maxY, double t) {
    _forVisibleDecor(seed, minX, minY, maxX, maxY, (d) => _flames.add(d, t));
    _flames.flush(ctx);
  }

  /// Additive light glows.
  void addLightGlows(GlowBatch glows, int seed, double minX, double minY, double maxX, double maxY, double t) {
    _forVisibleDecor(seed, minX, minY, maxX, maxY, (d) {
      final flick = 0.85 + math.sin(t * 11 + d.v * 40) * 0.08 + math.sin(t * 5.1 + d.v * 9) * 0.07;
      if (d.kind == 'torch') {
        glows.add('#ff9a3d', d.x, d.y - 24, 120 * flick, 0.3);
      } else {
        glows.add('#ffcf6b', d.x, d.y - 8, 50 * flick, 0.28);
      }
    });
  }

  final _flakes = Float32List(128);
  final _snowPaint = Paint()
    ..color = const Color(0x99e2f6ff)
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2.2;

  // One draw call behind the action, with no simulation particles.
  void drawSnow(Ctx2D ctx, double w, double h, double t) {
    for (var i = 0; i < _flakes.length; i += 2) {
      _flakes[i] = (i * 193.7 + t * 11 + 12 * math.sin(t + i)) % w;
      _flakes[i + 1] = (i * 317.3 + t * (26 + i % 23)) % h;
    }
    ctx.canvas.drawRawPoints(ui.PointMode.points, _flakes, _snowPaint);
  }

  /// Night vignette in screen space (pre-baked tiny texture stretched smoothly).
  void drawVignette(Ctx2D ctx, double w, double h) {
    final img = _vignetteImg ??= offscreen(64, 64, (g) {
      final grad = g.createRadialGradient(32, 32, 22, 32, 32, 46);
      grad.addColorStop(0, 'rgba(3,4,12,0)');
      grad.addColorStop(1, 'rgba(3,4,12,0.62)');
      g.fillStyle = grad;
      g.fillRect(0, 0, 64, 64);
    });
    ctx.imageSmoothingQuality = 'low';
    ctx.drawImage(img, 0, 0, w, h);
    ctx.imageSmoothingQuality = 'medium';
  }

  void dispose() {
    for (final t in _ground.values) {
      t.dispose();
    }
    _ground.clear();
    _overhead.clear();
    _flames.clear();
    _vignetteImg?.dispose();
    _vignetteImg = null;
  }
}
