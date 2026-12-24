// Regular enemies (one case per enemy type) and burning flames.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../bosses/index.dart';
import '../heroes/shared.dart' show Pen, emberEyes, flat, ink, outline, paint, shape;
import 'shared.dart';

String enemyColor(Enemy e) => enemyDefs[e.type]?.color ?? '#ffffff';

void drawEnemy(Ctx2D ctx, Enemy e, double x, double y, double t, double dx, double dy, {bool winter = false}) {
  drawEnemyBody(ctx, e, x, y, t, dx, dy, winter: winter);
  if (winter && !e.boss && e.type != 'exploder' && e.type != 'charger' && e.type != 'swarm' && e.type != 'egg') {
    final r = e.radius;
    final top = y - r * (e.type == 'bat' ? 0.56 : e.type.startsWith('slime') ? 0.66 : 0.88);
    if (e.intangible) ctx.globalAlpha = 0.22;
    ctx.fillStyle = e.type == 'ghost' || e.type == 'shaman' ? '#2657a1' : '#c52b49';
    ctx.beginPath();
    ctx.moveTo(x - r * 0.7, top);
    ctx.quadraticCurveTo(x - r * 0.4, top - r, x + r * 0.86, top - r * 0.5);
    ctx.lineTo(x + r * 0.65, top);
    ctx.fill();
    ctx.fillStyle = '#f1fbff';
    circle(ctx, x + r * 0.86, top - r * 0.5, r * 0.21);
    ctx.fill();
    ctx.beginPath();
    ctx.roundRect(x - r * 0.78, top - r * 0.12, r * 1.56, r * 0.32, r * 0.14);
    ctx.fill();
    ctx.globalAlpha = 1;
  }
  drawEnemyStatus(ctx, e, x, y, t);
}

void drawEnemyStatus(Ctx2D ctx, Enemy e, double x, double y, double t) {
  if (e.slowT > 0 && e.slowAmt >= chillShown) drawChill(ctx, x, y, e.radius, e.slowAmt >= 0.8);
  if (e.burnT > 0) drawFlames(ctx, x, y, e.radius, t);
}

/// Weaker slows (the holy aura) are not ice, so they get no frost overlay.
const double chillShown = 0.4;

/// Frost on a chilled enemy (Frost Ring shards hit it harder); a solid ice
/// shell when frozen by Absolute Zero.
void drawChill(Ctx2D ctx, double x, double y, double r, bool frozen) {
  ctx.fillStyle = frozen ? 'rgba(190,235,255,0.5)' : 'rgba(160,220,255,0.26)';
  ctx.beginPath();
  ctx.ellipse(x, y, r * 1.05, r * 1.05, 0, 0, tau);
  ctx.fill();
  if (frozen) {
    ctx.strokeStyle = 'rgba(235,250,255,0.85)';
    ctx.lineWidth = 1.5;
    ctx.stroke();
  }
  ctx.fillStyle = 'rgba(255,255,255,0.9)';
  ctx.beginPath();
  for (final (sx, sy) in [(-0.45, -0.35), (0.4, -0.5), (0.25, 0.4)]) {
    final px = x + sx * r, py = y + sy * r, s = r * 0.09 + 0.8;
    ctx.moveTo(px, py - s * 2);
    ctx.lineTo(px + s, py);
    ctx.lineTo(px, py + s * 2);
    ctx.lineTo(px - s, py);
    ctx.closePath();
  }
  ctx.fill();
}

