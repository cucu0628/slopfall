// Things standing on the map, drawn in the ink style of the heroes: stones,
// graves, walls, pillars, trees, torches. Whatever is low (or the foot of
// something tall) is baked into the ground; what rises above the characters
// (crowns, bare branches, pillar shafts) is a sprite drawn over them.

import 'dart:math' as math;
import 'dart:ui' show FilterQuality;

import 'package:nightfall_sim/nightfall_sim.dart';

import 'canvas2d.dart';
import 'heroes/shared.dart' show outline, tau;
import 'sprites.dart' show SpriteBatch, rgba;

/// Tiny decorative RNG (visual only).
double Function() rngFrom(int h) {
  var s = i32(h);
  return () {
    s = i32(imul(s ^ ushr(s, 15), 0x2c1b3c6d) + 0x9e3779b9);
    return u32(s ^ ushr(s, 13)) / 4294967296;
  };
}

const String _snow = '#dcebf8';

/// Fills the current path and inks its outline.
void inked(Ctx2D g, Object color, [double width = 2.2, Object ink = outline]) {
  g.fillStyle = color;
  g.fill();
  g.strokeStyle = ink;
  g.lineWidth = width;
  g.lineJoin = 'round';
  g.stroke();
}

void _path(Ctx2D g, List<(double, double)> pts, [double k = 1]) {
  g.beginPath();
  for (final (i, (x, y)) in pts.indexed) {
    i == 0 ? g.moveTo(x * k, y * k) : g.lineTo(x * k, y * k);
  }
  g.closePath();
}

void _lines(Ctx2D g, List<List<double>> lines, Object color, double width, [double k = 1]) {
  g.strokeStyle = color;
  g.lineWidth = width;
  g.lineCap = 'round';
  g.beginPath();
  for (final l in lines) {
    g.moveTo(l[0] * k, l[1] * k);
    for (var i = 2; i < l.length; i += 2) {
      g.lineTo(l[i] * k, l[i + 1] * k);
    }
  }
  g.stroke();
  g.lineCap = 'butt';
}

/// Path of a lumpy, hand-cut round shape.
void blob(Ctx2D g, double x, double y, double rx, double ry, double Function() r, {int n = 9, double rough = 0.2}) {
  final pts = [
    for (var i = 0; i < n; i++)
      () {
        final a = (i + (r() - 0.5) * 0.5) * tau / n, k = 1 - rough + r() * rough;
        return (x + math.cos(a) * rx * k, y + math.sin(a) * ry * k);
      }(),
  ];
  g.beginPath();
  final (lx, ly) = pts.last;
  final (fx, fy) = pts.first;
  g.moveTo((lx + fx) / 2, (ly + fy) / 2);
  for (var i = 0; i < n; i++) {
    final (px, py) = pts[i];
    final (nx, ny) = pts[(i + 1) % n];
    g.quadraticCurveTo(px, py, (px + nx) / 2, (py + ny) / 2);
  }
  g.closePath();
}

/// A small loose stone: ink, a dark side and a lit top.
void stone(Ctx2D g, double x, double y, double s, String color, double Function() r) {
  final n = 5 + (r() * 3).floor(), turn = r() * tau;
  final pts = [for (var i = 0; i < n; i++) (x + math.cos(turn + i * tau / n) * s * (0.8 + r() * 0.3), y + math.sin(turn + i * tau / n) * s * 0.75 * (0.8 + r() * 0.3))];
  _path(g, pts);
  inked(g, color, math.min(1.8, s * 0.45), rgba(outline, 0.8));
  if (s < 3) return;
  g.fillStyle = 'rgba(214,220,240,0.17)';
  _path(g, [for (final (px, py) in pts) (x + (px - x) * 0.6 - s * 0.14, y + (py - y) * 0.5 - s * 0.24)]);
  g.fill();
}

// ------------------------------------------------------------------ obstacles

double Function() _rngOf(Obstacle o) => rngFrom((o.v * 1e9).floor());

bool _brokenPillar(Obstacle o) => o.v < 0.3;

/// Moonlight comes from the upper left, so shadows fall to the lower right.
/// Stays within r + 20 of the centre: no obstacle is closer to a chunk edge.
void drawObstacleShadow(Ctx2D g, Obstacle o) {
  final r = o.r;
  g.fillStyle = 'rgba(4,3,12,0.42)';
  switch (o.kind) {
    case 'tree':
      blob(g, r * 0.3, r * 0.42, r * 1.4, r * 0.85, _rngOf(o), n: 11);
    case 'wall':
      g.beginPath();
      g.rect(-r + 4, -r + 6, r * 2 + 4, r * 2 + 1);
    case 'pillar':
      _path(g, [(-0.9, 0.5), (0.5, -0.6), (2.05, 0.35), (2.0, 1.1), (0.4, 1.25)], r);
    case 'tomb':
      _path(g, [(-10, 7), (6, -4), (24, 4), (22, 12), (8, 13)]);
    default:
      blob(g, r * 0.24, r * 0.4, r * 1.12, r * 0.8, _rngOf(o));
  }
  g.fill();
}

