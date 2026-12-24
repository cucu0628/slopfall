// Frost Wyrm: a horned serpent, the body one unbroken line of scales behind
// the head. Ice grows out of its back phase by phase.

import 'dart:math' as math;

import 'package:nightfall_sim/nightfall_sim.dart' show wyrmSegmentRadius;

import '../heroes/shared.dart';
import 'pose.dart';

const _scale = ['#5fa6cf', '#4a8fc2', '#3f6fae'], _belly = ['#a5dcf2', '#93cdf0', '#8fb8f0'];

/// [x], [y] is where the head is: the trail lies in world units.
void frostWyrm(BossPose b, double x, double y) {
  final p = b.p, ctx = b.ctx, r = p.r, e = b.e, ph = b.phase;
  final n = e.trail.length ~/ 2;
  double sx(int i) => e.trail[i * 2] - x;
  double sy(int i) => e.trail[i * 2 + 1] - y;
  ctx.beginPath();
  for (var i = n - 1; i >= 1; i--) {
    final sr = wyrmSegmentRadius(r, i);
    ctx.moveTo(sx(i) + sr, sy(i) + sr * 0.75);
    ctx.ellipse(sx(i), sy(i) + sr * 0.75, sr, sr * 0.4, 0, 0, tau);
  }
  ctx.fillStyle = 'rgba(5,3,12,0.34)';
  ctx.fill();
  // the ink around the whole body first, so no segment is cut off
  ctx.beginPath();
  for (var i = n - 1; i >= 1; i--) {
    final sr = wyrmSegmentRadius(r, i) + r * 0.09;
    ctx.moveTo(sx(i) + sr, sy(i));
    ctx.arc(sx(i), sy(i), sr, 0, tau);
  }
  ctx.fillStyle = p.flash ? '#ffffff' : outline;
  ctx.fill();
  for (var i = n - 1; i >= 1; i--) {
    final sr = wyrmSegmentRadius(r, i), cx = sx(i), cy = sy(i);
    final a = math.atan2((i == 1 ? 0 : sy(i - 1)) - cy, (i == 1 ? 0 : sx(i - 1)) - cx);
    ctx.save();
    ctx.translate(cx, cy);
    ctx.rotate(a);
    final q = Pen(ctx, sr, p.flash);
    ellipse(ctx, 0, 0, sr, sr);
    flat(q, b.c(_scale[ph]));
    // the flank away from the light lies in shade
    final low = math.cos(a) >= 0 ? 1.0 : -1.0;
    shape(q, [
      [-1.0, 0.0],
      [-0.9, low * 0.98, 0.0, low],
      [0.9, low * 0.98, 1.0, 0.0],
      [0.0, low * 0.5, -1.0, 0.0],
    ]);
    flat(q, 'rgba(10,6,24,0.34)');
    // the edge of this scale over the next one
    ink(q, const [[-0.16, -0.9, 0.62, -0.5, 0.66, 0.0], [0.66, 0.0, 0.62, 0.5, -0.16, 0.9]], width: 0.11);
    // a ridge along the spine; every third plate is a shard of ice
    if (i % 3 == 0) {
      poly(q, [(0.45, 0.0), (0.0, -0.3), (-0.95 - ph * 0.25, 0.0), (0.0, 0.3)]);
      paint(q, '#dff6ff', -sr * 0.4, sr * 0.4);
    } else {
      poly(q, const [(0.36, 0.0), (0.0, -0.2), (-0.4, 0.0), (0.0, 0.2)]);
      flat(q, b.c(_belly[ph]));
    }
    ctx.restore();
  }

  ctx.rotate(e.ang);
  // horns and frill sweep back
  for (final s in [-1.0, 1.0]) {
    for (final (len, w, off) in [(1.0 + 0.14 * ph, 0.2, 0.46), if (ph > 0) (0.72, 0.16, 0.7), if (ph > 1) (0.6, 0.14, 0.24)]) {
      shape(p, [
        [0.1, s * (off - w)],
        [-0.5, s * (off + 0.12), -0.3 - len, s * (off + 0.5)],
        [-0.6, s * (off + 0.44), 0.06, s * (off + w)],
      ]);
      paint(p, '#e4f4fb', -r, r);
    }
  }
  // lower jaw; opens to breathe
  final gape = b.on('breath') ? 0.16 : (b.on('dive', 2) ? 0.1 : 0.02 + 0.02 * b.wave(3));
  for (final s in [-1.0, 1.0]) {
    shape(p, [
      const [0.3, 0.0],
      [0.5, s * (0.5 + gape), 1.0, s * (0.42 + gape * 1.6)],
      [1.42, s * (0.2 + gape * 1.6)],
      [1.0, s * 0.16, 0.6, s * 0.1],
    ]);
    paint(p, b.c('#3d7499'), -r * 0.5, r * 0.5);
    poly(p, [(1.02, s * (0.3 + gape)), (1.14, s * (0.24 + gape)), (1.1, s * (0.08 + gape * 0.4))]);
    flat(p, '#f2fbff');
  }
  shape(p, const [
    [-0.72, 0.0],
    [-0.72, -0.62, 0.0, -0.74],
    [0.5, -0.7, 0.86, -0.36],
    [1.34, -0.3, 1.5, -0.12],
    [1.56, 0.0, 1.5, 0.12],
    [1.34, 0.3, 0.86, 0.36],
    [0.5, 0.7, 0.0, 0.74],
    [-0.72, 0.62, -0.72, 0.0],
  ]);
  paint(p, b.c(_scale[ph]), -r * 0.75, r * 0.75);
  // brow plates and snout
  poly(p, const [(-0.6, 0.0), (0.0, -0.3), (0.62, -0.12), (1.3, 0.0), (0.62, 0.12), (0.0, 0.3)]);
  paint(p, b.c(_belly[ph]), -r * 0.3, r * 0.3);
  ink(p, const [
    [1.32, -0.14, 1.36, -0.1, 1.38, -0.06], [1.32, 0.14, 1.36, 0.1, 1.38, 0.06], //
    [-0.4, -0.44, -0.2, -0.5, 0.0, -0.46], [-0.4, 0.44, -0.2, 0.5, 0.0, 0.46],
    [-0.5, -0.24, -0.3, -0.3, -0.14, -0.28], [-0.5, 0.24, -0.3, 0.3, -0.14, 0.28],
  ], width: 0.05);
  if (p.flash) return;
  final eye = ['#ffe07a', '#fff3b0', '#ff5aa0'][ph];
  for (final s in [-1.0, 1.0]) {
    poly(p, [(0.24, s * 0.54), (0.62, s * 0.28), (0.72, s * 0.42), (0.46, s * 0.58)]);
    flat(p, outline);
    poly(p, [(0.34, s * 0.5), (0.6, s * 0.34), (0.64, s * 0.42), (0.46, s * 0.52)]);
    flat(p, e.exposed > 0 ? '#5a7a8c' : eye);
  }
  if (b.on('breath') || ph == 2) {
    // frost curling from the nostrils
    for (var i = 0; i < 3; i++) {
      final k = (b.t * 1.4 + i / 3) % 1;
      ellipse(ctx, r * (1.5 + k * 0.7), r * 0.2 * math.sin(i * 2.4 + k * 4), r * (0.05 + k * 0.1), r * (0.05 + k * 0.1));
      flat(p, k > 0.7 ? 'rgba(226,247,255,0.35)' : 'rgba(226,247,255,0.8)');
    }
  }
}