/// Little flickering flames on a burning enemy.
void drawFlames(Ctx2D ctx, double x, double y, double r, double t) {
  final n = r > 30 ? 5 : 3;
  for (var i = 0; i < n; i++) {
    final fx = x + (i - (n - 1) / 2) * r * 0.45;
    final h = r * (0.55 + 0.25 * math.sin(t * 17 + i * 2.1));
    final fy = y - r * 0.55;
    ctx.fillStyle = 'rgba(255,110,30,0.85)';
    ctx.beginPath();
    ctx.moveTo(fx - r * 0.18, fy);
    ctx.quadraticCurveTo(fx - r * 0.2, fy - h * 0.6, fx, fy - h);
    ctx.quadraticCurveTo(fx + r * 0.2, fy - h * 0.6, fx + r * 0.18, fy);
    ctx.closePath();
    ctx.fill();
    ctx.fillStyle = 'rgba(255,220,120,0.9)';
    ctx.beginPath();
    ctx.ellipse(fx, fy - h * 0.3, r * 0.07, h * 0.25, 0, 0, tau);
    ctx.fill();
  }
}

/// Where a charger is about to run.
void drawChargeLine(Ctx2D ctx, double x, double y, double tx, double ty, double r) {
  ctx.strokeStyle = 'rgba(255,80,40,0.35)';
  ctx.lineWidth = r * 1.4;
  ctx.beginPath();
  ctx.moveTo(x, y);
  ctx.lineTo(x + tx * 260, y + ty * 260);
  ctx.stroke();
}

void drawEliteRing(Ctx2D ctx, double x, double y, double r, double t) => drawEliteRings(ctx, [(x, y, r)], t);

/// All of them in one go.
void drawEliteRings(Ctx2D ctx, List<(double, double, double)> elites, double t) {
  ctx.strokeStyle = withAlpha('#ffd166', 0.6 + math.sin(t * 6) * 0.3);
  ctx.lineWidth = 3;
  ctx.beginPath();
  for (final (x, y, r) in elites) {
    ctx.moveTo(x + r + 5, y);
    ctx.arc(x, y, r + 5, 0, tau);
  }
  ctx.stroke();
}