/// The part of an obstacle that lies below the characters.
void drawObstacleBase(Ctx2D g, Obstacle o, String biome, bool winter) {
  final r = _rngOf(o);
  switch (o.kind) {
    case 'tree':
      _roots(g, o.r, winter ? '#4a4150' : '#3d2c26', r);
      g.beginPath();
      g.moveTo(-o.r * 0.36, o.r * 0.24);
      g.lineTo(-o.r * 0.25, -o.r * 1.1);
      g.lineTo(o.r * 0.25, -o.r * 1.1);
      g.lineTo(o.r * 0.36, o.r * 0.24);
      g.fillStyle = winter ? '#4a4150' : '#3d2c26';
      g.fill();
      _lines(g, [[-0.36, 0.24, -0.25, -1.1], [0.36, 0.24, 0.25, -1.1], [-0.08, 0.2, -0.05, -0.7], [0.13, 0.05, 0.1, -0.9]], outline, 2, o.r);
    case 'deadtree':
      _roots(g, o.r * 0.95, winter ? '#4b4a5e' : '#3b3340', r);
    case 'rock':
      _rock(g, o.r, biome, winter, r);
    case 'pillar':
      _plinth(g, o.r, winter);
      if (_brokenPillar(o)) _stump(g, o.r, winter, r);
    case 'wall':
      _wall(g, o, winter, r);
    case 'tomb':
      _tomb(g, winter, r);
  }
}

void _roots(Ctx2D g, double s, String bark, double Function() r) {
  final roots = [for (var i = 0; i < 6; i++) (i * tau / 6 + (r() - 0.5) * 0.6 + 0.3, 0.75 + r() * 0.4)];
  for (final ink in [true, false]) {
    for (final (a, l) in roots) {
      final c = math.cos(a), n = math.sin(a) * 0.62, w = s * 0.17;
      g.beginPath();
      g.moveTo(-n * w - c * s * 0.1, c * w);
      g.quadraticCurveTo(c * l * s * 0.6 - n * w * 0.6, n * l * s * 0.45 + c * w * 0.6, c * l * s, n * l * s + s * 0.12);
      g.quadraticCurveTo(c * l * s * 0.5 + n * w * 0.6, n * l * s * 0.6 - c * w * 0.6, n * w, -c * w);
      g.closePath();
      if (ink) {
        g.strokeStyle = outline;
        g.lineWidth = 4;
        g.lineJoin = 'round';
        g.stroke();
      } else {
        g.fillStyle = bark;
        g.fill();
      }
    }
  }
}

void _rock(Ctx2D g, double s, String biome, bool winter, double Function() r) {
  final tones = winter ? const ['#93a9c4', '#6c84a3', '#4d6384', '#374a69'] : biome == 'ruins' ? const ['#6d7082', '#50535f', '#3b3c4a', '#292a36'] : const ['#68707a', '#4b525c', '#373c48', '#262833'];
  const n = 8;
  final turn = r() * 0.7;
  // silhouette: sits on its footprint, pushed up at the back
  final rim = [
    for (var i = 0; i < n; i++)
      () {
        final a = turn + i * tau / n, k = 0.92 + r() * 0.2, y = math.sin(a);
        return (math.cos(a) * k, (y < 0 ? y * 1.12 : y * 0.82) * k);
      }(),
  ];
  // an upper plateau; the facets run between it and the rim
  final top = [for (final (x, y) in rim) (x * (0.42 + r() * 0.12) - 0.1, y * 0.4 - 0.34)];
  _path(g, rim, s);
  inked(g, tones[2], 4.4);
  for (var i = 0; i < n; i++) {
    final j = (i + 1) % n;
    final mx = rim[i].$1 + rim[j].$1, my = rim[i].$2 + rim[j].$2;
    final lit = -mx * 0.45 - my * 0.6; // facing the moon
    _path(g, [rim[i], rim[j], top[j], top[i]], s);
    g.fillStyle = tones[lit > 0.55 ? 1 : lit > -0.35 ? 2 : 3];
    g.fill();
  }
  _path(g, top, s);
  g.fillStyle = winter ? _snow : tones[0];
  g.fill();
  _lines(g, [
    for (var i = 0; i < n; i++)
      if (r() < 0.62) [rim[i].$1, rim[i].$2, top[i].$1, top[i].$2],
    [top[0].$1, top[0].$2, top[n - 1].$1, top[n - 1].$2, top[n - 2].$1, top[n - 2].$2],
    [top[2].$1, top[2].$2, top[3].$1, top[3].$2],
    [0.3, 0.05, 0.22, 0.3, 0.36, 0.5],
  ], rgba(outline, 0.75), 1.5, s);
  if (!winter && (biome == 'meadow' || biome == 'forest')) {
    // moss creeping over the shoulder
    g.fillStyle = biome == 'forest' ? '#2f5a45' : '#3f6644';
    blob(g, -s * 0.4, -s * 0.52, s * 0.36, s * 0.2, r, rough: 0.4);
    g.fill();
    blob(g, s * 0.08, -s * 0.24, s * 0.2, s * 0.12, r, rough: 0.4);
    g.fill();
  }
  if (winter) {
    g.fillStyle = _snow;
    blob(g, -s * 0.42, -s * 0.5, s * 0.42, s * 0.24, r);
    g.fill();
  }
  stone(g, s * 0.95, s * 0.62, s * 0.2, tones[2], r);
  stone(g, -s * 0.88, s * 0.72, s * 0.14, tones[1], r);
}

const _pillarNight = ['#7b7890', '#5b586d', '#403d50', '#2c2939'];
const _pillarWinter = ['#a9bdd6', '#7f95b4', '#5a7092', '#40536f'];

