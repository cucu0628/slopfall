// The procedural enemies as sprites: regular enemy types packed tightly into
// compact <= 512×512 world-unit pages (<= 1024×1024 px even at 2× res), cutting
// transparent pixel overdraw (~40% smaller quads) and draw calls while keeping
// every single offscreen() rasterisation small and safe for weak / old GPUs.

import 'dart:math' as math;
import 'dart:ui' show FilterQuality;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../sprites.dart';
import 'enemies.dart';
import 'shared.dart';

/// How a kind is animated and tightly bounded around (0, 0) in world units.
/// [ox], [oy] shift the sprite centre from the entity origin so asymmetric
/// figures (exploder fuse, shaman staff) don't waste transparent padding.
class _Look {
  final int directions, frames;
  final double speed, turn, w, h, ox, oy;
  const _Look({
    this.directions = 8,
    this.frames = 1,
    this.speed = 8,
    this.turn = tau,
    required this.w,
    required this.h,
    this.ox = 0,
    this.oy = 0,
  });

  /// Number of columns per strip: wraps 16-direction enemies into 8×2 so every
  /// strip stays under 420 world units wide and fits in <= 1024 px textures.
  int get cols => directions == 1 ? frames : math.min(directions, 8);
  int get dirRows => directions == 1 ? 1 : (directions + cols - 1) ~/ cols;
  int get rows => directions == 1 ? 1 : frames * dirRows;
}

const Map<String, _Look> _looks = {
  'zombie': _Look(w: 48, h: 52),
  'archer': _Look(w: 52, h: 52),
  'skeleton': _Look(w: 34, h: 44, oy: -2),
  'shaman': _Look(w: 40, h: 50, ox: 4, oy: -4),
  'charger': _Look(directions: 16, w: 50, h: 50),
  'bat': _Look(frames: 6, speed: 22, w: 44, h: 38),
  'ghost': _Look(frames: 6, w: 36, h: 48, oy: -3),
  'slime': _Look(frames: 6, w: 44, h: 52, oy: -2),
  'slimelet': _Look(frames: 6, w: 28, h: 32, oy: -1),
  'exploder': _Look(directions: 1, frames: 6, w: 34, h: 48, oy: -6),
  // looks the same after half a turn
  'swarm': _Look(directions: 1, frames: 8, speed: 6, turn: math.pi, w: 24, h: 24),
};

class _Slot {
  final int page;
  final double x, y, w, h;
  const _Slot(this.page, this.x, this.y, this.w, this.h);
}

class _PageLayout {
  final List<String> types;
  final bool hasStatus;
  final double statusX, statusY;
  final double width, height;
  const _PageLayout(this.types, this.hasStatus, this.statusX, this.statusY, this.width, this.height);
}

class _AtlasLayout {
  final List<_PageLayout> pages;
  final Map<String, _Slot> slots;
  final int statusPage;
  final double statusX, statusY;
  const _AtlasLayout(this.pages, this.slots, this.statusPage, this.statusX, this.statusY);
}

const double _statusR = 20, _statusW = 48, _statusH = 54, _statusOy = -4;
const int _flameFrames = 6;
const double _pad = 2; // world-unit gutter so bilinear filtering never bleeds
const double _maxPage = 510; // <= 1024 px even at 2× res