void drawEnemyBody(Ctx2D ctx, Enemy e, double x, double y, double t, double dx, double dy, {bool winter = false}) {
  final r = e.radius;
  final col = e.flash > 0.06 ? '#ffffff' : winter ? switch (e.type) {
    'swarm' => '#8cecff',
    'charger' => '#739dff',
    'exploder' => '#ff5477',
    'egg' => '#a8ddff',
    'ghost' => '#bff9ff',
    'slime' || 'slimelet' => '#4ddae6',
    'zombie' => '#72c9b8',
    _ => enemyColor(e),
  } : enemyColor(e);
  if (e.boss) return drawBoss(ctx, e, x, y, t, dx, dy, winter: winter);

  ctx.fillStyle = 'rgba(0,0,0,0.3)';
  ctx.beginPath();
  ctx.ellipse(x, y + r * 0.85, r * 0.85, r * 0.3, 0, 0, tau);
  ctx.fill();

  if (e.elite) drawEliteRing(ctx, x, y, r, t);
  ctx.fillStyle = col;
  switch (e.type) {
    case 'bat':
      final flap = math.sin(t * 22 + e.id) * 0.6;
      ctx.beginPath();
      for (final side in const [-1, 1]) {
        final u = side * r;
        ctx.moveTo(x, y);
        ctx.quadraticCurveTo(x + u, y - r * (0.95 + flap), x + 2 * u, y - r * (0.6 + flap));
        ctx.quadraticCurveTo(x + 1.55 * u, y - r * flap, x + 1.42 * u, y + r * 0.46);
        ctx.quadraticCurveTo(x + u, y - r * 0.05, x + 0.6 * u, y + r * 0.45);
        ctx.closePath();
      }
      ctx.fill();
      ctx.fillStyle = 'rgba(32,10,75,0.28)';
      ctx.fill();
      ctx.fillStyle = col;
      ctx.beginPath();
      ctx.moveTo(x - r * 0.63, y);
      ctx.lineTo(x - r * 0.72, y - r);
      ctx.lineTo(x, y - r * 0.38);
      ctx.lineTo(x + r * 0.72, y - r);
      ctx.lineTo(x + r * 0.63, y);
      ctx.fill();
      circle(ctx, x, y, r * 0.7);
      ctx.fill();
      eyes(ctx, x, y - 1, r * 0.72, dx, dy, '#471235', r * 0.17);
      ctx.fillStyle = '#fff6db';
      for (final side in const [-1, 1]) {
        ctx.fillRect(x + side * r * 0.2 - r * 0.07, y + r * 0.24, r * 0.14, r * 0.22);
      }
    case 'zombie':
      ctx.beginPath();
      ctx.roundRect(x - r, y - r, r * 2, r * 2, r * 0.36);
      ctx.fill();
      ctx.fillStyle = winter ? '#244969' : '#3f7a2c';
      ctx.beginPath();
      ctx.moveTo(x - r, y + r * 0.26);
      ctx.lineTo(x - r * 0.18, y + r * 0.48);
      ctx.lineTo(x + r * 0.12, y + r * 0.27);
      ctx.lineTo(x + r * 0.28, y + r * 0.46);
      ctx.lineTo(x + r, y + r * 0.26);
      ctx.lineTo(x + r * 0.9, y + r);
      ctx.lineTo(x - r * 0.9, y + r);
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = '#263333';
      ctx.fillRect(x - r * 0.34, y + r * 0.05, r * 0.68, r * 0.16);
      ctx.fillStyle = '#ebe5c4';
      ctx.fillRect(x - r * 0.23, y + r * 0.05, r * 0.15, r * 0.13);
      ctx.fillRect(x + r * 0.08, y + r * 0.05, r * 0.13, r * 0.2);
      ctx.strokeStyle = col;
      ctx.lineWidth = 4;
      ctx.beginPath();
      ctx.moveTo(x + dx * r * 0.5 - dy * r * 0.6, y + dy * r * 0.5 + dx * r * 0.6);
      ctx.lineTo(x + dx * r * 1.6 - dy * r * 0.6, y + dy * r * 1.6 + dx * r * 0.6);
      ctx.moveTo(x + dx * r * 0.5 + dy * r * 0.6, y + dy * r * 0.5 - dx * r * 0.6);
      ctx.lineTo(x + dx * r * 1.6 + dy * r * 0.6, y + dy * r * 1.6 - dx * r * 0.6);
      ctx.stroke();
      eyes(ctx, x, y - r * 0.32, r * 1.25, dx, dy, '#283534', r * 0.23);
      eyes(ctx, x, y - r * 0.32, r * 1.25, dx, dy, '#ff6253', r * 0.12);
    case 'swarm':
      final a = t * 6 + e.id;
      final u = math.cos(a) * r, v = math.sin(a) * r;
      ctx.beginPath();
      ctx.moveTo(x + u * 1.3, y + v * 1.3);
      ctx.lineTo(x - v * 0.8, y + u * 0.8);
      ctx.lineTo(x - u * 1.3, y - v * 1.3);
      ctx.lineTo(x + v * 0.8, y - u * 0.8);
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = '#341733';
      circle(ctx, x, y, r * 0.46);
      ctx.fill();
      ctx.fillStyle = '#fff2bb';
      circle(ctx, x + dx * r * 0.16, y + dy * r * 0.16, r * 0.22);
      ctx.fill();
    case 'archer':
    case 'skeleton':
      circle(ctx, x, y - r * 0.12, r * 0.94);
      ctx.fill();
      ctx.beginPath();
      ctx.roundRect(x - r * 0.62, y + r * 0.24, r * 1.24, r * 0.75, r * 0.18);
      ctx.fill();
      ctx.fillStyle = '#1b1b22';
      circle(ctx, x - r * 0.35 + dx * 2, y - r * 0.15, r * 0.25);
      ctx.fill();
      circle(ctx, x + r * 0.35 + dx * 2, y - r * 0.15, r * 0.25);
      ctx.fill();
      ctx.beginPath();
      ctx.moveTo(x, y + r * 0.09);
      ctx.lineTo(x - r * 0.14, y + r * 0.34);
      ctx.lineTo(x + r * 0.14, y + r * 0.34);
      ctx.fill();
      ctx.fillRect(x - r * 0.45, y + r * 0.54, r * 0.9, r * 0.11);
      for (final side in const [-1, 1]) {
        ctx.fillRect(x + side * r * 0.2 - r * 0.05, y + r * 0.47, r * 0.1, r * 0.36);
      }
      if (e.type == 'archer') {
        ctx.strokeStyle = '#a0784a';
        ctx.lineWidth = 2;
        final a = math.atan2(dy, dx);
        ctx.beginPath();
        ctx.arc(x + dx * r, y + dy * r, r * 0.9, a - 1.2, a + 1.2);
        ctx.stroke();
      }
    case 'slime':
    case 'slimelet':
      final sq = math.sin(t * 8 + e.id) * 0.12;
      ctx.beginPath();
      ctx.ellipse(x, y + r * 0.1, r * (1.1 + sq), r * (0.9 - sq), 0, math.pi, tau);
      ctx.lineTo(x + r * (1.1 + sq), y + r * 0.6);
      ctx.lineTo(x - r * (1.1 + sq), y + r * 0.6);
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      circle(ctx, x - r * 0.4, y - r * 0.3, r * 0.2);
      ctx.fill();
      eyes(ctx, x, y, r, dx, dy, '#0b2a4a', r * 0.14);
    case 'charger':
      final a = e.state == 2 ? math.atan2(e.ty, e.tx) : math.atan2(dy, dx);
      final shake = e.state == 1 ? (rnd() - 0.5) * 4 : 0.0;
      final shell = e.state == 1 && (t * 20).floor().isOdd ? '#ffffff' : col;
      ctx.fillStyle = shell;
      final u = math.cos(a) * r, v = math.sin(a) * r;
      final cx = x + shake;
      ctx.beginPath();
      ctx.moveTo(cx + u * 1.5, y + v * 1.5);
      ctx.lineTo(cx - u * 0.74 - v * 0.68, y - v * 0.74 + u * 0.68);
      ctx.lineTo(cx - u * 0.4, y - v * 0.4);
      ctx.lineTo(cx - u * 0.74 + v * 0.68, y - v * 0.74 - u * 0.68);
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = shell == '#ffffff' ? shell : 'rgba(38,16,51,0.35)';
      ctx.fill();
      ctx.fillStyle = shell;
      ctx.beginPath();
      ctx.moveTo(cx + u * 1.5, y + v * 1.5);
      ctx.lineTo(cx - u * 0.74 + v * 0.68, y - v * 0.74 - u * 0.68);
      ctx.lineTo(cx - u * 0.4, y - v * 0.4);
      ctx.fill();
      ctx.strokeStyle = '#391e39';
      ctx.lineWidth = r * 0.22;
      ctx.beginPath();
      ctx.moveTo(cx - u * 0.22 + v * 0.36, y - v * 0.22 - u * 0.36);
      ctx.lineTo(cx + u * 0.28, y + v * 0.28);
      ctx.lineTo(cx - u * 0.22 - v * 0.36, y - v * 0.22 + u * 0.36);
      ctx.stroke();
      ctx.fillStyle = '#fff6bc';
      circle(ctx, cx + u * 0.18, y + v * 0.18, r * 0.12);
      ctx.fill();
      if (e.state == 1) drawChargeLine(ctx, x, y, e.tx, e.ty, r);
    case 'exploder':
      final fuse = e.state == 1;
      final pulse = 1 + math.sin(t * (fuse ? 40 : 8)) * (fuse ? 0.15 : 0.06);
      ctx.fillStyle = fuse && (t * 16).floor() % 2 != 0 ? '#ffffff' : col;
      circle(ctx, x, y, r * pulse * (fuse ? 1.2 : 1));
      ctx.fill();
      if (winter) {
        ctx.fillStyle = '#effaff';
        ctx.fillRect(x - r * 0.92, y - 2, r * 1.84, 4);
        ctx.fillRect(x - 2, y - r * 0.92, 4, r * 1.84);
      }
      ctx.strokeStyle = '#3a1010';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(x, y - r);
      ctx.quadraticCurveTo(x + 4, y - r - 6, x + 2, y - r - 10);
      ctx.stroke();
      ctx.fillStyle = '#ffd166';
      circle(ctx, x + 2, y - r - 10, 2 + rnd() * 2);
      ctx.fill();
    case 'ghost':
      ctx.globalAlpha = e.intangible ? 0.22 : 0.85;
      ctx.beginPath();
      ctx.arc(x, y - r * 0.2, r, math.pi, tau);
      for (var i = 0; i <= 4; i++) {
        final xx = x + r - (i * 2 * r) / 4;
        ctx.lineTo(xx, y + r * 0.8 + math.sin(t * 8 + i + e.id) * 3);
      }
      ctx.closePath();
      ctx.fill();
      eyes(ctx, x, y - r * 0.3, r, dx, dy, '#223', r * 0.16);
      ctx.globalAlpha = 1;
    case 'egg':
      final k = math.min(1.0, e.t2 / eggHatch);
      final pulse = 1 + math.sin(t * (6 + k * 20)) * 0.06 * (0.3 + k);
      ctx.fillStyle = e.flash > 0.06 ? '#ffffff' : col;
      ctx.beginPath();
      ctx.ellipse(x, y, r * 0.85 * pulse, r * 1.05 * pulse, 0, 0, tau);
      ctx.fill();
      ctx.strokeStyle = withAlpha('#a02850', 0.35 + k * 0.5);
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.moveTo(x - r * 0.4, y - r * 0.6);
      ctx.quadraticCurveTo(x, y - r * 0.1, x - r * 0.2, y + r * 0.7);
      ctx.moveTo(x + r * 0.45, y - r * 0.4);
      ctx.quadraticCurveTo(x + r * 0.1, y + r * 0.2, x + r * 0.35, y + r * 0.8);
      ctx.stroke();
      if (k > 0.6) {
        ctx.strokeStyle = '#2a1018';
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(x - r * 0.3, y - r * 0.2);
        ctx.lineTo(x, y);
        ctx.lineTo(x - r * 0.1, y + r * 0.3);
        ctx.stroke();
      }
    case 'phylactery':
      _phylactery(Pen(ctx, r, e.flash > 0.06, 0.13), x, y, t + e.id);
    case 'eyelet':
      _eyelet(Pen(ctx, r, e.flash > 0.06, 0.13), x, y, t + e.id, dx, dy);
    case 'shaman':
      ctx.beginPath();
      for (var i = 0; i < 6; i++) {
        final a = (i * tau) / 6 + math.pi / 6;
        ctx.lineTo(x + math.cos(a) * r, y + math.sin(a) * r);
      }
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = '#0c3b33';
      ctx.beginPath();
      ctx.roundRect(x - r * 0.63, y - r * 0.48, r * 1.26, r * 0.86, r * 0.38);
      ctx.fill();
      eyes(ctx, x, y - r * 0.08, r * 0.88, dx, dy, '#baffdf', r * 0.12);
      ctx.fillStyle = '#ffda80';
      circle(ctx, x, y + r * 0.62, r * 0.14);
      ctx.fill();
      ctx.strokeStyle = '#7a5a3a';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(x + r * 1.1, y + r);
      ctx.lineTo(x + r * 1.1, y - r * 1.4);
      ctx.stroke();
      ctx.fillStyle = '#7dfff0';
      circle(ctx, x + r * 1.1, y - r * 1.5, 3 + math.sin(t * 6) * 1);
      ctx.fill();
    default:
      circle(ctx, x, y, r);
      ctx.fill();
  }
}