/// Cylinder (a drum of a column) from [y0] down to [y1], lit from the left.
void _drum(Ctx2D g, double w, double y0, double y1, List<String> tones, {double lift = 0.34, bool cap = true}) {
  void side(double a, double b, String color) {
    g.fillStyle = color;
    g.fillRect(a, y0, b - a, y1 - y0);
  }

  void body() {
    g.beginPath();
    g.moveTo(-w, y0);
    g.lineTo(-w, y1);
    g.ellipse(0, y1, w, w * lift, 0, math.pi, 0, true);
    g.lineTo(w, y0);
    g.closePath();
  }

  body();
  inked(g, tones[1], 3.6);
  g.save();
  g.clip();
  side(-w, -w * 0.62, tones[2]);
  side(-w * 0.62, -w * 0.1, tones[0]);
  g.fillStyle = tones[2];
  g.fillRect(w * 0.3, y0, w, y1 - y0 + w);
  g.fillStyle = tones[3];
  g.fillRect(w * 0.7, y0, w, y1 - y0 + w);
  // fluting
  _lines(g, [for (final x in [-0.62, -0.1, 0.3, 0.7]) [x * w, y0, x * w, y1 + w * lift]], rgba(outline, 0.55), 1.2);
  g.restore();
  if (!cap) return;
  g.beginPath();
  g.ellipse(0, y0, w, w * lift, 0, 0, tau);
  inked(g, tones[0], 2);
}

void _plinth(Ctx2D g, double s, bool winter) {
  final tones = winter ? _pillarWinter : _pillarNight;
  final x = s * 1.0, y0 = -s * 0.62, y1 = s * 0.48, h = s * 0.42;
  g.beginPath();
  g.rect(-x, y0, x * 2, y1 - y0 + h);
  inked(g, tones[2], 4);
  g.fillStyle = tones[1];
  g.fillRect(-x, y0, x * 2, y1 - y0);
  g.fillStyle = tones[3];
  g.fillRect(x * 0.45, y1, x * 0.55, h);
  _lines(g, [[-x, y1, x, y1], [-x * 0.3, y1, -x * 0.34, y1 + h * 0.6]], outline, 1.6);
  if (winter) {
    g.fillStyle = _snow;
    g.fillRect(-x + 1, y0 + 1, x * 2 - 2, s * 0.24);
    blob(g, -x * 0.7, y1 - 1, x * 0.4, s * 0.16, rngFrom(7));
    g.fill();
  }
}

/// A column snapped off at a slant, with pieces of it lying around.
void _stump(Ctx2D g, double s, bool winter, double Function() r) {
  final tones = winter ? _pillarWinter : _pillarNight;
  // the break rises to one side and shows the paler core of the stone
  final flip = r() < 0.5 ? -1.0 : 1.0;
  double x(double v) => v * flip * s;
  g.save();
  g.beginPath();
  g.moveTo(x(-0.74), s * 0.08);
  g.quadraticCurveTo(0, s * 0.46, x(0.74), s * 0.08);
  for (final (px, py) in const [(0.74, -0.42), (0.5, -0.5), (0.36, -0.78), (0.08, -0.86), (-0.1, -1.2), (-0.4, -1.3), (-0.56, -1.62), (-0.74, -1.5)]) {
    g.lineTo(x(px), py * s);
  }
  g.closePath();
  inked(g, tones[1], 3.6);
  g.clip();
  g.fillStyle = tones[0];
  g.fillRect(-s * 0.6, -s * 2, s * 0.46, s * 3);
  g.fillStyle = tones[2];
  g.fillRect(s * 0.28, -s * 2, s, s * 3);
  _lines(g, [for (final fx in [-0.6, -0.14, 0.28]) [fx, -1.7, fx, 0.4]], rgba(outline, 0.55), 1.2, s);
  g.restore();
  g.beginPath();
  for (final (i, (px, py)) in const [(0.72, -0.42), (0.5, -0.5), (0.36, -0.78), (0.08, -0.86), (-0.1, -1.2), (-0.4, -1.3), (-0.56, -1.62), (-0.72, -1.5), (-0.5, -1.12), (-0.2, -0.94), (0.0, -0.62), (0.34, -0.44)].indexed) {
    i == 0 ? g.moveTo(x(px), py * s) : g.lineTo(x(px), py * s);
  }
  g.closePath();
  inked(g, winter ? _snow : '#918ca8', 1.6);
  for (final (px, y, q) in [(1.16, 0.5, 0.27), (-1.1, 0.74, 0.18), (0.8, 1.02, 0.14)]) {
    stone(g, x(px), y * s, q * s, tones[1], r);
  }
}

/// A piece of wall that has lost its top; drawn after its neighbours, as a
/// notch cut into them.
bool isLowWall(Obstacle o) => o.kind == 'wall' && o.v > 0.82;

double _wallHeight(Obstacle o) => isLowWall(o) ? 8 : 16;

void drawWallOutline(Ctx2D g, Obstacle o) {
  g.beginPath();
  g.rect(-o.r, -o.r - _wallHeight(o), o.r * 2, o.r * 2 + _wallHeight(o));
  g.strokeStyle = outline;
  g.lineWidth = 4.4;
  g.lineJoin = 'round';
  g.stroke();
}

