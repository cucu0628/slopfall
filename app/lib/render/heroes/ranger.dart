// Ranger: deep hood over a masked face, torn cloak, quiver, recurve bow.

import 'shared.dart';

const _cloth = '#3f7341', _dark = '#2a4f30', _leather = '#6a4629';

void ranger(Pen p, double walk, double a, double ly) {
  final ctx = p.ctx, r = p.r;
  // quiver
  held(p, -r * 0.45, r * 0.2, -0.5, () {
    for (final (x, y) in [(-0.13, -1.12), (0.0, -1.24), (0.12, -1.06)]) {
      ink(p, [
        [x, -0.7, x, y + 0.1, x, y],
      ], color: '#9c7a4c', width: 0.05);
      poly(p, [(x - 0.07, y), (x + 0.01, y - 0.1), (x + 0.08, y), (x + 0.07, y + 0.22), (x, y + 0.15), (x - 0.07, y + 0.22)]);
      paint(p, '#d8dcc0', (y - 0.1) * r, (y + 0.2) * r);
    }
    ctx.beginPath();
    ctx.roundRect(-r * 0.19, -r * 0.78, r * 0.38, r * 1.12, r * 0.08);
    paint(p, _leather, -r * 0.78, r * 0.35);
    ctx.beginPath();
    ctx.rect(-r * 0.19, -r * 0.66, r * 0.38, r * 0.09);
    flat(p, '#c79a52');
  });
  // torn cloak
  ctx.beginPath();
  ctx.moveTo(-r * 0.36, -r * 0.05);
  ctx.quadraticCurveTo(-r * 0.92, r * 0.4, -r * 1.02, r * 0.98);
  for (final (x, y) in [(-0.8, 0.84), (-0.7, 1.08), (-0.46, 0.88), (-0.28, 1.04), (0.1, 0.82)]) {
    ctx.lineTo(x * r, y * r);
  }
  ctx.closePath();
  paint(p, _dark, 0, r * 1.05);
  feet(p, walk, '#523821');
  roundBody(ctx, r, -r * 0.05, r * 0.86, r * 0.92, r * 1.08);
  paint(p, '#56683f', -r * 0.05, r * 0.88);
  // chest strap, belt, dagger, tunic hem
  poly(p, const [(-0.4, 0.0), (-0.24, -0.02), (0.44, 0.38), (0.42, 0.5), (0.34, 0.5)]);
  flat(p, _leather);
  ctx.beginPath();
  ctx.rect(-r * 0.51, r * 0.42, r * 1.03, r * 0.12);
  flat(p, '#4b3120');
  ctx.beginPath();
  ctx.rect(r * 0.08, r * 0.4, r * 0.16, r * 0.16);
  flat(p, '#c79a52');
  ink(p, const [
    [-0.4, 0.0, 0.0, 0.2, 0.34, 0.5],
    [-0.2, 0.6, -0.22, 0.7, -0.22, 0.84],
    [0.3, 0.6, 0.33, 0.7, 0.34, 0.82],
  ], width: 0.045);
  // hood: a peak falling back, a dark mouth, a face half masked
  ctx.beginPath();
  ctx.moveTo(-r * 0.62, -r * 0.2);
  ctx.quadraticCurveTo(-r * 0.86, -r * 0.7, -r * 0.62, -r * 1.0);
  ctx.quadraticCurveTo(-r * 0.86, -r * 1.12, -r * 1.02, -r * 1.02);
  ctx.quadraticCurveTo(-r * 0.76, -r * 1.42, -r * 0.2, -r * 1.24);
  ctx.quadraticCurveTo(r * 0.56, -r * 1.16, r * 0.7, -r * 0.5);
  ctx.quadraticCurveTo(r * 0.72, -r * 0.12, r * 0.42, r * 0.06);
  ctx.quadraticCurveTo(-r * 0.2, r * 0.2, -r * 0.62, -r * 0.2);
  ctx.closePath();
  paint(p, _cloth, -r * 1.3, r * 0.12);
  ink(p, const [
    [-0.56, -0.96, -0.42, -0.98, -0.3, -0.92],
    [-0.52, -0.3, -0.42, -0.5, -0.44, -0.72],
  ]);
  ctx.beginPath();
  ctx.moveTo(-r * 0.2, -r * 0.4);
  ctx.quadraticCurveTo(-r * 0.12, -r * 0.94, r * 0.3, -r * 0.94);
  ctx.quadraticCurveTo(r * 0.62, -r * 0.8, r * 0.6, -r * 0.42);
  ctx.quadraticCurveTo(r * 0.5, -r * 0.06, r * 0.2, -r * 0.04);
  ctx.quadraticCurveTo(-r * 0.14, -r * 0.1, -r * 0.2, -r * 0.4);
  ctx.closePath();
  flat(p, '#15130f');
  ctx.beginPath();
  ctx.ellipse(r * 0.24, -r * 0.42, r * 0.33, r * 0.25, 0, 0, tau);
  flat(p, '#c8966f');
  // shadow of the hood across the brow
  poly(p, const [(-0.14, -0.74), (0.6, -0.74), (0.6, -0.55), (0.2, -0.5), (-0.12, -0.56)]);
  flat(p, '#15130f');
  eyes(p, r * 0.06, -r * 0.44, ly * 0.6, '#1d1a14');
  // mask
  ctx.beginPath();
  ctx.moveTo(-r * 0.16, -r * 0.33);
  ctx.quadraticCurveTo(r * 0.24, -r * 0.2, r * 0.6, -r * 0.35);
  ctx.quadraticCurveTo(r * 0.54, r * 0.02, r * 0.24, r * 0.06);
  ctx.quadraticCurveTo(-r * 0.12, 0, -r * 0.16, -r * 0.33);
  ctx.closePath();
  paint(p, '#8c3d2f', -r * 0.34, r * 0.06);
  // bow: recurve limbs, bound grip, an arrow on the string
  held(p, r * 0.7, r * 0.3, a, () {
    void limbs() {
      ctx.beginPath();
      ctx.moveTo(-r * 0.12, -r * 1.02);
      ctx.quadraticCurveTo(r * 0.02, -r * 0.92, r * 0.02, -r * 0.84);
      ctx.quadraticCurveTo(r * 0.52, -r * 0.5, r * 0.36, 0);
      ctx.quadraticCurveTo(r * 0.52, r * 0.5, r * 0.02, r * 0.84);
      ctx.quadraticCurveTo(r * 0.02, r * 0.92, -r * 0.12, r * 1.02);
      ctx.stroke();
    }

    ink(p, const [
      [0.0, -0.86, -0.08, -0.4, -0.12, 0.0],
      [-0.12, 0.0, -0.08, 0.4, 0.0, 0.86],
    ], color: 'rgba(226,222,206,0.85)', width: 0.045);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.strokeStyle = p.flash ? '#fff' : outline;
    ctx.lineWidth = r * 0.25;
    limbs();
    ctx.strokeStyle = p.flash ? '#fff' : '#8d5f33';
    ctx.lineWidth = r * 0.13;
    limbs();
    ctx.lineCap = 'butt';
    ctx.beginPath();
    ctx.rect(r * 0.3, -r * 0.15, r * 0.15, r * 0.3);
    flat(p, '#d2b27a');
    ink(p, const [
      [-0.12, 0.0, 0.3, 0.0, 0.78, 0.0],
    ], color: outline, width: 0.13);
    ink(p, const [
      [-0.12, 0.0, 0.3, 0.0, 0.78, 0.0],
    ], color: '#c9a878', width: 0.055);
    poly(p, const [(0.74, -0.1), (1.0, 0.0), (0.74, 0.1)]);
    paint(p, '#dfe6f2', -r * 0.1, r * 0.1);
  });
  hand(p, r * 0.6, r * 0.32, '#c8966f');
}