/// A clay jar with a soul in it, chained to the Necro Lord.
void _phylactery(Pen p, double x, double y, double t) {
  final ctx = p.ctx, r = p.r;
  ctx.save();
  ctx.translate(x, y);
  final k = 1 + math.sin(t * 9) * 0.12;
  shape(p, [
    const [-0.34, -0.7],
    [-0.5, -1.2 * k, -0.06, -1.72 * k],
    [0.52, -1.2 * k, 0.34, -0.7],
  ]);
  paint(p, '#7a3fd0', -r * 1.7, -r * 0.6);
  shape(p, [
    const [-0.16, -0.72],
    [-0.22, -1.0 * k, 0.0, -1.26 * k],
    [0.24, -1.0 * k, 0.16, -0.72],
  ]);
  flat(p, '#e2caff');
  shape(p, const [
    [-0.4, -0.56],
    [-1.06, -0.3, -0.84, 0.36],
    [-0.7, 0.86, -0.36, 1.0],
    [0.36, 1.0],
    [0.7, 0.86, 0.84, 0.36],
    [1.06, -0.3, 0.4, -0.56],
  ]);
  paint(p, '#5b4a78', -r * 0.6, r);
  ctx.beginPath();
  ctx.roundRect(-r * 0.52, -r * 0.78, r * 1.04, r * 0.28, r * 0.08);
  paint(p, '#b08d4c', -r * 0.78, -r * 0.5);
  // the skull pressed into the clay
  ctx.beginPath();
  ctx.ellipse(0, r * 0.12, r * 0.42, r * 0.38, 0, 0, tau);
  paint(p, '#ddd3b8', -r * 0.3, r * 0.6);
  ctx.beginPath();
  ctx.rect(-r * 0.2, r * 0.4, r * 0.4, r * 0.26);
  paint(p, '#ddd3b8', r * 0.2, r * 0.7);
  emberEyes(p, -0.17, 0.14, 0.34, '#c084ff', 0.09);
  ink(p, const [[0.0, 0.44, 0.0, 0.52, 0.0, 0.62]], width: 0.07);
  ctx.restore();
}