void _wall(Ctx2D g, Obstacle o, bool winter, double Function() r) {
  final tones = winter ? const ['#8ea4c0', '#5b7090', '#3f5271'] : const ['#62607a', '#444256', '#302e3f'];
  final s = o.r, h = _wallHeight(o);
  final y0 = -s - h, y1 = s - h; // the top face, lifted by the height
  g.fillStyle = tones[1];
  g.fillRect(-s, y1, s * 2, h);
  // front: courses of brick
  g.save();
  g.beginPath();
  g.rect(-s, y1, s * 2, h);
  g.clip();
  for (var row = 0, y = y1; y < s; row++, y += 8) {
    for (var x = -s + (row.isOdd ? -8 : 0); x < s; x += 16) {
      final k = r();
      if (k < 0.55) {
        g.fillStyle = k < 0.25 ? tones[2] : rgba(tones[0], 0.4);
        g.fillRect(x, y, 16, 8);
      }
      _lines(g, [[x, y, x, y + 8]], rgba(outline, 0.75), 1.2);
    }
    _lines(g, [[-s, y + 8, s, y + 8]], rgba(outline, 0.75), 1.2);
  }
  g.restore();
  g.fillStyle = 'rgba(6,4,14,0.34)';
  g.fillRect(-s, s - 4, s * 2, 4);
  // capstones: a lit rim, a joint to the next piece, chips and cracks
  g.fillStyle = winter ? '#c6d9ec' : tones[0];
  g.fillRect(-s, y0, s * 2, s * 2);
  g.fillStyle = winter ? _snow : '#777490';
  g.fillRect(-s, y0, s * 2, 3);
  if (r() < 0.5) {
    g.fillStyle = rgba(outline, 0.13);
    g.fillRect(-s, y0 + 3, s * 2, s * 2 - 3);
  }
  _lines(g, [[-s, y1, s, y1], if (isLowWall(o)) ...[[-s, y0, -s, y1], [s, y0, s, y1]]], outline, 1.7);
  final k = (o.v - 0.5) * s;
  _lines(g, [[k, y0 + 1, k + 1, y1 - 1], [-s, (y0 + y1) / 2 + 1, k, (y0 + y1) / 2]], rgba(outline, winter ? 0.35 : 0.6), 1.3);
  g.fillStyle = rgba(outline, 0.8);
  if (r() < 0.6) {
    _path(g, [(k + 4, y1 + 0.5), (k + 6, y1 - 4), (k + 10, y1 - 3), (k + 11, y1 + 0.5)]);
    g.fill();
  }
  if (winter) {
    // a blanket of snow hanging over the front edge
    g.fillStyle = _snow;
    g.fillRect(-s, y0, s * 2, y1 - y0 - 2);
    g.beginPath();
    g.moveTo(-s, y1 - 4);
    for (var i = 0; i < 4; i++) {
      final x = -s + i * s / 2;
      g.quadraticCurveTo(x + s / 4, y1 + 2 + r() * 8, x + s / 2, y1 - 1);
    }
    g.lineTo(s, y1 - 4);
    g.closePath();
    g.fill();
    g.fillStyle = 'rgba(96,130,170,0.32)';
    blob(g, (r() - 0.5) * s, y0 + s * (0.6 + r() * 0.8), s * (0.4 + r() * 0.4), 3, r, rough: 0.4);
    g.fill();
  } else if (o.v > 0.6) {
    g.fillStyle = 'rgba(62,100,76,0.75)';
    blob(g, -s * 0.4, y1, s * 0.5, 5, r, rough: 0.45);
    g.fill();
  }
}

void _tomb(Ctx2D g, bool winter, double Function() r) {
  final face = winter ? '#7288a9' : '#5d5872', side = winter ? '#465a7b' : '#38334a', lit = winter ? '#a6bad5' : '#827b9a';
  // the grave itself: a mound of turned earth
  blob(g, 0, 15, 12, 8, r, n: 10);
  inked(g, winter ? '#8fa6c2' : '#332a32', 1.8, rgba(outline, 0.7));
  _lines(g, [[-6, 14, -2, 13], [1, 17, 6, 16], [-4, 19, 0, 19]], winter ? 'rgba(235,245,255,0.8)' : 'rgba(128,104,104,0.5)', 1.4);
  final kind = (r() * 5).floor();
  g.save();
  g.rotate((r() - 0.5) * 0.22);
  void shape() {
    g.beginPath();
    switch (kind) {
      case 0: // round slab
        g.moveTo(-10, 9);
        g.lineTo(-10, -10);
        g.quadraticCurveTo(-9, -21, 0, -21);
        g.quadraticCurveTo(9, -21, 10, -10);
        g.lineTo(10, 9);
      case 1: // pointed slab
        g.moveTo(-10, 9);
        g.lineTo(-10, -9);
        g.quadraticCurveTo(-8, -17, 0, -23);
        g.quadraticCurveTo(8, -17, 10, -9);
        g.lineTo(10, 9);
      case 2: // snapped slab
        for (final (i, (x, y)) in [(-10.0, 9.0), (-10.0, -12.0), (-6.0, -14.0), (-3.0, -8.0), (1.0, -10.0), (4.0, -4.0), (10.0, -6.0), (10.0, 9.0)].indexed) {
          i == 0 ? g.moveTo(x, y) : g.lineTo(x, y);
        }
      default: // cross
        for (final (i, (x, y)) in [(-4.0, 9.0), (-4.0, -7.0), (-11.0, -6.0), (-11.0, -13.0), (-4.0, -13.0), (-3.5, -23.0), (3.5, -23.0), (4.0, -13.0), (11.0, -13.0), (11.0, -6.0), (4.0, -7.0), (4.0, 9.0)].indexed) {
          i == 0 ? g.moveTo(x, y) : g.lineTo(x, y);
        }
    }
    g.closePath();
  }

  // thickness on the side away from the moon
  g.save();
  g.translate(3.2, -0.6);
  shape();
  inked(g, side, 3);
  g.restore();
  shape();
  inked(g, face, 2.2);
  g.save();
  g.clip();
  g.fillStyle = lit;
  g.fillRect(-12, -26, kind > 2 ? 9.6 : 4.4, 40);
  g.fillStyle = 'rgba(8,5,20,0.3)';
  g.fillRect(-12, 3, 26, 8);
  g.restore();
  if (kind < 2) {
    _lines(g, [[0, -15, 0, -3], [-4, -11, 4, -11]], outline, 1.9);
    _lines(g, [[-5, 1, 4, 1], [5, -8, 7, -3, 5, 1]], rgba(outline, 0.6), 1.2);
  } else if (kind == 2) {
    _lines(g, [[-5, -2, 5, -1], [-5, 2, 3, 2.6]], rgba(outline, 0.7), 1.3);
    stone(g, 14, 9, 4, face, r);
  } else {
    if (kind == 4) {
      g.beginPath();
      g.arc(0, -10, 7.4, 0, tau);
      g.strokeStyle = outline;
      g.lineWidth = 4.6;
      g.stroke();
      g.strokeStyle = face;
      g.lineWidth = 1.8;
      g.stroke();
    }
    _lines(g, [[0, 0, 1, 4], [-1, -18, 0, -14]], rgba(outline, 0.7), 1.3);
  }
  if (winter) {
    g.fillStyle = _snow;
    for (final (x, y, w) in switch (kind) { 2 => [(-7.0, -13.0, 4.0), (6.0, -5.5, 5.0)], > 2 => [(0.0, -23.0, 4.6), (-8.0, -13.0, 4.0), (8.0, -13.0, 4.0)], _ => [(0.0, -20.5, 7.5)] }) {
      g.beginPath();
      g.ellipse(x, y, w, 2.8, 0, 0, tau);
      g.strokeStyle = outline;
      g.lineWidth = 2;
      g.stroke();
      g.fill();
    }
  }
  g.restore();
}

