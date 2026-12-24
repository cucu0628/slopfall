// Goldfang the Greedy: a hooded goblin merchant sprinting with a sack bigger
// than himself.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../canvas2d.dart';
import '../entities/shared.dart';

void goldfang(Ctx2D ctx, Enemy e, double x, double y, double t, double r, bool enraged, bool winter) {
  // drawn facing +x and mirrored to his running direction
  final f = e.flash > 0.06;
  final run = t * (enraged ? 16 : 12);
  final step = math.sin(run);
  final bob = step.abs() * 4;
  final dir = math.cos(e.ang) >= 0 ? 1.0 : -1.0;
  ctx.fillStyle = 'rgba(0,0,0,0.28)';
  ctx.beginPath();
  ctx.ellipse(x, y + r * 0.95, r * 0.9, r * 0.22, 0, 0, tau);
  ctx.fill();
  ctx.translate(x, y - bob);
  ctx.scale(dir, 1);
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';

  // boots, alternating
  ctx.fillStyle = f ? '#fff' : '#2a1a10';
  for (final k in [-1, 1]) {
    final lift = math.max(0, step * k) * 5;
    ctx.beginPath();
    ctx.ellipse(k * step * r * 0.22 + r * 0.05, r * 0.86 + bob - lift, r * 0.19, r * 0.1, 0, 0, tau);
    ctx.fill();
  }

  // the sack, swinging behind him
  ctx.save();
  ctx.translate(-r * 0.72, -r * 0.28);
  ctx.rotate(-0.3 + math.sin(run * 0.5) * 0.08);
  void sack() {
    ctx.beginPath();
    ctx.moveTo(-r * 0.28, -r * 0.72);
    ctx.bezierCurveTo(-r * 1.15, -r * 0.4, -r * 1.05, r * 0.78, 0, r * 0.78);
    ctx.bezierCurveTo(r * 1.05, r * 0.78, r * 1.15, -r * 0.4, r * 0.28, -r * 0.72);
    ctx.closePath();
  }

  sack();
  ctx.fillStyle = f ? '#fff' : winter ? '#c72c47' : '#94632f';
  ctx.fill();
  ctx.save();
  ctx.clip();
  ctx.fillStyle = 'rgba(40,20,0,0.25)';
  ctx.beginPath();
  ctx.ellipse(-r * 0.45, r * 0.45, r * 0.8, r * 0.55, 0.5, 0, tau);
  ctx.fill();
  ctx.restore();
  sack(); // the shading replaced the current path
  ctx.strokeStyle = '#4e3015';
  ctx.lineWidth = 2;
  ctx.stroke();
  // patch with stitches
  ctx.fillStyle = f ? '#eee' : '#b07d42';
  ctx.fillRect(r * 0.22, r * 0.12, r * 0.34, r * 0.28);
  ctx.strokeStyle = '#4e3015';
  ctx.lineWidth = 1;
  ctx.setLineDash([2, 2]);
  ctx.strokeRect(r * 0.22, r * 0.12, r * 0.34, r * 0.28);
  ctx.setLineDash([]);
  // embroidered sign (un-mirrored so it always reads right)
  ctx.save();
  ctx.scale(dir, 1);
  ctx.fillStyle = f ? '#ddd' : '#ffc83d';
  ctx.font = 'bold ${roundInt(r * 0.7)}px sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(r'$', -r * 0.2 * dir, r * 0.2);
  ctx.restore();
  // coins spilling out of the opening
  for (var i = 0; i < 5; i++) {
    final cx = -r * 0.32 + i * r * 0.16, cy = -r * 0.78 - (i % 2) * r * 0.13 - (i == 2 ? r * 0.08 : 0);
    ctx.fillStyle = '#b8860b';
    ctx.beginPath();
    ctx.ellipse(cx, cy, r * 0.16, r * 0.12, 0, 0, tau);
    ctx.fill();
    ctx.fillStyle = f ? '#fff' : '#ffd25a';
    ctx.beginPath();
    ctx.ellipse(cx, cy - 1, r * 0.12, r * 0.08, 0, 0, tau);
    ctx.fill();
  }
  // cinch rope
  ctx.strokeStyle = '#e2c48a';
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(-r * 0.33, -r * 0.6);
  ctx.quadraticCurveTo(0, -r * 0.5, r * 0.33, -r * 0.6);
  ctx.stroke();
  // twinkle
  final tw = math.max(0.0, math.sin(t * 3 + e.id));
  if (tw > 0.2) {
    ctx.fillStyle = withAlpha('#ffffff', tw);
    final s = r * 0.2 * tw, sx = r * 0.1, sy = -r * 0.98;
    ctx.beginPath();
    ctx.moveTo(sx, sy - s);
    ctx.lineTo(sx + s * 0.25, sy - s * 0.25);
    ctx.lineTo(sx + s, sy);
    ctx.lineTo(sx + s * 0.25, sy + s * 0.25);
    ctx.lineTo(sx, sy + s);
    ctx.lineTo(sx - s * 0.25, sy + s * 0.25);
    ctx.lineTo(sx - s, sy);
    ctx.lineTo(sx - s * 0.25, sy - s * 0.25);
    ctx.closePath();
    ctx.fill();
  }
  ctx.restore();

  final skin = f ? '#fff' : '#7cbf4a', skinDark = f ? '#eee' : '#5f9a38';
  final robe = f ? '#fff' : '#4b2a6b', robeDark = f ? '#eee' : '#3a1f55';
  // back arm hauling the sack
  ctx.strokeStyle = robeDark;
  ctx.lineWidth = r * 0.2;
  ctx.beginPath();
  ctx.moveTo(-r * 0.15, -r * 0.1);
  ctx.lineTo(-r * 0.62, -r * 0.78);
  ctx.stroke();
  ctx.fillStyle = skinDark;
  circle(ctx, -r * 0.64, -r * 0.82, r * 0.12);
  ctx.fill();

  // robe
  ctx.beginPath();
  ctx.moveTo(-r * 0.42, -r * 0.22);
  ctx.quadraticCurveTo(0, -r * 0.34, r * 0.42, -r * 0.22);
  ctx.lineTo(r * 0.68, r * 0.76);
  ctx.quadraticCurveTo(0, r * 0.9, -r * 0.68, r * 0.76);
  ctx.closePath();
  ctx.fillStyle = robe;
  ctx.fill();
  ctx.save();
  ctx.clip();
  ctx.fillStyle = 'rgba(0,0,0,0.22)';
  ctx.fillRect(-r, -r, r * 0.85, r * 2);
  ctx.restore();
  ctx.strokeStyle = '#ffc83d';
  ctx.lineWidth = 2.5;
  ctx.beginPath();
  ctx.moveTo(r * 0.68, r * 0.76);
  ctx.quadraticCurveTo(0, r * 0.9, -r * 0.68, r * 0.76);
  ctx.stroke();
  // belt, buckle and a fat coin purse
  ctx.fillStyle = '#2a1a10';
  ctx.fillRect(-r * 0.56, r * 0.26, r * 1.12, r * 0.13);
  ctx.fillStyle = '#ffc83d';
  ctx.fillRect(-r * 0.08, r * 0.23, r * 0.16, r * 0.19);
  ctx.fillStyle = f ? '#fff' : '#c08a3e';
  circle(ctx, r * 0.4, r * 0.5, r * 0.14);
  ctx.fill();
  // front arm, clutching a coin
  ctx.strokeStyle = robe;
  ctx.lineWidth = r * 0.2;
  ctx.beginPath();
  ctx.moveTo(r * 0.18, -r * 0.08);
  ctx.lineTo(r * 0.5 - step * r * 0.08, r * 0.18);
  ctx.stroke();
  ctx.fillStyle = skin;
  circle(ctx, r * 0.55 - step * r * 0.08, r * 0.22, r * 0.12);
  ctx.fill();
  ctx.fillStyle = '#ffc83d';
  circle(ctx, r * 0.66 - step * r * 0.08, r * 0.17, r * 0.08);
  ctx.fill();

  // head
  final hx = r * 0.08, hy = -r * 0.52;
  ctx.fillStyle = f ? '#fff' : '#3d2259';
  final flap = math.sin(run) * r * 0.06;
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.3, hy - r * 0.4);
  ctx.quadraticCurveTo(hx - r * 0.85, hy - r * 0.62 + flap, hx - r * 1.0, hy - r * 0.15 + flap);
  ctx.lineTo(hx - r * 0.4, hy + r * 0.05);
  ctx.closePath();
  ctx.fill();
  // ears
  for (final (ex, len, c) in [(-1.0, 0.62, skinDark), (1.0, 0.5, skin)]) {
    ctx.fillStyle = c;
    ctx.beginPath();
    ctx.moveTo(hx + ex * r * 0.25, hy - r * 0.12);
    ctx.lineTo(hx + ex * r * (0.3 + len), hy - r * 0.42 - flap);
    ctx.lineTo(hx + ex * r * 0.28, hy + r * 0.08);
    ctx.closePath();
    ctx.fill();
  }
  ctx.fillStyle = skin;
  circle(ctx, hx, hy, r * 0.36);
  ctx.fill();
  ctx.fillStyle = 'rgba(0,0,0,0.12)';
  circle(ctx, hx - r * 0.12, hy + r * 0.04, r * 0.3);
  ctx.fill();
  // hood framing the face
  ctx.fillStyle = robeDark;
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.42, hy + r * 0.12);
  ctx.quadraticCurveTo(hx - r * 0.5, hy - r * 0.52, hx + r * 0.05, hy - r * 0.48);
  ctx.quadraticCurveTo(hx + r * 0.42, hy - r * 0.44, hx + r * 0.4, hy - r * 0.12);
  ctx.quadraticCurveTo(hx + r * 0.05, hy - r * 0.3, hx - r * 0.2, hy - r * 0.02);
  ctx.closePath();
  ctx.fill();
  // greedy brows and eyes looking ahead
  ctx.strokeStyle = '#1a1206';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.12, hy - r * 0.2);
  ctx.lineTo(hx + r * 0.04, hy - r * 0.13);
  ctx.moveTo(hx + r * 0.36, hy - r * 0.22);
  ctx.lineTo(hx + r * 0.2, hy - r * 0.14);
  ctx.stroke();
  ctx.fillStyle = '#fff8d0';
  circle(ctx, hx - r * 0.02, hy - r * 0.05, r * 0.08);
  ctx.fill();
  circle(ctx, hx + r * 0.26, hy - r * 0.06, r * 0.08);
  ctx.fill();
  ctx.fillStyle = '#1a1206';
  circle(ctx, hx + r * 0.01, hy - r * 0.05, r * 0.045);
  ctx.fill();
  circle(ctx, hx + r * 0.29, hy - r * 0.06, r * 0.045);
  ctx.fill();
  // hooked nose
  ctx.fillStyle = f ? '#eee' : '#8fd257';
  ctx.beginPath();
  ctx.moveTo(hx + r * 0.14, hy - r * 0.02);
  ctx.quadraticCurveTo(hx + r * 0.55, hy + r * 0.02, hx + r * 0.5, hy + r * 0.2);
  ctx.quadraticCurveTo(hx + r * 0.32, hy + r * 0.12, hx + r * 0.16, hy + r * 0.12);
  ctx.closePath();
  ctx.fill();
  ctx.strokeStyle = skinDark;
  ctx.lineWidth = 1.2;
  ctx.stroke();
  // monocle with its chain
  ctx.strokeStyle = '#ffc83d';
  ctx.lineWidth = 1.8;
  circle(ctx, hx + r * 0.26, hy - r * 0.06, r * 0.13);
  ctx.stroke();
  ctx.lineWidth = 1.2;
  ctx.beginPath();
  ctx.moveTo(hx + r * 0.36, hy + r * 0.03);
  ctx.quadraticCurveTo(hx + r * 0.42, hy + r * 0.4, hx + r * 0.15, hy + r * 0.32);
  ctx.stroke();
  // wide grin with a gold tooth
  ctx.fillStyle = '#2a0f08';
  ctx.beginPath();
  ctx.moveTo(hx - r * 0.12, hy + r * 0.15);
  ctx.quadraticCurveTo(hx + r * 0.1, hy + r * 0.34, hx + r * 0.3, hy + r * 0.18);
  ctx.quadraticCurveTo(hx + r * 0.1, hy + r * 0.24, hx - r * 0.12, hy + r * 0.15);
  ctx.fill();
  ctx.fillStyle = '#ffc83d';
  ctx.fillRect(hx + r * 0.08, hy + r * 0.2, r * 0.07, r * 0.06);
  if (enraged) {
    // panicking: sweat flying off
    ctx.fillStyle = '#9ad8ff';
    for (final (sx, sy, sr, ph) in [(-0.42, -0.95, 3.2, 0.0), (0.5, -0.85, 2.6, 1.7)]) {
      ctx.beginPath();
      ctx.ellipse(hx + r * sx - math.sin(run + ph).abs() * 4, hy + r * sy + r * 0.4, sr * 0.8, sr * 1.2, 0, 0, tau);
      ctx.fill();
    }
  }
}
