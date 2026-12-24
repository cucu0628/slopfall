// What the boss figures are drawn from.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../heroes/shared.dart';
import '../hud_ink.dart' show tint;

class BossPose {
  final Pen p;
  final Enemy e;
  final double t;

  /// Unit vector toward the hero.
  final double dx, dy;
  final bool winter;
  BossPose(this.p, this.e, this.t, this.dx, this.dy, this.winter);

  Ctx2D get ctx => p.ctx;
  int get phase => e.phase;

  /// Figures are drawn facing right.
  double get side => dx < 0 ? -1 : 1;

  /// Between two phases, not merely warded by anchors.
  bool get changing => e.ward > 0 && (e.anchorT <= 0 || e.anchorT > anchorTime - phaseWard);

  bool on(String move, [int? state]) => e.move == move && (state == null || e.state == state);

  /// How far the current step of a move is, for a step of [time] seconds.
  double step(double time) => (e.t / time).clamp(0.0, 1.0);

  /// The colour of hide, cloth or stone; the winter theme frosts it.
  Object c(String color) => winter ? _frosted[color] ??= tint('#a8d8ff', color, 0.34) : color;

  static final Map<String, Object> _frosted = {};

  double wave(double speed, [double phase = 0]) => math.sin(t * speed + phase);

  void shadow(double y, double rx, double ry) {
    ellipse(ctx, 0, y * p.r, rx * p.r, ry * p.r);
    ctx.fillStyle = 'rgba(5,3,12,0.42)';
    ctx.fill();
  }

  /// A filled dot with an ink rim.
  void bead(double x, double y, double size, Object color) {
    ellipse(ctx, x * p.r, y * p.r, size * p.r, size * p.r);
    paint(p, color, (y - size) * p.r, (y + size) * p.r);
  }

  /// A licking flame standing on ([x], [y]).
  void flame(double x, double y, double w, double h, String outer, String inner, [double phase = 0]) {
    final k = h * (1 + 0.16 * wave(11, phase)), lean = 0.12 * wave(7, phase + 1);
    for (final (s, c) in [(1.0, outer), (0.52, inner)]) {
      shape(p, [
        [x - w * s, y],
        [x - w * s * 1.1, y - k * 0.45 * s, x + (lean - 0.15) * s, y - k * 0.6 * s],
        [x - w * 0.1, y - k * 0.8 * s, x + lean * s, y - k * s],
        [x + w * 1.1 * s, y - k * 0.6 * s, x + w * s, y],
        [x, y + w * 0.7 * s, x - w * s, y],
      ]);
      s == 1.0 ? paint(p, c, (y - k) * p.r, (y + w) * p.r) : flat(p, c);
    }
  }
}
