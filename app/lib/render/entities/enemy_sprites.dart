// Reuse the procedural art for crowds. Each row is one animation frame,
// with eight facing directions. Special states still use live vector art.
import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import 'enemies.dart';
import 'shared.dart';

class EnemySprites {
  static const _side = 60;
  static const _px = _side * 2;
  static const _directions = 8;
  static const _frames = 6;
  static const _rows = {
    'zombie': 0,
    'archer': 1,
    'skeleton': 2,
    'bat': 3,
    'ghost': 3 + _frames,
    'slime': 3 + 2 * _frames,
    'slimelet': 3 + 3 * _frames,
  };

  Image2D? _sheet;

  Image2D _build(bool winter) {
    // Pack two poses per row so the texture fits a 2048px device limit.
    return offscreen(_px * _directions * 2, _px * ((3 + 4 * _frames + 1) ~/ 2), (g) {
      g.scale(2, 2);
      for (final entry in _rows.entries) {
        final e = Enemy(id: 0, type: entry.key, x: 0, y: 0)..radius = enemyDefs[entry.key]!.radius;
        final speed = e.type == 'bat' ? 22 : 8;
        for (var i = 0; i < (entry.value < 3 ? 1 : _frames); i++) {
          final pose = entry.value + i;
          for (var j = 0; j < _directions; j++) {
            final angle = j * tau / _directions;
            drawEnemy(g, e, (j + (pose % 2) * _directions + 0.5) * _side, (pose ~/ 2 + 0.5) * _side,
                i * tau / (_frames * speed), math.cos(angle), math.sin(angle), winter: winter);
          }
        }
      }
    });
  }

  bool draw(Ctx2D ctx, Enemy e, double x, double y, double t, double dx, double dy, bool winter) {
    if (e.boss || e.elite || e.intangible || e.flash > 0.06) return false;
    var row = _rows[e.type];
    if (row == null || e.radius != enemyDefs[e.type]!.radius) return false;
    if (row >= 3) {
      final phase = t * (e.type == 'bat' ? 22 : 8) + e.id;
      row += (phase * _frames / tau).round() % _frames;
    }
    final col = (math.atan2(dy, dx) * _directions / tau).round() % _directions;
    final half = switch (e.type) {
      'bat' => 21,
      'slimelet' => 15,
      'skeleton' => 22,
      'ghost' => 24,
      _ => 30,
    };
    final inset = (_side ~/ 2 - half) * 2;
    final sx = (col + (row % 2) * _directions) * _px + inset;
    final sy = (row ~/ 2) * _px + inset;
    ctx.drawImageRegion(_sheet ??= _build(winter), sx, sy, half * 4, half * 4, x - half, y - half, half * 2, half * 2);
    drawEnemyStatus(ctx, e, x, y, t);
    return true;
  }

  void clear() {
    _sheet?.dispose();
    _sheet = null;
  }
}
