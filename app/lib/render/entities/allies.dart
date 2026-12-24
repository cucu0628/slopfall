// Turrets and raised minions.

import 'dart:math' as math;
import 'dart:ui' show FilterQuality;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../sprites.dart';
import 'shared.dart';

/// Pre-rendered raised minions so a Necro crowd renders in one drawRawAtlas call.
class MinionBatch {
  static const int _frames = 4;
  static const double _side = 28, _res = 2;
  SpriteBatch? _batch;

  SpriteBatch _build() => SpriteBatch(
        offscreen((_frames * _side * _res).ceil(), (_side * _res).ceil(), (g) {
          g.scale(_res, _res);
          for (var f = 0; f < _frames; f++) {
            drawMinion(g, Minion(id: 0, owner: '', x: 0, y: 0, life: 2, dmg: 0, cd: 0), (f + 0.5) * _side, _side / 2, f * tau / (_frames * 10));
          }
        }),
        tinted: true,
      );

  void add(Minion m, double x, double y, double t) {
    final b = _batch ??= _build();
    final f = ((t * 10 + m.id) / tau * _frames).floor() % _frames;
    final a = (math.min(1.0, m.life) * 255).round().clamp(0, 255);
    b.add(f * _side * _res, 0, _side * _res, _side * _res, x, y, 1 / _res, color: (a << 24) | 0xffffff);
  }

  void flush(Ctx2D ctx) => _batch?.flush(ctx.canvas, quality: FilterQuality.low);

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}

void drawTurret(Ctx2D ctx, Turret tu, double t, String evo, bool boosted) {
  final accent = switch (evo) {
    'tesla' => '#8edfff',
    'mortar' => '#ffb347',
    _ => '#7dffcf',
  };
  if (boosted) {
    ctx.strokeStyle = '#ffd166';
    ctx.lineWidth = 2;
    ctx.beginPath();
    for (var i = 0; i < 3; i++) {
      final a = t * 4 + i * tau / 3;
      ctx.moveTo(tu.x + math.cos(a) * 18, tu.y + math.sin(a) * 18);
      ctx.arc(tu.x, tu.y, 18, a, a + 1.35);
    }
    ctx.stroke();
  }
  final fade = tu.life < 1.5 && (t * 8).floor() % 2 == 0 ? 0.5 : 1.0;
  ctx.globalAlpha = fade;
  ctx.fillStyle = '#2b3a40';
  ctx.fillRect(tu.x - 11, tu.y - 11, 22, 22);
  ctx.strokeStyle = accent;
  ctx.lineWidth = 2;
  ctx.strokeRect(tu.x - 11, tu.y - 11, 22, 22);
  ctx.strokeStyle = '#c8fff0';
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.moveTo(tu.x, tu.y);
  ctx.lineTo(tu.x + math.cos(tu.ang) * 18, tu.y + math.sin(tu.ang) * 18);
  ctx.stroke();
  ctx.fillStyle = boosted ? '#ffd166' : accent;
  circle(ctx, tu.x, tu.y, 5);
  ctx.fill();
  ctx.globalAlpha = 1;
}

void drawMinion(Ctx2D ctx, Minion m, double x, double y, double t) {
  ctx.globalAlpha = math.min(1, m.life) * 0.75;
  ctx.fillStyle = '#c084ff';
  ctx.beginPath();
  ctx.arc(x, y - 3, 10, math.pi, tau);
  for (var i = 0; i <= 3; i++) {
    ctx.lineTo(x + 10 - (i * 20) / 3, y + 8 + math.sin(t * 10 + i + m.id) * 2);
  }
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = '#2a0d40';
  circle(ctx, x - 3.5, y - 4, 2);
  ctx.fill();
  circle(ctx, x + 3.5, y - 4, 2);
  ctx.fill();
  ctx.globalAlpha = 1;
}
