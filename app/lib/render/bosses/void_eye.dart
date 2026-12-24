// Void Eye: an eyeball torn from something far bigger, still trailing its
// nerves. More eyes open in the second phase; the last is a hole in the world.

import 'dart:math' as math;

import '../heroes/shared.dart';
import 'pose.dart';

const _flesh = ['#8c2a58', '#7a2354', '#3c1a4c'], _iris = ['#e0337f', '#ff5a3c', '#7b3cff'];

void voidEye(BossPose b) {
  final p = b.p, ctx = b.ctx, r = p.r, e = b.e, ph = b.phase;
  // how far the lids are open
  var open = 1.0;
  if (b.on('blink', 1)) {
    open = 1 - b.step(0.18);
    if (open <= 0) return;
  }
  if (b.on('blink', 2)) open = b.step(0.18);
  if (e.exposed > 0) open = 0.42 + 0.06 * b.wave(5);
  if (b.changing) open = 1.15;
  final wink = (b.t + e.id) % 3.7;
  if (wink < 0.14 && e.move.isEmpty && e.exposed <= 0) open = 0.1;
  b.shadow(1.5, 0.8, 0.2);
  ctx.translate(0, b.wave(2) * r * 0.06);

  // nerves, longest at the bottom, dragging behind
  for (var i = 0; i < 7; i++) {
    final a = 0.42 + i * 0.38, l = (0.85 + 0.35 * math.sin(i * 2.3).abs()) * (ph == 2 ? 1.25 : 1);
    final cx = math.cos(a), sn = math.sin(a), sw = b.wave(2.4, i * 1.3) * 0.22;
    final nx = -sn, ny = cx, tx = cx * (0.9 + l) + nx * sw, ty = sn * (0.9 + l) + ny * sw;
    shape(p, [
      [cx * 0.84 - nx * 0.13, sn * 0.84 - ny * 0.13],
      [cx * (1 + l * 0.5) - nx * (0.12 - sw * 1.3), sn * (1 + l * 0.5) - ny * (0.12 - sw * 1.3), tx, ty],
      [cx * (1 + l * 0.5) + nx * (0.12 + sw * 1.3), sn * (1 + l * 0.5) + ny * (0.12 + sw * 1.3), cx * 0.84 + nx * 0.13, sn * 0.84 + ny * 0.13],
    ]);
    paint(p, b.c(_flesh[ph]), r * 0.4, r * 1.8);
    if (ph > 0 && i.isOdd) {
      // an eye at the end of every other one
      b.bead(tx, ty, 0.17, '#f0e2dc');
      b.bead(tx + b.dx * 0.05, ty + b.dy * 0.05, 0.07, _iris[ph]);
    }
  }
  // socket of flesh around the ball
  ellipse(ctx, 0, 0, r * 1.06, r * 1.04);
  paint(p, b.c(_flesh[ph]), -r, r);
  for (var i = 0; i < 9; i++) {
    final a = math.pi + 0.2 + i * (math.pi - 0.4) / 8, k = i.isEven ? 1.34 : 1.2;
    poly(p, [
      (math.cos(a - 0.1) * 1.0, math.sin(a - 0.1) * 0.98),
      (math.cos(a) * k, math.sin(a) * k),
      (math.cos(a + 0.1) * 1.0, math.sin(a + 0.1) * 0.98),
    ]);
    paint(p, b.c(ph == 2 ? '#5a3a74' : '#a8527a'), -r * 1.3, -r * 0.2);
  }
  ellipse(ctx, 0, 0, r * 0.9, r * 0.88);
  paint(p, ph == 2 ? '#22102e' : '#f1e4de', -r * 0.9, r * 0.9);
  final ix = b.dx * 0.3, iy = b.dy * 0.28;
  if (!p.flash) {
    ink(p, [
      for (final (a, l) in const [(0.3, 0.3), (1.1, 0.24), (2.2, 0.34), (2.9, 0.26), (3.7, 0.3), (4.4, 0.24), (5.3, 0.32), (5.9, 0.22)]) ...[
        [math.cos(a) * 0.86, math.sin(a) * 0.84, math.cos(a + 0.2) * 0.72, math.sin(a + 0.2) * 0.7, math.cos(a) * (0.86 - l), math.sin(a) * (0.84 - l)],
        [math.cos(a + 0.1) * 0.74, math.sin(a + 0.1) * 0.72, math.cos(a + 0.3) * 0.7, math.sin(a + 0.3) * 0.66, math.cos(a + 0.32) * 0.58, math.sin(a + 0.32) * 0.56],
      ],
    ], color: ph == 2 ? '#a24bff' : '#c4475e', width: ph == 0 ? 0.03 : 0.05);
  }
  if (ph < 2) {
    b.bead(ix, iy, 0.47, _iris[ph]);
    if (!p.flash) {
      ink(p, [
        for (var i = 0; i < 12; i++)
          [
            ix + math.cos(i * tau / 12) * 0.4, iy + math.sin(i * tau / 12) * 0.4, //
            ix + math.cos(i * tau / 12 + 0.1) * 0.3, iy + math.sin(i * tau / 12 + 0.1) * 0.3,
            ix + math.cos(i * tau / 12) * 0.22, iy + math.sin(i * tau / 12) * 0.22,
          ],
      ], color: ph == 0 ? '#8a1650' : '#9c2414', width: 0.045);
    }
    // the slit narrows when it takes aim
    final slit = b.on('laser') ? 0.06 : 0.12 + 0.02 * b.wave(3);
    shape(p, [
      [ix, iy - 0.4],
      [ix + slit * 2, iy, ix, iy + 0.4],
      [ix - slit * 2, iy, ix, iy - 0.4],
    ]);
    flat(p, outline);
  } else {
    // light falling into a hole
    for (var i = 0; i < 3; i++) {
      ctx.save();
      ctx.translate(ix * r, iy * r);
      ctx.rotate(-b.t * (1.6 + i * 0.8) + i);
      ctx.beginPath();
      ctx.ellipse(0, 0, r * (0.66 - i * 0.13), r * (0.56 - i * 0.11), 0, 0, 4.4);
      ctx.strokeStyle = p.flash ? '#ffffff' : ['#6a2ed0', '#b45cff', '#ffc9f2'][i];
      ctx.lineWidth = r * (0.1 - i * 0.02);
      ctx.lineCap = 'round';
      ctx.stroke();
      ctx.lineCap = 'butt';
      ctx.restore();
    }
    ellipse(ctx, ix * r, iy * r, r * 0.27, r * 0.27);
    flat(p, '#05020a');
  }
  ellipse(ctx, (ix - 0.2) * r, (iy - 0.22) * r, r * 0.1, r * 0.075, -0.5);
  flat(p, 'rgba(255,255,255,0.9)');
  // lids
  if (open < 0.98) {
    final y = 0.9 * open;
    for (final s in [-1.0, 1.0]) {
      shape(p, [
        const [-0.98, 0.0],
        [-0.94, s * 1.0, 0.0, s * 1.02],
        [0.94, s * 1.0, 0.98, 0.0],
        [0.0, s * (y * 1.3 - 0.06), -0.98, 0.0],
      ]);
      paint(p, b.c(_flesh[ph]), -r, r);
    }
  }
}
