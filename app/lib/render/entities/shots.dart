// Projectiles as tightly packed sprites: each kind sits in its exact bounding
// box (eliminating ~90% transparent overdraw compared to uniform 80×80 cells),
// and stays batched even at high Area bonuses.

import 'dart:math' as math;
import 'dart:ui' show FilterQuality;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../sprites.dart';
import 'hostile.dart';
import 'pickups.dart';
import 'projectiles.dart';

/// Tight cell spec around the projectile origin (0, 0) drawn at [_r] facing +x.
class _Cell {
  final String kind;
  final bool hostile;
  final double w, h, ox;
  const _Cell(this.kind, this.w, this.h, {this.hostile = false, this.ox = 0});
}

const double _r = 10;
const double _pad = 2;
const int _coinFrames = 6;

const List<_Cell> _cells = [
  // Player projectiles
  _Cell('bolt', 48, 20, ox: -14),
  _Cell('bolt2', 48, 20, ox: -14),
  _Cell('bullet', 48, 20, ox: -14),
  _Cell('arrow', 34, 14, ox: -7),
  _Cell('arrow2', 34, 14, ox: -7),
  _Cell('orb', 24, 24),
  _Cell('orb2', 24, 24),
  _Cell('axe', 26, 24, ox: 3),
  _Cell('axe2', 26, 24, ox: 3),
  _Cell('axe3', 26, 24, ox: 3),
  _Cell('shard', 36, 20, ox: 3),
  _Cell('shard2', 36, 20, ox: 3),
  // Hostile projectiles (last entry is the fallback for any other kind)
  _Cell('arrow', 26, 14, hostile: true, ox: -6),
  _Cell('skull', 24, 24, hostile: true),
  _Cell('web', 30, 30, hostile: true),
  _Cell('ice', 38, 22, hostile: true, ox: 4),
  _Cell('stone', 38, 38, hostile: true),
  _Cell('', 24, 24, hostile: true),
];

class _Placed {
  final _Cell cell;
  final double x, y;
  const _Placed(this.cell, this.x, this.y);
}

class _ShotAtlasLayout {
  final Map<String, _Placed> ours;
  final Map<String, _Placed> theirs;
  final _Placed theirsFallback;
  final double coinX, coinY;
  final double width, height;
  const _ShotAtlasLayout(this.ours, this.theirs, this.theirsFallback, this.coinX, this.coinY, this.width, this.height);
}

const double _coinCell = 24;

_ShotAtlasLayout _packShots() {
  const maxW = 260.0;
  var x = _pad, y = _pad, rowH = 0.0, usedW = 0.0;
  final ours = <String, _Placed>{};
  final theirs = <String, _Placed>{};
  late _Placed fallback;

  (double, double) place(double w, double h) {
    if (x + w + _pad > maxW && x > _pad) {
      x = _pad;
      y += rowH + _pad;
      rowH = 0;
    }
    final px = x, py = y;
    x += w + _pad;
    if (x > usedW) usedW = x;
    if (h > rowH) rowH = h;
    return (px, py);
  }

  for (final c in _cells) {
    final (px, py) = place(c.w, c.h);
    final placed = _Placed(c, px, py);
    if (!c.hostile) {
      ours[c.kind] = placed;
    } else if (c.kind.isEmpty) {
      fallback = placed;
    } else {
      theirs[c.kind] = placed;
    }
  }
  final (cx, cy) = place(_coinCell * _coinFrames, _coinCell);
  return _ShotAtlasLayout(ours, theirs, fallback, cx, cy, usedW, y + rowH + _pad);
}

final _ShotAtlasLayout _shotLayout = _packShots();

class ShotBatch {
  /// Kept high so late-game Area builds stay batched instead of falling back to
  /// live vector drawing.
  static const double _largest = 48;

  double _res = 2;
  SpriteBatch? _batch;

  void setResolution(double res) {
    final clamped = res.clamp(1.0, 2.0);
    if ((clamped - _res).abs() < 0.01) return;
    _res = clamped;
    clear();
  }

