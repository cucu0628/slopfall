// Draws the ground of one map chunk: biome colours, hard-edged patches of
// lighter and darker soil, the road, paving, plants, bones and light pools.
// Recorded once per chunk and cached as a bitmap, so detail is free per frame.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:nightfall_sim/nightfall_sim.dart';

import 'canvas2d.dart';
import 'heroes/shared.dart' show outline, tau;
import 'map_props.dart';
import 'sprites.dart' show rgba;

const double chunkD = 512;
const int _step = 16; // biome, patch and road samples
// One cell beyond the chunk on every side: shapes run past its edge and are cut
// off by the clip, instead of ending on it with a soft, visible seam.
const int _n = 512 ~/ _step + 3;

double _pos(int i) => (i - 1) * _step * 1.0;
int _sample(double x, double y) => ((y / _step).round() + 1) * _n + (x / _step).round() + 1;

class BiomePalette {
  final String base, blade, tip;
  const BiomePalette(this.base, this.blade, this.tip);
}

const Map<String, BiomePalette> nightBiomes = {
  'meadow': BiomePalette('#1c2f25', '#2f5138', '#4b7a4c'),
  'forest': BiomePalette('#12251f', '#1f4236', '#34614c'),
  'graveyard': BiomePalette('#241f33', '#3d3552', '#5a4f73'),
  'ruins': BiomePalette('#272833', '#3d4150', '#5a5f70'),
};

const Map<String, BiomePalette> winterBiomes = {
  'meadow': BiomePalette('#54738d', '#38566f', '#a9c9de'),
  'forest': BiomePalette('#345669', '#213f52', '#8fb7c9'),
  'graveyard': BiomePalette('#4d4f73', '#343757', '#a9aed2'),
  'ruins': BiomePalette('#4a607c', '#33475f', '#9db8d4'),
};