/// Shelf-packs every enemy strip (and the status strip) into small pages
/// (each <= 510×510 world units) so each GPU texture upload is tiny and safe.
_AtlasLayout _packLayout() {
  final items = <(String, double, double)>[
    for (final e in _looks.entries) (e.key, e.value.w * e.value.cols, e.value.h * e.value.rows),
  ]..sort((a, b) => b.$3.compareTo(a.$3));

  final pages = <_PageLayout>[];
  final slots = <String, _Slot>{};
  var curTypes = <String>[];
  var x = _pad, y = _pad, rowH = 0.0, usedW = 0.0;

  void finishPage({bool hasStatus = false, double sx = 0, double sy = 0}) {
    if (curTypes.isEmpty && !hasStatus) return;
    pages.add(_PageLayout(curTypes, hasStatus, sx, sy, usedW, y + rowH + _pad));
    curTypes = <String>[];
    x = _pad;
    y = _pad;
    rowH = 0;
    usedW = 0;
  }

  (double, double) place(double bw, double bh) {
    if (x + bw + _pad > _maxPage && x > _pad) {
      x = _pad;
      y += rowH + _pad;
      rowH = 0;
    }
    if (y + bh + _pad > _maxPage && (curTypes.isNotEmpty || x > _pad)) {
      finishPage();
    }
    final px = x, py = y;
    x += bw + _pad;
    if (x > usedW) usedW = x;
    if (bh > rowH) rowH = bh;
    return (px, py);
  }

  for (final (type, bw, bh) in items) {
    final (px, py) = place(bw, bh);
    final look = _looks[type]!;
    curTypes.add(type);
    slots[type] = _Slot(pages.length, px, py, look.w, look.h);
  }
  final (sx, sy) = place(_statusW * (2 + _flameFrames), _statusH);
  final statusPage = pages.length;
  finishPage(hasStatus: true, sx: sx, sy: sy);
  return _AtlasLayout(pages, slots, statusPage, sx, sy);
}

final _AtlasLayout _layout = _packLayout();

class EnemySprites {
  static const _faint = 0x40ffffff; // out of reach for the moment

  double _res = 1.5;
  bool _builtWinter = false;
  final List<SpriteBatch?> _normal = List.filled(_layout.pages.length, null);
  final List<SpriteBatch?> _flash = List.filled(_layout.pages.length, null);
  SpriteBatch? _statusBatch;
  final List<(double, double, double, double, double)> _charges = [];

  double get res => _res;

  void setResolution(double res) {
    final clamped = res.clamp(1.0, 2.0);
    if ((clamped - _res).abs() < 0.01) return;
    _res = clamped;
    clear();
  }

  Image2D _buildPage(int pageIdx, {required bool flash, required bool winter}) {
    final page = _layout.pages[pageIdx];
    final r = _res;
    final w = (page.width * r).ceil();
    final h = (page.height * r).ceil();
    return offscreen(w, h, (g) {
      g.scale(r, r);
      for (final type in page.types) {
        final look = _looks[type]!;
        final slot = _layout.slots[type]!;
        final e = Enemy(id: 0, type: type, x: 0, y: 0)
          ..radius = enemyDefs[type]!.radius
          ..flash = flash ? 1 : 0;
        final cols = look.cols;
        for (var f = 0; f < look.frames; f++) {
          for (var d = 0; d < look.directions; d++) {
            final col = look.directions == 1 ? f : d % cols;
            final row = look.directions == 1 ? 0 : f * look.dirRows + d ~/ cols;
            final cx = slot.x + (col + 0.5) * look.w - look.ox;
            final cy = slot.y + (row + 0.5) * look.h - look.oy;
            final angle = d * tau / look.directions;
            drawEnemy(g, e, cx, cy, f * look.turn / (look.frames * look.speed), math.cos(angle), math.sin(angle), winter: winter);
          }
        }
      }
      if (!flash && page.hasStatus) {
        final sx = page.statusX, sy = page.statusY;
        final cy = sy + _statusH / 2 - _statusOy;
        drawChill(g, sx + _statusW * 0.5, cy, _statusR, false);
        drawChill(g, sx + _statusW * 1.5, cy, _statusR, true);
        for (var f = 0; f < _flameFrames; f++) {
          drawFlames(g, sx + _statusW * (2.5 + f), cy, _statusR, f * tau / (17 * _flameFrames));
        }
      }
    });
  }

  void _checkWinter(bool winter) {
    if (_builtWinter == winter) return;
    clear();
    _builtWinter = winter;
  }

  SpriteBatch _ensurePage(int pageIdx, {required bool flash, required bool winter}) {
    _checkWinter(winter);
    final list = flash ? _flash : _normal;
    var batch = list[pageIdx];
    if (batch != null) return batch;
    final img = _buildPage(pageIdx, flash: flash, winter: winter);
    batch = list[pageIdx] = SpriteBatch(img, tinted: true);
    if (!flash && pageIdx == _layout.statusPage) {
      _statusBatch = SpriteBatch(img, ownsImage: false);
    }
    return batch;
  }