// ------------------------------------------------------------------ overhead

/// Obstacle kinds with a part above the characters.
bool hasOverhead(Obstacle o) => o.kind == 'tree' || o.kind == 'deadtree' || (o.kind == 'pillar' && !_brokenPillar(o));

/// Sprites are drawn for an obstacle of this radius and scaled to the others.
const double _refR = 24;

/// Sprite space around the foot of the obstacle, in units of its radius.
const double _spriteW = 4.4, _spriteUp = 4.6, _spriteDown = 0.5;

/// Tall parts, packed into a single atlas and flushed in one drawRawAtlas call
/// instead of 30-60 individual drawImage / save / restore calls per frame.
class OverheadSprites {
  static const _kinds = ['pine0', 'pine1', 'pine2', 'leaf0', 'leaf1', 'leaf2', 'leaf3', 'dead0', 'dead1', 'dead2', 'pillar'];
  static const int _cols = 4;
  static const int _rows = 3;
  static const double _cellW = _spriteW * _refR;
  static const double _cellH = (_spriteUp + _spriteDown) * _refR;
  static const double _footToCenter = (_spriteUp - _spriteDown) / 2; // in units of o.r
  static const double _pad = 2;

  SpriteBatch? _batch;
  bool _winter = false;
  double _res = 0;

  void _ensure(bool winter, double res) {
    final k = (res * 1.1).clamp(0.75, 1.6);
    if (_batch != null && _winter == winter && (_res - k).abs() < 0.01) return;
    clear();
    _winter = winter;
    _res = k;
    final stepW = _cellW + _pad, stepH = _cellH + _pad;
    final w = (_cols * stepW * k).ceil(), h = (_rows * stepH * k).ceil();
    final img = offscreen(w, h, (g) {
      g.scale(k, k);
      for (var i = 0; i < _kinds.length; i++) {
        final kind = _kinds[i];
        final col = i % _cols, row = i ~/ _cols;
        g.save();
        g.translate(col * stepW + _spriteW / 2 * _refR, row * stepH + _spriteUp * _refR);
        final v = int.tryParse(kind[kind.length - 1]) ?? 0;
        final r = rngFrom(hash(977, v, kind.length, 5));
        switch (kind[0]) {
          case 'l':
            _crown(g, winter, r);
          case 'd':
            _deadTree(g, winter, r);
          default:
            kind.startsWith('pine') ? _pine(g, winter, r) : _shaft(g, winter);
        }
        g.restore();
      }
    });
    _batch = SpriteBatch(img, tinted: true);
  }

  /// Adds one overhead obstacle to the batch. [alpha] fades trees when the
  /// player walks behind them; [sway] leans around the foot.
  void add(Obstacle o, String biome, bool winter, double res, double sway, double alpha) {
    _ensure(winter, res);
    final look = (o.v * 9973).floor();
    final idx = switch (o.kind) {
      'tree' => biome == 'forest' && look % 5 < 3 ? look % 3 : 3 + look % 4,
      'deadtree' => 7 + look % 3,
      _ => 10,
    };
    final col = idx % _cols, row = idx ~/ _cols;
    final k = _res;
    final stepW = _cellW + _pad, stepH = _cellH + _pad;
    final s = o.r;
    final cosA = sway == 0 ? 1.0 : math.cos(sway);
    final sinA = sway == 0 ? 0.0 : math.sin(sway);
    // Rotate around the foot (o.x, o.y) by offsetting the sprite centre.
    final cx = o.x + sinA * _footToCenter * s;
    final cy = o.y - cosA * _footToCenter * s;
    final tint = alpha >= 0.99 ? 0xffffffff : (((alpha * 255).round().clamp(0, 255) << 24) | 0xffffff);
    _batch!.add(
      col * stepW * k,
      row * stepH * k,
      _cellW * k,
      _cellH * k,
      cx,
      cy,
      s / (_refR * k),
      color: tint,
      cos: cosA,
      sin: sinA,
    );
  }