List<int> hexRgb(String h) {
  final n = int.parse(h.substring(1), radix: 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

final Map<String, List<int>> winterBiomeRgb = {for (final e in winterBiomes.entries) e.key: hexRgb(e.value.base)};

double _noise(int seed, double x, double y, int salt) {
  final x0 = x.floor(), y0 = y.floor();
  final fx = x - x0, fy = y - y0;
  final sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  double v(int ix, int iy) => hash(seed, ix, iy, salt) / 2147483648 - 1;
  final a = v(x0, y0), b = v(x0 + 1, y0), c = v(x0, y0 + 1), d = v(x0 + 1, y0 + 1);
  return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy;
}

/// Outlines where the sampled [f] is above [level] (marching squares). The
/// samples on a chunk edge are shared with the neighbour, so shapes run on
/// across chunks without a seam.
({Path area, List<(Offset, Offset)> edge}) _contour(Float64List f, double level) {
  final area = Path();
  final edge = <(Offset, Offset)>[];
  for (var j = 0; j < _n - 1; j++) {
    var run = -1;
    void flush(int end) {
      if (run >= 0) area.addRect(Rect.fromLTRB(_pos(run), _pos(j), _pos(end), _pos(j + 1)));
      run = -1;
    }

    for (var i = 0; i < _n - 1; i++) {
      final k = j * _n + i;
      final v0 = f[k] - level, v1 = f[k + 1] - level, v2 = f[k + _n + 1] - level, v3 = f[k + _n] - level;
      final inside = (v0 > 0 ? 1 : 0) + (v1 > 0 ? 1 : 0) + (v2 > 0 ? 1 : 0) + (v3 > 0 ? 1 : 0);
      if (inside == 4) {
        if (run < 0) run = i;
        continue;
      }
      flush(i);
      if (inside == 0) continue;
      final v = [v0, v1, v2, v3];
      final corner = [Offset(_pos(i), _pos(j)), Offset(_pos(i + 1), _pos(j)), Offset(_pos(i + 1), _pos(j + 1)), Offset(_pos(i), _pos(j + 1))];
      final pts = <(Offset, bool)>[];
      for (var c = 0; c < 4; c++) {
        final d = (c + 1) % 4;
        if (v[c] > 0) pts.add((corner[c], false));
        if ((v[c] > 0) != (v[d] > 0)) pts.add((Offset.lerp(corner[c], corner[d], v[c] / (v[c] - v[d]))!, true));
      }
      area.addPolygon([for (final p in pts) p.$1], true);
      for (var c = 0; c < pts.length; c++) {
        final a = pts[c], b = pts[(c + 1) % pts.length];
        if (a.$2 && b.$2) edge.add((a.$1, b.$1));
      }
    }
    flush(_n - 1);
  }
  return (area: area, edge: edge);
}

class GroundPainter {
  final int seed, cx, cy;
  final bool winter;
  late final Ctx2D g;
  late final Chunk chunk = getChunk(seed, cx, cy);
  late final double ox = cx * chunkD, oy = cy * chunkD;
  late final Map<String, BiomePalette> _pals = winter ? winterBiomes : nightBiomes;
  final List<String> _biomes = [];
  final Float64List _road = Float64List(_n * _n);

  GroundPainter(this.seed, this.cx, this.cy, this.winter);

  /// The chunk's ground, recorded in chunk-local world units (0..512). Done
  /// bit by bit: every step is a small part of the work, the last one leaves
  /// the [picture].
  Iterable<void> record() sync* {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, chunkD, chunkD));
    // half a unit of overlap with the neighbours, no anti-aliased edge: no seams
    canvas.clipRect(const Rect.fromLTWH(-0.5, -0.5, chunkD + 1, chunkD + 1), doAntiAlias: false);
    g = Ctx2D(canvas);
    yield* _baseColours(canvas);
    yield* _patches(canvas);
    yield* _drawRoad(canvas);
    // paving lies under everything else
    for (final d in chunk.decor) {
      if (d.kind == 'tiles') _at(d.x, d.y, () => d.s >= 150 ? _courtyard(d) : _flagstones(d));
    }
    yield null;
    _lightPools();
    yield null;
    yield* _scatter();
    var n = 0;
    for (final d in chunk.decor) {
      if (d.kind != 'tiles') _at(d.x, d.y, () => _decor(d));
      if (++n % 12 == 0) yield null;
    }
    // back to front, so walls and stones overlap the right way
    final obstacles = [...chunk.obstacles]..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : (isLowWall(a) ? 1 : 0) - (isLowWall(b) ? 1 : 0));
    for (final o in obstacles) {
      _at(o.x, o.y, () => drawObstacleShadow(g, o));
    }
    // wall pieces overlap: ink them first, so only the whole wall is outlined
    for (final o in obstacles) {
      if (o.kind == 'wall') _at(o.x, o.y, () => drawWallOutline(g, o));
    }
    for (final o in obstacles) {
      _at(o.x, o.y, () => drawObstacleBase(g, o, chunk.biome, winter));
      yield null;
    }
    g.dispose();
    picture = rec.endRecording();
  }

  ui.Picture? picture;

  void _at(double x, double y, void Function() fn) {
    g.save();
    g.translate(x - ox, y - oy);
    fn();
    g.restore();
  }

  /// Biome colours as flat areas with a cut edge. The biome is sampled a bit
  /// beyond the chunk and smoothed, which rounds the borders the same way on
  /// both sides of a chunk edge.
  Iterable<void> _baseColours(Canvas canvas) sync* {
    const pad = 2, m = _n + pad * 2;
    // Sampling is the slow part: take every other point, and look closer only
    // where those disagree.
    final at = List.filled(m * m, '');
    String look(int i, int j) => biomeAt(seed, ox + _pos(i - pad), oy + _pos(j - pad));
    for (var j = 0; j < m; j += 2) {
      for (var i = 0; i < m; i += 2) {
        at[j * m + i] = look(i, j);
      }
      if (j % 8 == 6) yield null;
    }
    yield null;
    for (var j = 0; j < m; j++) {
      for (var i = 0; i < m; i++) {
        if (i.isEven && j.isEven) continue;
        final l = i - i % 2, r = i + i % 2, t = j - j % 2, b = j + j % 2, one = at[t * m + l];
        final same = at[t * m + r] == one && at[b * m + l] == one && at[b * m + r] == one;
        at[j * m + i] = same ? one : look(i, j);
      }
      if (j % 8 == 7) yield null;
    }
    for (var j = 0; j < _n; j++) {
      _biomes.addAll(at.getRange((j + pad) * m + pad, (j + pad) * m + pad + _n));
    }
    final present = {...at};
    canvas.drawColor(cssColor(_pals[chunk.biome]!.base), BlendMode.src);
    if (present.length == 1) return;
    final share = {
      for (final b in present)
        b: Float64List.fromList([
          for (var j = 0; j < _n; j++)
            for (var i = 0; i < _n; i++)
              () {
                var sum = 0;
                for (var y = j; y <= j + pad * 2; y++) {
                  for (var x = i; x <= i + pad * 2; x++) {
                    if (at[y * m + x] == b) sum++;
                  }
                }
                return sum / 25;
              }(),
        ]),
    };
    yield null;
    // each area is where its biome beats all others, in a fixed order so
    // neighbouring chunks agree
    for (final b in biomes.where(present.contains)) {
      final f = Float64List(_n * _n);
      for (var k = 0; k < f.length; k++) {
        var other = 0.0;
        for (final o in present) {
          if (o != b) other = math.max(other, share[o]![k]);
        }
        f[k] = share[b]![k] - other;
      }
      final c = _contour(f, -0.001);
      canvas.drawPath(c.area, Paint()..color = cssColor(_pals[b]!.base));
      _strokes(c.edge, rgba(winter ? '#14284a' : outline, 0.22), 2.2, 0.7, rngFrom(hash(seed, cx, cy, 45)));
      yield null;
    }
  }

  /// Contour lines with pieces left out, like a pen lifted now and then.
  void _strokes(List<(Offset, Offset)> edge, Object color, double w, double keep, double Function() r) {
    g.strokeStyle = color;
    g.lineWidth = w;
    g.lineCap = 'round';
    g.beginPath();
    for (final (a, b) in edge) {
      if (r() > keep) continue;
      g.moveTo(a.dx, a.dy);
      g.lineTo(b.dx, b.dy);
    }
    g.stroke();
    g.lineCap = 'butt';
  }

  String _biomeNear(double x, double y) => _biomes[_sample(x, y)];

  Iterable<void> _patches(Canvas canvas) sync* {
    final f = Float64List(_n * _n);
    for (var j = 0; j < _n; j++) {
      for (var i = 0; i < _n; i++) {
        final x = ox + _pos(i), y = oy + _pos(j);
        f[j * _n + i] = _noise(seed, x / 170, y / 130, 31) + _noise(seed, x / 52, y / 44, 32) * 0.36;
      }
      if (j % 9 == 8) yield null;
    }
    yield null;
    final light = winter ? '#e6f3ff' : '#b9d0c4', dark = winter ? '#14284a' : '#05040f';
    for (final (level, a) in winter ? [(0.22, 0.13), (0.55, 0.2)] : [(0.3, 0.045), (0.62, 0.05)]) {
      canvas.drawPath(_contour(f, level).area, Paint()..color = rgba(light, a));
      yield null;
    }
    final neg = Float64List.fromList([for (final v in f) -v]);
    for (final (level, a) in winter ? [(0.3, 0.13), (0.62, 0.13)] : [(0.26, 0.2), (0.6, 0.22)]) {
      canvas.drawPath(_contour(neg, level).area, Paint()..color = rgba(dark, a));
      yield null;
    }
  }

  /// An old road that winds through every biome and past the spawn. It is a
  /// level line of a noise field, so each chunk can draw its piece alone.
  Iterable<void> _drawRoad(Canvas canvas) sync* {
    final origin = _noise(seed, 0.37, 0.61, 41);
    double n(double x, double y) => _noise(seed, x / 980 + 0.37, y / 980 + 0.61, 41) - origin + _noise(seed, x / 210, y / 210, 42) * 0.05;
    final near0 = _noise(seed, 0, 0, 42) * 0.05;
    var any = false;
    for (var j = 0; j < _n; j++) {
      for (var i = 0; i < _n; i++) {
        final x = ox + _pos(i), y = oy + _pos(j);
        final v = n(x, y) - near0;
        // too far off for even the steepest slope to bring the road here
        if (v.abs() > 0.17) {
          _road[j * _n + i] = 34 - v.abs() / 0.0038;
          continue;
        }
        // dividing by the slope turns the noise value into a rough distance
        final slope = hypot((n(x + 8, y) - near0 - v) / 8, (n(x, y + 8) - near0 - v) / 8);
        var f = 34 + _noise(seed, x / 38, y / 38, 43) * 9 - v.abs() / math.max(slope, 0.0004);
        for (final o in chunk.obstacles) {
          // it gives way to whatever stands on it; never felt at a chunk edge
          final d = hypot(o.x - x, o.y - y) - o.r;
          if (d < 19) f = math.min(f, d - 10);
        }
        _road[j * _n + i] = f;
        any = any || f > 0;
      }
      if (j % 6 == 5) yield null;
    }
    if (!any) return;
    yield null;
    final road = _contour(_road, 0);
    canvas.drawPath(road.area, Paint()..color = cssColor(winter ? 'rgba(38,52,78,0.42)' : 'rgba(92,72,66,0.36)'));
    canvas.drawPath(_contour(_road, 15).area, Paint()..color = cssColor(winter ? 'rgba(196,218,238,0.13)' : 'rgba(150,122,104,0.12)'));
    final r = rngFrom(hash(seed, cx, cy, 44));
    _strokes(road.edge, winter ? 'rgba(16,26,48,0.5)' : 'rgba(6,4,12,0.62)', 2.4, 0.86, r);
    // two worn cart ruts
    _strokes(_contour(_road, 20).edge, winter ? 'rgba(22,34,58,0.34)' : 'rgba(8,5,12,0.4)', 2, 0.6, r);
  }

  double _roadAt(double x, double y) => _road[_sample(x, y)];

  /// Firelight on the ground in hard steps. Pools reach into neighbouring
  /// chunks, so the lights around this one are drawn too.
  void _lightPools() {
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        for (final d in getChunk(seed, cx + dx, cy + dy).decor) {
          final torch = d.kind == 'torch';
          if (!torch && d.kind != 'candles') continue;
          final x = d.x - ox, y = d.y - oy, reach = torch ? 118.0 : 46.0;
          if (x < -reach || y < -reach || x > chunkD + reach || y > chunkD + reach) continue;
          for (final (k, a) in [(1.0, 0.055), (0.66, 0.075), (0.36, 0.1)]) {
            g.fillStyle = rgba(torch ? '#ff8a42' : '#ffc06a', a);
            blob(g, x, y, reach * k, reach * k * 0.8, rngFrom((d.v * 1e9).floor() + (k * 9).floor()), n: 13, rough: 0.12);
            g.fill();
          }
        }
      }
    }
  }

  /// Small pen marks between the placed decor; what they are depends on the
  /// biome and on whether they fall on the road.
  Iterable<void> _scatter() sync* {
    final r = rngFrom(hash(seed, cx, cy, 73));
    for (var i = 0; i < 170; i++) {
      if (i % 40 == 39) yield null;
      final x = 10 + r() * (chunkD - 20), y = 10 + r() * (chunkD - 20), k = r();
      final biome = _biomeNear(x, y);
      final pal = _pals[biome]!;
      final road = _roadAt(x, y);
      if (road > -6 && road < 6) continue; // keep the edge line clean
      if (road >= 6) {
        if (k < (biome == 'ruins' ? 0.9 : 0.35)) stone(g, x, y, 2 + r() * (biome == 'ruins' ? 6 : 3), winter ? '#6d86a3' : '#4b4350', r);
        continue;
      }
      if (winter && k < 0.3) {
        g.fillStyle = 'rgba(226,243,255,0.5)';
        g.fillRect(x, y, 1.8, 1.8);
        if (k < 0.05) {
          g.fillRect(x - 2.4, y + 0.4, 6.6, 1);
          g.fillRect(x + 0.4, y - 2.4, 1, 6.6);
        }
        continue;
      }
      switch (biome) {
        case 'meadow':
          if (k < 0.8) _tuft(x, y, 3 + r() * 4, 3, pal, r);
        case 'forest':
          if (k < 0.45) {
            _tuft(x, y, 3 + r() * 4, 3, pal, r);
          } else {
            _leaf(x, y, 2.4 + r() * 2.4, r() * tau, winter ? '#6b8ea0' : const ['#4a3524', '#5c3b26', '#37402a', '#2a4a38'][(r() * 4).floor()]);
          }
        case 'graveyard':
          if (k < 0.45) {
            _tuft(x, y, 3 + r() * 5, 2, pal, r);
          } else if (k < 0.6) {
            stone(g, x, y, 2 + r() * 2.5, winter ? '#7d8bab' : '#474059', r);
          } else if (k < 0.72) {
            _crack(x, y, 8, r, 0.45);
          }
        case 'ruins':
          if (k < 0.4) {
            stone(g, x, y, 1.8 + r() * 3.4, winter ? '#6d86a3' : '#4a4c5c', r);
          } else if (k < 0.6) {
            _crack(x, y, 9, r, 0.5);
          } else if (k < 0.75) {
            _tuft(x, y, 3 + r() * 4, 3, pal, r);
          }
      }
    }
  }

  // ---------------------------------------------------------------- decor

  void _tuft(double x, double y, double h, int blades, BiomePalette pal, double Function() r) {
    for (final (dy, color) in [(0.0, pal.blade), (0.6, pal.tip)]) {
      g.fillStyle = color;
      g.beginPath();
      for (var i = 0; i < blades; i++) {
        final t = blades == 1 ? 0.0 : i / (blades - 1) - 0.5;
        final bx = x + t * h * 1.1 + (r() - 0.5) * 2, len = h * (0.7 + r() * 0.6) * (dy > 0 ? 0.72 : 1), lean = t * h * 0.9 + (r() - 0.5) * h * 0.4;
        g.moveTo(bx - 1.1, y + dy);
        g.quadraticCurveTo(bx - 0.4, y - len * 0.6, bx + lean, y - len);
        g.quadraticCurveTo(bx + 1, y - len * 0.5, bx + 1.1, y + dy);
      }
      g.fill();
    }
  }

  void _leaf(double x, double y, double s, double a, String color) {
    final c = math.cos(a) * s, n = math.sin(a) * s;
    g.fillStyle = color;
    g.beginPath();
    g.moveTo(x - c, y - n);
    g.quadraticCurveTo(x - n * 0.9, y + c * 0.9, x + c, y + n);
    g.quadraticCurveTo(x + n * 0.9, y - c * 0.9, x - c, y - n);
    g.fill();
  }

  void _crack(double x, double y, double len, double Function() r, double alpha) {
    g.strokeStyle = rgba(winter ? '#14203c' : outline, alpha);
    g.lineWidth = 1.3;
    g.beginPath();
    var a = r() * tau, px = x, py = y;
    g.moveTo(px, py);
    for (var i = 0; i < 3; i++) {
      a += (r() - 0.5) * 1.6;
      px += math.cos(a) * len * 0.33;
      py += math.sin(a) * len * 0.33;
      g.lineTo(px, py);
    }
    g.stroke();
  }

  void _decor(Decor d) {
    final r = rngFrom((d.v * 1e9).floor());
    final pal = _pals[chunk.biome]!;
    switch (d.kind) {
      case 'grass':
        _tuft(0, 0, d.s, 6, pal, r);
      case 'flowers':
        final color = winter ? '#e4f4ff' : const ['#a4506f', '#b99a4a', '#6a78b8', '#b9b4c9'][(r() * 4).floor()];
        for (var i = 0; i < 6; i++) {
          final x = (r() - 0.5) * d.s * 2, y = (r() - 0.5) * d.s * 1.4, s = 1.5 + r() * 1.1;
          _tuft(x, y + 5, 5, 2, pal, r);
          g.fillStyle = color;
          for (var k = 0; k < 4; k++) {
            g.beginPath();
            g.arc(x + math.cos(k * tau / 4 + 0.5) * s, y + math.sin(k * tau / 4 + 0.5) * s * 0.8, s * 0.72, 0, tau);
            g.fill();
          }
          g.fillStyle = winter ? '#8fb7d6' : '#e2c878';
          g.fillRect(x - 0.7, y - 0.7, 1.4, 1.4);
        }
      case 'mushrooms':
        final cap = r() < 0.5 ? '#8c3a3a' : '#5b4c9c';
        for (var i = 0; i < 3; i++) {
          final x = (i - 1) * 7.0 + (r() - 0.5) * 4, y = (r() - 0.5) * 7, s = d.s * (0.45 + r() * 0.4);
          g.beginPath();
          g.moveTo(x - s * 0.22, y - s * 0.3);
          g.lineTo(x - s * 0.3, y + s * 0.7);
          g.lineTo(x + s * 0.3, y + s * 0.7);
          g.lineTo(x + s * 0.22, y - s * 0.3);
          g.closePath();
          inked(g, winter ? '#c6d4e4' : '#b7aa95', 1.5);
          g.beginPath();
          g.moveTo(x - s * 0.95, y - s * 0.1);
          g.quadraticCurveTo(x - s * 0.8, y - s * 1.1, x, y - s * 1.15);
          g.quadraticCurveTo(x + s * 0.8, y - s * 1.1, x + s * 0.95, y - s * 0.1);
          g.quadraticCurveTo(x, y + s * 0.2, x - s * 0.95, y - s * 0.1);
          g.closePath();
          inked(g, cap, 1.5);
          g.fillStyle = winter ? '#dcebf8' : '#cdbfae';
          for (final (sx, sy, sr) in winter ? [(-0.1, -0.85, 0.42)] : [(-0.4, -0.5, 0.15), (0.1, -0.78, 0.17), (0.45, -0.38, 0.12)]) {
            g.beginPath();
            g.ellipse(x + sx * s, y + sy * s, sr * s * (winter ? 1.3 : 1), sr * s * 0.7, 0, 0, tau);
            g.fill();
          }
        }
      case 'puddle':
        _puddle(d, r);
      case 'bones':
        _bones(d.s, r);
      case 'pebbles':
        for (var i = 0; i < 4; i++) {
          stone(g, (r() - 0.5) * 22, (r() - 0.5) * 14, d.s * (0.4 + r() * 0.45), winter ? '#7f97b4' : '#555868', r);
        }
      case 'torch':
        drawTorchBody(g, winter);
      case 'candles':
        drawCandleBodies(g, winter);
    }
  }

  void _puddle(Decor d, double Function() r) {
    final s = d.s;
    int shape() => (d.v * 1e9).floor() + 5;
    blob(g, 0, 0, s * 0.98, s * 0.56, rngFrom(shape()), n: 11, rough: 0.2);
    inked(g, winter ? '#6fa3c4' : '#141a2e', 2.4, winter ? '#1c3450' : outline);
    g.save();
    g.clip();
    // the near bank's reflection, then the sky
    blob(g, s * 0.05, s * 0.1, s * 0.92, s * 0.5, rngFrom(shape()), n: 11, rough: 0.2);
    g.fillStyle = winter ? '#97c6de' : '#1e2742';
    g.fill();
    g.fillStyle = winter ? 'rgba(236,248,255,0.55)' : 'rgba(150,166,216,0.3)';
    for (var i = 0; i < 4; i++) {
      final x = (r() - 0.6) * s, y = (r() - 0.45) * s * 0.7, l = s * (0.15 + r() * 0.3);
      g.beginPath();
      g.moveTo(x, y);
      g.quadraticCurveTo(x + l * 0.5, y - 2.4, x + l, y);
      g.quadraticCurveTo(x + l * 0.5, y + 0.4, x, y);
      g.fill();
    }
    if (winter) {
      for (var i = 0; i < 3; i++) {
        _crack((r() - 0.5) * s, (r() - 0.5) * s * 0.6, s * 0.5, r, 0.4);
      }
    }
    g.restore();
    final pal = _pals[chunk.biome]!;
    for (var i = 0; i < 5; i++) {
      final a = r() * tau;
      _tuft(math.cos(a) * s * 0.88, math.sin(a) * s * 0.5 + 2, 7 + r() * 4, 4, pal, r);
    }
  }

  void _bones(double s, double Function() r) {
    final color = winter ? '#a9b9d0' : '#8b8272';
    for (var i = 0; i < 2; i++) {
      final a = 0.4 + r() * 0.7 + i * 1.5, c = math.cos(a) * s * 0.8, n = math.sin(a) * s * 0.5;
      // knuckled ends: ink first, then the bone on top
      for (final (w, col) in [(4.6, outline), (2.0, color)]) {
        g.strokeStyle = col;
        g.lineCap = 'round';
        g.lineWidth = w;
        g.beginPath();
        g.moveTo(-c, -n + 3);
        g.lineTo(c, n + 3);
        g.stroke();
        g.fillStyle = col;
        for (final e in [-1.0, 1.0]) {
          g.beginPath();
          g.arc(e * c + n * 0.18, e * n + 3 - c * 0.12, w * 0.62, 0, tau);
          g.arc(e * c - n * 0.18, e * n + 3 + c * 0.12, w * 0.62, 0, tau);
          g.fill();
        }
      }
    }
    g.lineCap = 'butt';
    if (r() < 0.6) {
      final q = s * 0.42, x = (r() - 0.5) * s;
      g.save();
      g.translate(x, -q * 0.3);
      g.rotate((r() - 0.5) * 0.7);
      g.beginPath();
      g.moveTo(-q * 0.55, q * 1.05);
      g.lineTo(-q * 0.6, q * 0.5);
      g.quadraticCurveTo(-q * 1.2, q * 0.2, -q, -q * 0.35);
      g.quadraticCurveTo(-q * 0.7, -q * 1.1, 0, -q * 1.1);
      g.quadraticCurveTo(q * 0.7, -q * 1.1, q, -q * 0.35);
      g.quadraticCurveTo(q * 1.2, q * 0.2, q * 0.6, q * 0.5);
      g.lineTo(q * 0.55, q * 1.05);
      g.closePath();
      inked(g, winter ? '#c3d0e2' : '#a59a86', 1.6);
      g.fillStyle = outline;
      g.beginPath();
      g.ellipse(-q * 0.42, 0, q * 0.27, q * 0.32, 0, 0, tau);
      g.ellipse(q * 0.42, 0, q * 0.27, q * 0.32, 0, 0, tau);
      g.fill();
      g.fillRect(-q * 0.1, q * 0.36, q * 0.2, q * 0.22);
      g.fillRect(-q * 0.22, q * 0.72, q * 0.1, q * 0.33);
      g.fillRect(q * 0.14, q * 0.72, q * 0.1, q * 0.33);
      g.restore();
    }
  }

  /// One paving stone: sunk edge, flat face, a lit rim and maybe a crack.
  void _slab(List<Offset> pts, double Function() r) {
    var c = Offset.zero;
    for (final p in pts) {
      c += p / pts.length.toDouble();
    }
    void path(double k, [Offset by = Offset.zero]) {
      g.beginPath();
      for (final (i, p) in pts.indexed) {
        final q = c + (p - c) * k + by;
        i == 0 ? g.moveTo(q.dx, q.dy) : g.lineTo(q.dx, q.dy);
      }
      g.closePath();
    }

    path(0.99);
    g.fillStyle = winter ? 'rgba(18,30,54,0.55)' : 'rgba(9,7,15,0.62)';
    g.fill();
    path(0.88);
    g.fillStyle = winter ? '#7189a8' : '#454758';
    g.fill();
    path(0.86, const Offset(0.7, 1.2));
    final tone = r();
    g.fillStyle = winter ? (tone < 0.5 ? '#5b7291' : '#647c9c') : (tone < 0.4 ? '#33343f' : tone < 0.8 ? '#393a48' : '#3d3949');
    g.fill();
    if (r() < 0.3) {
      final a = pts[(r() * pts.length).floor()], b = c + (c - a) * 0.5;
      g.strokeStyle = rgba(outline, winter ? 0.45 : 0.75);
      g.lineWidth = 1.3;
      g.beginPath();
      final from = c + (a - c) * 0.84;
      g.moveTo(from.dx, from.dy);
      g.lineTo(c.dx + (r() - 0.5) * 8, c.dy + (r() - 0.5) * 8);
      g.lineTo(b.dx, b.dy);
      g.stroke();
    }
    if (winter && r() < 0.35) {
      g.fillStyle = 'rgba(220,235,248,0.5)';
      blob(g, c.dx + (r() - 0.5) * 12, c.dy + (r() - 0.5) * 10, 5 + r() * 9, 3 + r() * 5, r, rough: 0.4);
      g.fill();
    }
  }

  void _flagstones(Decor d) {
    final r = rngFrom((d.v * 1e9).floor());
    const t = 34.0;
    final n = (d.s / t).ceil(), side = n * 2 + 2;
    // shared, nudged corners: neighbouring stones fit together
    final corner = [
      for (var k = 0; k < side * side; k++) Offset((k % side - n - 0.5) * t + (r() - 0.5) * 9, (k ~/ side - n - 0.5) * t * 0.92 + (r() - 0.5) * 8),
    ];
    for (var j = 0; j < side - 1; j++) {
      for (var i = 0; i < side - 1; i++) {
        final dist = hypot((i - n) * t, (j - n) * t), k = j * side + i;
        if (dist > d.s || r() < 0.1 + math.pow(dist / d.s, 2) * 0.62) continue;
        _slab([corner[k], corner[k + 1], corner[k + side + 1], corner[k + side]], r);
      }
    }
  }

  /// Round paving inside a ring of pillars, laid around the brazier.
  void _courtyard(Decor d) {
    final r = rngFrom((d.v * 1e9).floor());
    const band = 30.0;
    final rings = (d.s / band).floor();
    for (var i = 1; i < rings; i++) {
      final r0 = i * band - 6, r1 = r0 + band, n = math.max(6, (r0 + band / 2) * tau ~/ 42), turn = r() * tau;
      for (var k = 0; k < n; k++) {
        if (r() < (i < 3 ? 0.03 : 0.08 + math.pow(i / rings, 3) * 0.6)) continue;
        final a0 = turn + k * tau / n, a1 = a0 + tau / n, m = (a0 + a1) / 2;
        Offset p(double a, double q) => Offset(math.cos(a) * q, math.sin(a) * q);
        _slab([p(a0, r0), p(a0, r1), p(m, r1 + 1), p(a1, r1), p(a1, r0), p(m, r0 + 1)], r);
      }
    }
    // a worn sun ring carved around the fire
    g.strokeStyle = rgba(outline, 0.55);
    g.lineWidth = 2;
    for (final q in [22.0, 82.0]) {
      g.beginPath();
      g.arc(0, 0, q, 0, tau);
      g.stroke();
    }
  }
}
