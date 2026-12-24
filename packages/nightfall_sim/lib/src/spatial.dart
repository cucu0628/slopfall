// Uniform spatial hash over enemies. Derived data: rebuilt every tick and
// never part of GameState.

import 'dart:typed_data';

import 'types.dart';

const double _cell = 64;
const double _margin = 56; // largest enemy radius, so center-only insertion still finds big ones

// A hash table with one linked list of enemies per cell, in flat arrays: this
// runs for every enemy in every tick. The lists keep the order of insertion.
const int _slots = 4096; // a power of two, far more than there are enemies
final Int32List _slotX = Int32List(_slots), _slotY = Int32List(_slots);
final Int32List _slotTick = Int32List(_slots); // filled in this build of the grid?
final Int32List _head = Int32List(_slots), _tail = Int32List(_slots);
Int32List _next = Int32List(1024);
int _tick = 0;
List<Enemy> _enemiesRef = [];

/// The slot of a cell: its own, or the free one where it belongs.
int _slotOf(int cx, int cy) {
  var i = (cx * 31 + cy * 1009) & (_slots - 1);
  while (_slotTick[i] == _tick && (_slotX[i] != cx || _slotY[i] != cy)) {
    i = (i + 1) & (_slots - 1);
  }
  return i;
}

void buildGrid(GameState s) {
  final enemies = _enemiesRef = s.enemies;
  if (++_tick > 0x7ffffff0) {
    _tick = 1;
    _slotTick.fillRange(0, _slots, 0);
  }
  if (enemies.length > _next.length) _next = Int32List(enemies.length * 2);
  // never full: the search for a free slot has to end
  final n = enemies.length < _slots ~/ 2 ? enemies.length : _slots ~/ 2;
  for (var i = 0; i < n; i++) {
    final e = enemies[i];
    if (e.dead) continue;
    final cx = (e.x / _cell).floor(), cy = (e.y / _cell).floor();
    final slot = _slotOf(cx, cy);
    _next[i] = -1;
    if (_slotTick[slot] == _tick) {
      _next[_tail[slot]] = i;
    } else {
      _slotTick[slot] = _tick;
      _slotX[slot] = cx;
      _slotY[slot] = cy;
      _head[slot] = i;
    }
    _tail[slot] = i;
  }
}

/// Calls [fn] for every live enemy whose circle overlaps the given circle.
/// Stops early when [fn] returns true.
void forEnemiesInCircleUntil(double x, double y, double r, bool Function(Enemy e) fn) {
  final ext = r + _margin;
  final x0 = ((x - ext) / _cell).floor(), x1 = ((x + ext) / _cell).floor();
  final y0 = ((y - ext) / _cell).floor(), y1 = ((y + ext) / _cell).floor();
  final enemies = _enemiesRef;
  for (var cx = x0; cx <= x1; cx++) {
    for (var cy = y0; cy <= y1; cy++) {
      final slot = _slotOf(cx, cy);
      if (_slotTick[slot] != _tick) continue;
      for (var i = _head[slot]; i >= 0; i = _next[i]) {
        final e = enemies[i];
        if (e.dead) continue;
        final dx = e.x - x, dy = e.y - y, rr = r + e.radius;
        if (dx * dx + dy * dy <= rr * rr && fn(e)) return;
      }
    }
  }
}

/// Calls [fn] for every live enemy whose circle overlaps the given circle.
void forEnemiesInCircle(double x, double y, double r, void Function(Enemy e) fn) {
  // the loop once more: a second closure per call would cost more than the search
  final ext = r + _margin;
  final x0 = ((x - ext) / _cell).floor(), x1 = ((x + ext) / _cell).floor();
  final y0 = ((y - ext) / _cell).floor(), y1 = ((y + ext) / _cell).floor();
  final enemies = _enemiesRef;
  for (var cx = x0; cx <= x1; cx++) {
    for (var cy = y0; cy <= y1; cy++) {
      final slot = _slotOf(cx, cy);
      if (_slotTick[slot] != _tick) continue;
      for (var i = _head[slot]; i >= 0; i = _next[i]) {
        final e = enemies[i];
        if (e.dead) continue;
        final dx = e.x - x, dy = e.y - y, rr = r + e.radius;
        if (dx * dx + dy * dy <= rr * rr) fn(e);
      }
    }
  }
}

Enemy? nearestEnemy(GameState s, double x, double y, double maxR, [bool Function(Enemy e)? skip]) {
  Enemy? best;
  var bestD = maxR * maxR;
  for (final e in s.enemies) {
    if (e.dead || e.intangible || e.ward > 0) continue;
    if (skip != null && skip(e)) continue;
    final dx = e.x - x, dy = e.y - y;
    final d = dx * dx + dy * dy;
    if (d < bestD) {
      bestD = d;
      best = e;
    }
  }
  return best;
}