  void flush(Ctx2D ctx) => _batch?.flush(ctx.canvas, quality: FilterQuality.low);

  /// Makes the atlas during preparation; returns false once ready.
  bool prepare(bool winter, double res) {
    final k = (res * 1.1).clamp(0.75, 1.6);
    if (_batch != null && _winter == winter && (_res - k).abs() < 0.01) return false;
    _ensure(winter, res);
    return true;
  }

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}

/// Round clump of foliage with a scalloped, leafy edge.
void _clump(Ctx2D g, double x, double y, double s, double Function() r) {
  final n = 7 + (s / 5).floor(), turn = r() * tau;
  g.beginPath();
  for (var i = 0; i <= n; i++) {
    final a = turn + i * tau / n, b = a - tau / n * 0.4;
    final px = x + math.cos(a) * s, py = y + math.sin(a) * s * 0.88;
    if (i == 0) {
      g.moveTo(px, py);
    } else {
      g.quadraticCurveTo(x + math.cos(b) * s * 1.32, y + math.sin(b) * s * 1.18, px, py);
    }
  }
  g.closePath();
}

void _crown(Ctx2D g, bool winter, double Function() r) {
  const s = _refR;
  final tones = winter ? const ['#1c3850', '#335a75', '#8db6cf', _snow] : const ['#10231d', '#1c3a2c', '#2b553b', '#43744a'];
  final clumps = [
    for (var i = 0; i < 8; i++)
      () {
        final a = i * tau / 8 + (r() - 0.5) * 0.4;
        return (math.cos(a) * s * 0.95, -s * 1.5 + math.sin(a) * s * 0.72, s * (0.5 + r() * 0.16));
      }(),
    (0.0, -s * 1.55, s * 0.85),
  ];
  // all outlines first, so only the silhouette of the crown is inked
  for (final ink in [true, false]) {
    final q = rngFrom(11);
    for (final (x, y, c) in clumps) {
      _clump(g, x, y, c, q);
      if (ink) {
        g.strokeStyle = outline;
        g.lineWidth = 5;
        g.stroke();
      } else {
        g.fillStyle = tones[0];
        g.fill();
      }
    }
  }
  final back = [...clumps]..sort((a, b) => a.$2.compareTo(b.$2));
  for (final (x, y, c) in back) {
    g.fillStyle = tones[1];
    _clump(g, x - s * 0.09, y - s * 0.13, c * 0.8, r);
    g.fill();
  }
  for (final (x, y, c) in back) {
    if (x > s * 0.6 || y > -s * 1.1) continue;
    g.fillStyle = tones[2];
    _clump(g, x - s * 0.17, y - s * 0.24, c * 0.52, r);
    g.fill();
    if (x > s * 0.3 || y > -s * 1.4) continue;
    g.fillStyle = tones[3];
    _clump(g, x - s * 0.22, y - s * 0.32, c * (winter ? 0.42 : 0.24), r);
    g.fill();
  }
  // pen marks for leaves in the shade
  final marks = <List<double>>[];
  for (var i = 0; i < 26; i++) {
    final a = r() * tau, d = math.sqrt(r()) * 1.25, x = math.cos(a) * d * s, y = -s * 1.45 + math.sin(a) * d * s * 0.8;
    marks.add([x - 2.4, y - 0.6, x, y + 1.2, x + 2.4, y - 0.6]);
  }
  _lines(g, marks, rgba(outline, 0.5), 1.2);
}

void _pine(Ctx2D g, bool winter, double Function() r) {
  const s = _refR;
  final tones = winter ? const ['#1b3a4c', '#2f5a70', '#5a8ba3'] : const ['#0f2621', '#1a3f34', '#2b5f4a'];
  const tiers = 4;
  for (var i = 0; i < tiers; i++) {
    final k = i / (tiers - 1);
    final w = s * (1.42 - k * 0.72), y = -s * (0.62 + i * 0.78), h = s * (1.55 - k * 0.2);
    const n = 7;
    // a skirt of drooping boughs
    final hem = <(double, double)>[];
    for (var j = 0; j <= n * 2; j++) {
      final t = j / (n * 2) * 2 - 1, tip = j.isEven;
      hem.add((t * w * (tip ? 1.0 : 0.9), y - t.abs() * s * 0.2 + (tip ? s * 0.16 : -s * 0.08) + (r() - 0.5) * s * 0.1));
    }
    final top = (0.0, y - h);
    _path(g, [top, (-w * 0.42, y - h * 0.42), ...hem, (w * 0.42, y - h * 0.42)]);
    inked(g, tones[0], 3);
    g.save();
    g.clip();
    // lit from the left in two flat steps
    _path(g, [top, (-w * 1.1, y + s * 0.3), (-w * 0.02, y + s * 0.02), (w * 0.12, y - h * 0.5)]);
    g.fillStyle = tones[1];
    g.fill();
    _path(g, [top, (-w * 1.1, y + s * 0.1), (-w * 0.6, y - s * 0.12), (-w * 0.12, y - h * 0.55)]);
    g.fillStyle = tones[2];
    g.fill();
    // the bough above leaves this one in shadow
    if (i < tiers - 1) {
      g.fillStyle = 'rgba(5,4,14,0.36)';
      g.beginPath();
      g.ellipse(0, y - s * 0.72, w * 0.72, s * 0.3, 0, 0, tau);
      g.fill();
    }
    g.restore();
    _lines(g, [for (var j = 2; j < n * 2; j += 3) [hem[j].$1 * 0.9, hem[j].$2 - s * 0.14, hem[j].$1 * 0.72, hem[j].$2 - s * 0.42]], rgba(outline, 0.6), 1.3);
    if (winter) {
      g.fillStyle = _snow;
      for (final (t, q) in [(-0.62, 0.3), (-0.1, 0.24), (0.5, 0.26)]) {
        blob(g, t * w, y - t.abs() * s * 0.2 - s * 0.14, w * q, s * 0.13, r);
        g.fill();
      }
      if (i == tiers - 1) {
        _path(g, [top, (-w * 0.36, y - h * 0.48), (-w * 0.08, y - h * 0.4), (w * 0.1, y - h * 0.55), (w * 0.3, y - h * 0.5)]);
        g.fill();
      }
    }
  }
}