/// A small eye on wings of skin, one of the Void Eye's many.
void _eyelet(Pen p, double x, double y, double t, double dx, double dy) {
  final ctx = p.ctx, r = p.r;
  final flap = math.sin(t * 13) * 0.3;
  ctx.save();
  ctx.translate(x, y + math.sin(t * 3) * 3);
  for (final s in const [-1.0, 1.0]) {
    shape(p, [
      [s * 0.5, -0.2],
      [s * 1.1, -1.0 - flap, s * 1.8, -0.7 - flap],
      [s * 1.5, -0.3 - flap * 0.5],
      [s * 1.52, 0.06 - flap * 0.3],
      [s * 1.12, 0.02],
      [s * 0.98, 0.34],
      [s * 0.5, 0.3],
    ]);
    paint(p, '#7a2354', -r, r * 0.4);
  }
  ctx.beginPath();
  ctx.ellipse(0, 0, r * 0.86, r * 0.82, 0, 0, tau);
  paint(p, '#f0e2dc', -r * 0.8, r * 0.8);
  ctx.beginPath();
  ctx.ellipse(dx * r * 0.3, dy * r * 0.28, r * 0.42, r * 0.42, 0, 0, tau);
  paint(p, '#ff5a3c', -r * 0.4, r * 0.5);
  ctx.beginPath();
  ctx.ellipse(dx * r * 0.36, dy * r * 0.34, r * 0.12, r * 0.28, 0, 0, tau);
  flat(p, outline);
  ink(p, const [[-0.8, -0.3, 0.0, -0.92, 0.8, -0.3]], width: 0.16);
  ctx.restore();
}