  SpriteBatch _build() {
    final r = _res;
    return SpriteBatch(offscreen((_shotLayout.width * r).ceil(), (_shotLayout.height * r).ceil(), (g) {
      g.scale(r, r);
      for (final p in _shotLayout.ours.values) {
        final cx = p.x + p.cell.w / 2 - p.cell.ox;
        final cy = p.y + p.cell.h / 2;
        drawProjectile(g, Projectile(id: 0, owner: '', src: '', kind: p.cell.kind, x: cx, y: cy, vx: 1, radius: _r), cx, cy);
      }
      for (final p in [..._shotLayout.theirs.values, _shotLayout.theirsFallback]) {
        final cx = p.x + p.cell.w / 2 - p.cell.ox;
        final cy = p.y + p.cell.h / 2;
        drawEnemyProjectile(g, EnemyProjectile(id: 0, kind: p.cell.kind, x: cx, y: cy, vx: 1, vy: 0, r: _r, dmg: 0, life: 0), cx, cy);
      }
      for (var f = 0; f < _coinFrames; f++) {
        // Half-turn covers all apparent coin widths symmetrically.
        drawCoin(g, _shotLayout.coinX + (f + 0.5) * _coinCell, _shotLayout.coinY + _coinCell / 2, _r, f * math.pi / (_coinFrames * 4));
      }
    }));
  }

  void prepare() => _batch ??= _build();

  void _put(_Placed p, double x, double y, double scale, double cos, double sin) {
    final r = _res;
    final ox = p.cell.ox * scale;
    (_batch ??= _build()).add(
      p.x * r,
      p.y * r,
      p.cell.w * r,
      p.cell.h * r,
      x + ox * cos,
      y + ox * sin,
      scale / r,
      cos: cos,
      sin: sin,
    );
  }

  void _fly(_Placed p, double x, double y, double scale, double vx, double vy) {
    final v = hypot(vx, vy);
    v > 0 ? _put(p, x, y, scale, vx / v, vy / v) : _put(p, x, y, scale, 1, 0);
  }

  /// Adds a spinning gold coin (both weapon projectiles and dropped coin pickups).
  void addCoin(double x, double y, double radius, double phase) {
    final r = _res;
    final f = ((phase * 4 / math.pi).abs() * _coinFrames).floor() % _coinFrames;
    (_batch ??= _build()).add(
      (_shotLayout.coinX + f * _coinCell) * r,
      _shotLayout.coinY * r,
      _coinCell * r,
      _coinCell * r,
      x,
      y,
      radius / _r / r,
    );
  }

  /// Takes [p] into what [flush] draws; false if it needs live art.
  bool add(Projectile p, double x, double y) {
    if (p.radius > _largest) return false;
    if (p.kind == 'coin') {
      addCoin(x, y, p.radius, p.age * 2);
      return true;
    }
    final placed = _shotLayout.ours[p.kind];
    if (placed == null) return false;
    final scale = p.radius / _r;
    switch (p.kind) {
      case 'orb' || 'orb2': // lit from above, wherever they fly
        _put(placed, x, y, scale, 1, 0);
      case 'axe' || 'axe2' || 'axe3':
        _put(placed, x, y, scale, math.cos(p.ang), math.sin(p.ang));
      case 'arrow' || 'arrow2': // all of one size
        _fly(placed, x, y, 1, p.vx, p.vy);
      default:
        _fly(placed, x, y, scale, p.vx, p.vy);
    }
    return true;
  }

  bool addHostile(EnemyProjectile b, double x, double y) {
    if (b.r > _largest) return false;
    final placed = _shotLayout.theirs[b.kind] ?? _shotLayout.theirsFallback;
    switch (b.kind) {
      case 'arrow':
        _fly(placed, x, y, 1, b.vx, b.vy);
      case 'ice':
        _fly(placed, x, y, b.r / _r, b.vx, b.vy);
      case 'stone':
        _put(placed, x, y, b.r / _r, math.cos(b.life * 7), math.sin(b.life * 7));
      default:
        _put(placed, x, y, b.r / _r, 1, 0);
    }
    return true;
  }

  void flush(Ctx2D ctx) => _batch?.flush(ctx.canvas, quality: FilterQuality.low);

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}