void _deadTree(Ctx2D g, bool winter, double Function() r) {
  const s = _refR;
  final limbs = <List<(double, double)>>[];
  final ridges = <List<double>>[];
  void limb(double x, double y, double len, double a, double th, int depth) {
    final bend = (r() - 0.5) * 0.7;
    final mx = x + math.cos(a) * len * 0.55, my = y + math.sin(a) * len * 0.55;
    final ex = mx + math.cos(a + bend) * len * 0.5, ey = my + math.sin(a + bend) * len * 0.5;
    final nx = -math.sin(a) * th, ny = math.cos(a) * th;
    limbs.add([(x + nx, y + ny), (mx + nx * 0.72, my + ny * 0.72), (ex + nx * 0.35, ey + ny * 0.35), (ex - nx * 0.35, ey - ny * 0.35), (mx - nx * 0.72, my - ny * 0.72), (x - nx, y - ny)]);
    // the upper left edge catches the moon (or the snow)
    final up = ny * 0.8 + nx < 0 ? 1.0 : -1.0;
    if (th > 1.2) ridges.add([x + nx * up * 0.5, y + ny * up * 0.5, mx + nx * up * 0.4, my + ny * up * 0.4, ex + nx * up * 0.15, ey + ny * up * 0.15]);
    if (depth == 0) return;
    for (final side in [-1.0, 1.0]) {
      limb(ex, ey, len * (0.6 + r() * 0.25), a + bend + side * (0.35 + r() * 0.5), th * 0.52, depth - 1);
    }
  }

  limb(0, s * 0.18, s * 1.5, -math.pi / 2 + (r() - 0.5) * 0.24, s * 0.3, 3);
  limb(0, -s * 0.7, s * 0.85, -math.pi / 2 + (r() < 0.5 ? -1 : 1) * 0.95, s * 0.14, 2);
  for (final ink in [true, false]) {
    for (final l in limbs) {
      _path(g, l);
      if (ink) {
        g.strokeStyle = outline;
        g.lineWidth = 3.6;
        g.lineJoin = 'round';
        g.stroke();
      } else {
        g.fillStyle = winter ? '#4b4a5e' : '#3b3340';
        g.fill();
      }
    }
  }
  _lines(g, ridges, winter ? _snow : '#6b5f74', winter ? 2.2 : 1.5);
  // a knot hole
  g.fillStyle = outline;
  g.beginPath();
  g.ellipse(s * 0.03, -s * 0.38, s * 0.09, s * 0.15, 0.2, 0, tau);
  g.fill();
}

void _shaft(Ctx2D g, bool winter) {
  const s = _refR;
  final tones = winter ? _pillarWinter : _pillarNight;
  _drum(g, s * 0.74, -s * 2.0, s * 0.02, tones, cap: false);
  // joints between the drums, and a crack
  g.strokeStyle = rgba(outline, 0.8);
  g.lineWidth = 1.5;
  for (final y in [-0.66, -1.34]) {
    g.beginPath();
    g.ellipse(0, y * s, s * 0.74, s * 0.24, 0, 0.1, math.pi - 0.1);
    g.stroke();
  }
  _lines(g, [[0.12, -1.9, 0.02, -1.62, 0.2, -1.4, 0.1, -1.1], [-0.5, -0.5, -0.36, -0.28]], outline, 1.5, s);
  // square capital
  final x = s * 0.98;
  g.beginPath();
  g.rect(-x, -s * 2.62, x * 2, s * 0.98);
  inked(g, tones[1], 3.6);
  g.fillStyle = tones[2];
  g.fillRect(-x, -s * 1.94, x * 2, s * 0.3);
  g.fillStyle = tones[3];
  g.fillRect(x * 0.45, -s * 1.94, x * 0.55, s * 0.3);
  g.fillStyle = winter ? _snow : tones[0];
  g.fillRect(-x + 1.2, -s * 2.62 + 1.2, x * 2 - 2.4, s * 0.62);
  _lines(g, [[-x, -s * 1.94, x, -s * 1.94]], outline, 1.7);
  if (!winter) _lines(g, [[s * 0.2, -s * 2.58, s * 0.34, -s * 2.3, s * 0.2, -s * 1.98]], rgba(outline, 0.7), 1.4);
}

// ------------------------------------------------------------------ lights