  /// Takes [e] into the crowd that [flush] draws; false if it needs live art.
  bool add(Enemy e, double x, double y, double t, double dx, double dy, bool winter) {
    if (e.boss) return false;
    final look = _looks[e.type];
    if (look == null || (e.state != 0 && e.type == 'exploder')) return false;
    var flash = e.flash > 0.06;
    if (e.type == 'charger' && e.state == 1) {
      _charges.add((x, y, e.tx, e.ty, e.radius));
      x += (rnd() - 0.5) * 4;
      flash = flash || (t * 20).floor().isOdd;
    } else if (e.type == 'charger' && e.state == 2) {
      dx = e.tx;
      dy = e.ty;
    }
    final slot = _layout.slots[e.type]!;
    final batch = _ensurePage(slot.page, flash: flash, winter: winter);
    final frame = look.frames == 1 ? 0 : ((t * look.speed + e.id) / look.turn * look.frames).round() % look.frames;
    final dir = look.directions == 1 ? 0 : (math.atan2(dy, dx) * look.directions / tau).round() % look.directions;
    final col = look.directions == 1 ? frame : dir % look.cols;
    final row = look.directions == 1 ? 0 : frame * look.dirRows + dir ~/ look.cols;
    final r = _res;
    final scale = e.radius / enemyDefs[e.type]!.radius;
    batch.add(
      (slot.x + col * look.w) * r,
      (slot.y + row * look.h) * r,
      look.w * r,
      look.h * r,
      x + look.ox * scale,
      y + look.oy * scale,
      scale / r,
      color: e.intangible ? _faint : 0xffffffff,
    );
    if (e.slowT > 0 && e.slowAmt >= chillShown) _addStatus(e.slowAmt >= 0.8 ? 1 : 0, e, x, y, winter);
    if (e.burnT > 0) _addStatus(2 + ((t * 17) / tau * _flameFrames).round() % _flameFrames, e, x, y, winter);
    return true;
  }

  /// Builds one compact page per preparation slice; returns 1 once all are ready.
  double prepare(bool winter) {
    _checkWinter(winter);
    final total = _layout.pages.length * 2;
    var done = 0;
    for (var i = 0; i < _layout.pages.length; i++) {
      if (_normal[i] == null) {
        _ensurePage(i, flash: false, winter: winter);
        return (done + 1) / total;
      }
      done++;
    }
    for (var i = 0; i < _layout.pages.length; i++) {
      if (_flash[i] == null) {
        _ensurePage(i, flash: true, winter: winter);
        return (done + 1) / total;
      }
      done++;
    }
    return 1;
  }

  void _addStatus(int cell, Enemy e, double x, double y, bool winter) {
    if (_statusBatch == null) _ensurePage(_layout.statusPage, flash: false, winter: winter);
    final b = _statusBatch;
    if (b == null) return;
    final r = _res;
    final scale = e.radius / _statusR;
    b.add(
      (_layout.statusX + cell * _statusW) * r,
      _layout.statusY * r,
      _statusW * r,
      _statusH * r,
      x,
      y + _statusOy * scale,
      scale / r,
    );
  }

  void flush(Ctx2D ctx) {
    for (final b in _normal) {
      b?.flush(ctx.canvas, quality: FilterQuality.low);
    }
    for (final b in _flash) {
      b?.flush(ctx.canvas, quality: FilterQuality.low);
    }
    _statusBatch?.flush(ctx.canvas, quality: FilterQuality.low);
    for (final (x, y, tx, ty, r) in _charges) {
      drawChargeLine(ctx, x, y, tx, ty, r);
    }
    _charges.clear();
  }

  void clear() {
    for (var i = 0; i < _normal.length; i++) {
      _normal[i]?.dispose();
      _normal[i] = null;
    }
    for (var i = 0; i < _flash.length; i++) {
      _flash[i]?.dispose();
      _flash[i] = null;
    }
    _statusBatch = null;
  }
}
