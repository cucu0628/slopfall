// Boss artwork: one file per boss, in the heavy ink of the heroes. Every
// phase changes the figure, and the moves of the simulation (`Enemy.move`,
// `state`, `t`) pose it.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../heroes/shared.dart';
import 'brood_mother.dart';
import 'frost_wyrm.dart';
import 'goldfang.dart';
import 'golem.dart';
import 'necro_lord.dart';
import 'pose.dart';
import 'slime_king.dart';
import 'void_eye.dart';

/// Colour of a boss's ward, of the ties to its anchors and of its phase banner.
String bossAccent(String type) => switch (type) {
      'slimeking' => '#7cc8ff',
      'necrolord' => '#b48cff',
      'broodmother' => '#b7e04a',
      'golem' => '#ff9a3d',
      'wyrm' => '#a9e9ff',
      'voideye' => '#ff6fb0',
      _ => '#ffc83d',
    };

void drawBoss(Ctx2D ctx, Enemy e, double x, double y, double t, double dx, double dy, {bool winter = false}) {
  if (e.type == 'goldfang') {
    ctx.save();
    goldfang(ctx, e, x, y, t, e.radius, e.hp < e.maxHp * 0.5, winter);
    ctx.restore();
    return;
  }
  final b = BossPose(Pen(ctx, e.radius, e.flash > 0.06, 0.065), e, t, dx, dy, winter);
  ctx.save();
  ctx.translate(x, y);
  // coming apart between two phases
  if (b.changing) ctx.translate(math.sin(t * 71) * 3, math.cos(t * 83) * 2);
  ctx.save();
  switch (e.type) {
    case 'slimeking':
      slimeKing(b);
    case 'necrolord':
      necroLord(b);
    case 'broodmother':
      broodMother(b);
    case 'golem':
      stoneGolem(b);
    case 'wyrm':
      frostWyrm(b, x, y);
    case 'voideye':
      voidEye(b);
  }
  ctx.restore(); // the figures leave their frame turned and squashed
  if (e.ward > 0) {
    _ward(b);
  } else if (e.exposed > 0) {
    _dizzy(b);
  }
  ctx.restore();
}

/// A turning shell of runes: hits do nothing now.
void _ward(BossPose b) {
  final ctx = b.ctx, r = b.p.r, color = bossAccent(b.e.type);
  // bursts outwards while the boss changes, then stays put behind anchors
  final grow = b.changing ? 1 + 0.5 * math.pow(b.e.ward / phaseWard, 2) : 1.0;
  final rr = r * 1.75 * grow;
  for (final (width, c) in [(7.0, outline as Object), (3.0, color)]) {
    ctx.strokeStyle = c;
    ctx.lineWidth = width;
    ctx.beginPath();
    for (var i = 0; i < 5; i++) {
      final a = b.t * 0.9 + i * tau / 5;
      ctx.moveTo(math.cos(a) * rr, math.sin(a) * rr);
      ctx.arc(0, 0, rr, a, a + 0.95);
    }
    ctx.stroke();
  }
  for (var i = 0; i < 5; i++) {
    final a = b.t * 0.9 + (i - 0.11) * tau / 5, x = math.cos(a) * rr, y = math.sin(a) * rr;
    ctx.beginPath();
    ctx.moveTo(x, y - 9);
    ctx.lineTo(x + 6, y);
    ctx.lineTo(x, y + 9);
    ctx.lineTo(x - 6, y);
    ctx.closePath();
    ctx.fillStyle = color;
    ctx.fill();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 2.5;
    ctx.stroke();
  }
}

/// Stars around the head of an exposed boss: hit it now.
void _dizzy(BossPose b) {
  final ctx = b.ctx, r = b.p.r;
  for (var i = 0; i < 4; i++) {
    final a = b.t * 4 + i * tau / 4, s = 7.0 + math.sin(a) * 2;
    final x = math.cos(a) * r * 0.95, y = -r * 1.45 + math.sin(a) * r * 0.24;
    ctx.beginPath();
    for (var k = 0; k < 10; k++) {
      final ka = -tau / 4 + k * tau / 10, kr = k.isEven ? s : s * 0.45;
      k == 0 ? ctx.moveTo(x + math.cos(ka) * kr, y + math.sin(ka) * kr) : ctx.lineTo(x + math.cos(ka) * kr, y + math.sin(ka) * kr);
    }
    ctx.closePath();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 4;
    ctx.lineJoin = 'round';
    ctx.stroke();
    ctx.fillStyle = '#ffd766';
    ctx.fill();
  }
}