/// Iron brazier on three legs. The flame is drawn live on top.
void drawTorchBody(Ctx2D g, bool winter) {
  g.fillStyle = 'rgba(4,3,12,0.45)';
  g.beginPath();
  g.ellipse(3, 5, 14, 6, 0, 0, tau);
  g.fill();
  final legs = [[-6.0, -12.0, -10.0, 5.0], [6.0, -12.0, 10.0, 5.0], [0.0, -10.0, 0.0, 8.0]];
  _lines(g, legs, outline, 5);
  _lines(g, legs, winter ? '#5a6985' : '#4a4358', 2);
  _path(g, [(-12, -21), (12, -21), (8, -10), (-8, -10)]);
  inked(g, winter ? '#4d5b77' : '#3a3446', 2.4);
  _path(g, [(-10, -19), (-4, -19), (-4, -11), (-7, -11)]);
  g.fillStyle = winter ? '#8397b5' : '#69607b';
  g.fill();
  g.beginPath();
  g.ellipse(0, -21, 12, 3.6, 0, 0, tau);
  inked(g, '#7a2f1a', 2.2);
}

const _candles = [(-9.0, 0.0, 9.0), (0.0, 5.0, 13.0), (8.0, -1.0, 6.0)];

void drawCandleBodies(Ctx2D g, bool winter) {
  g.fillStyle = 'rgba(4,3,12,0.4)';
  g.beginPath();
  g.ellipse(1, 4, 17, 6, 0, 0, tau);
  g.fill();
  for (final (x, y, h) in _candles) {
    g.beginPath();
    g.moveTo(x - 2.6, y - h);
    g.lineTo(x - 2.8, y);
    g.quadraticCurveTo(x, y + 2.6, x + 4, y + 0.8);
    g.lineTo(x + 2.6, y - 1);
    g.lineTo(x + 2.6, y - h);
    g.closePath();
    inked(g, '#c9b896', 1.8);
    g.fillStyle = 'rgba(40,20,40,0.3)';
    g.fillRect(x + 0.7, y - h + 1, 1.7, h - 1);
  }
}

/// A paper-cut flame: three flat tongues inside each other. [w] and [h] are
/// the size of the outer one, [bend] pushes its tip sideways.
void _flame(Ctx2D g, double x, double y, double w, double h, double bend) {
  for (final (k, color) in const [(1.0, '#d9502a'), (0.7, '#ff9f3f'), (0.38, '#ffeab8')]) {
    final hh = h * k, ww = w * k;
    g.fillStyle = color;
    g.beginPath();
    g.moveTo(x, y);
    g.quadraticCurveTo(x - ww, y - hh * 0.12, x - ww * 0.62, y - hh * 0.46);
    g.quadraticCurveTo(x - ww * 0.3, y - hh * 0.72, x + bend * k, y - hh);
    g.quadraticCurveTo(x + ww * 0.34, y - hh * 0.62, x + ww * 0.66, y - hh * 0.4);
    g.quadraticCurveTo(x + ww, y - hh * 0.1, x, y);
    g.fill();
  }
}

/// The moving part of a torch or a group of candles.
void drawFlames(Ctx2D g, Decor d, double t) {
  final flick = math.sin(t * 13 + d.v * 50) * 0.6 + math.sin(t * 7.3 + d.v * 20) * 0.4;
  if (d.kind == 'torch') {
    final bend = math.sin(t * 5 + d.v * 30) * 4;
    _flame(g, d.x - 5, d.y - 20, 5, 14 - flick * 3, bend * 0.7 - 1);
    _flame(g, d.x + 5, d.y - 20, 5, 13 + flick * 3, bend * 0.7 + 1);
    _flame(g, d.x, d.y - 19, 8.5, 26 + flick * 3.5, bend);
  } else {
    for (final (i, (x, y, h)) in _candles.indexed) {
      _flame(g, d.x + x, d.y + y - h, 2.6, 8 + math.sin(t * 9 + d.v * 40 + i * 2) * 1.2, math.sin(t * 4 + i + d.v * 9) * 1.2);
    }
  }
}

/// Pre-rendered animated flames for torches and candles, flushed in a single
/// drawRawAtlas call (replaces ~63 bezier Path fills per frame).
class FlameBatch {
  static const int _frames = 6;
  static const double _cellW = 36, _cellH = 56, _res = 2;
  // Torch origin sits at (18, 52) inside row 0; candles origin at (18, 42) in row 1.
  static const double _torchOy = -24, _candleOy = -14;

  SpriteBatch? _batch;

  SpriteBatch _build() => SpriteBatch(
        offscreen((_frames * _cellW * _res).ceil(), (2 * _cellH * _res).ceil(), (g) {
          g.scale(_res, _res);
          for (var f = 0; f < _frames; f++) {
            final t = f * tau / (_frames * 5);
            drawFlames(g, Decor((f + 0.5) * _cellW, _cellH / 2 - _torchOy, 'torch', 0, 10), t);
            drawFlames(g, Decor((f + 0.5) * _cellW, _cellH * 1.5 - _candleOy, 'candles', 0, 10), t);
          }
        }),
      );

  void add(Decor d, double t) {
    final b = _batch ??= _build();
    final f = ((t * 5 + d.v * 11) / tau * _frames).floor() % _frames;
    final torch = d.kind == 'torch';
    b.add(
      f * _cellW * _res,
      (torch ? 0 : _cellH) * _res,
      _cellW * _res,
      _cellH * _res,
      d.x,
      d.y + (torch ? _torchOy : _candleOy),
      1 / _res,
    );
  }

  void flush(Ctx2D ctx) => _batch?.flush(ctx.canvas, quality: FilterQuality.low);

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}
