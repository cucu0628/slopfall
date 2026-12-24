// The drawing behind the chest screen: the chest lands, strains, bursts open
// and a slot machine rises out of it. Everything is a function of the time
// [t], so skipping is only a jump to a later moment.

import 'dart:math' as math;

import 'package:flutter/material.dart' show Animation, Canvas, CustomPainter, Offset, Rect, Size;
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart';
import '../../render/chest_art.dart';
import '../../render/glyphs.dart';
import '../../render/heroes/shared.dart' show ellipse, outline, tau;
import '../../render/hud_ink.dart';

/// How far [t] is between [a] and [b], 0..1.
double _span(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

double _outBack(double u) {
  final v = u - 1;
  return 1 + 2.4 * v * v * v + 1.4 * v * v;
}

double _smooth(double u) => u * u * (3 - 2 * u);

/// When everything happens, in seconds.
class ChestTimeline {
  final double land, burst, rise, pull, spin, end;

  /// When each reel stops. A reel with something epic on it keeps turning.
  final List<double> stops;

  const ChestTimeline._(this.land, this.burst, this.rise, this.pull, this.spin, this.stops, this.end);

  factory ChestTimeline(List<UpgradeOption> loot, {required bool simple}) {
    // simple: the chest is already open and the reels turn only briefly
    final spin = simple ? 0.25 : 2.3;
    final stops = <double>[];
    var at = spin + (simple ? 0.2 : 0.7);
    for (final o in loot) {
      at += simple ? 0.16 : (o.rarity >= 2 ? 1.0 : 0.42);
      stops.add(at);
    }
    return simple ? ChestTimeline._(-1, -1, -1, -1, spin, stops, at + 0.3) : ChestTimeline._(0.36, 1.3, 1.6, 2.1, spin, stops, at + 0.7);
  }

  /// Where a skip lands: every reel has just stopped.
  double get skipTo => math.max(stops.last, end - 0.3);

  static const _speed = 12.0; // cells per second at full speed

  /// Cells reel [i] has travelled at [t]; it comes to rest on [target].
  double travel(int i, double t) {
    final run = stops[i] - spin, u = _span(t, spin, stops[i]);
    const hold = 0.55; // full speed until here, then braking evenly
    const whole = hold + (1 - hold) / 2;
    final x = u - hold;
    return target(i) * (u <= hold ? u : hold + x - x * x / (2 * (1 - hold))) / whole + (run <= 0 ? target(i) : 0);
  }

  int target(int i) => ((stops[i] - spin) * _speed).round();
}

/// Where everything stands on a screen of [size].
class ChestLayout {
  final Size size;

  /// Phones and narrow windows: smaller reels and tighter text.
  final bool small;
  final double top, titleH, chestR, buttonY;
  final Rect cabinet;
  final double band; // the studded strip along the top and bottom
  final List<Rect> windows, captions;
  final Offset chest; // where it comes to rest, on its feet

  const ChestLayout._(this.size, this.small, this.top, this.titleH, this.chestR, this.buttonY, this.cabinet, this.band, this.windows, this.captions, this.chest);

  factory ChestLayout(Size size, int n) {
    final w = size.width, h = size.height;
    final small = h < 520 || w < 700;
    final titleH = small ? 40.0 : 80.0, lever = small ? 34.0 : 64.0, pad = small ? 10.0 : 18.0, band = small ? 13.0 : 22.0;
    final win = small ? 78.0 : 126.0, cap = small ? 82.0 : 112.0, button = small ? 46.0 : 56.0;
    final room = w - lever * 2 - pad * 2 - 12;
    final perRow = (room / (small ? 104 : 140)).floor().clamp(1, n);
    final rows = (n / perRow).ceil();
    final cell = math.min(room / perRow, n == 1 ? 230.0 : (small ? 150.0 : 188.0));
    final cw = perRow * cell + pad * 2, ch = band * 2 + rows * (win + cap);
    final r = small ? 33.0 : 62.0, gap = small ? 6.0 : 14.0;
    final total = titleH + gap + ch + r * 1.1 + gap + button;
    final top = math.max(small ? 4.0 : 12.0, (h - total) / 2);
    final cabinet = Rect.fromLTWH((w - cw) / 2, top + titleH + gap, cw, ch);
    final windows = <Rect>[], captions = <Rect>[];
    for (var i = 0; i < n; i++) {
      final row = i ~/ perRow, inRow = math.min(perRow, n - row * perRow);
      final x = w / 2 - inRow * cell / 2 + (i % perRow) * cell, y = cabinet.top + band + row * (win + cap);
      final m = small ? 5.0 : 8.0;
      windows.add(Rect.fromLTWH(x + m, y + 3, cell - m * 2, win - 6));
      captions.add(Rect.fromLTWH(x + 3, y + win + (small ? 6 : 12), cell - 6, cap - (small ? 6 : 12)));
    }
    final chest = Offset(w / 2, cabinet.bottom + r * 1.1);
    return ChestLayout._(size, small, top, titleH, r, math.min(h - button - 4, chest.dy + gap), cabinet, band, windows, captions, chest);
  }
}

typedef _Cell = (String icon, String color, int rarity);

class ChestScene extends CustomPainter {
  final Animation<double> clock; // 0..1 over the whole timeline
  final ChestTimeline time;
  final ChestLayout at;
  final int tier;
  final List<UpgradeOption> loot;
  final List<(String icon, String color)> faces; // what each reel stops on
  final int seed;
  final bool simple;

  ChestScene({
    required this.clock,
    required this.time,
    required this.at,
    required this.tier,
    required this.loot,
    required this.faces,
    required this.seed,
    required this.simple,
  }) : super(repaint: clock);

  static final List<(String, String)> _symbols = [
    for (final id in weaponIds) (weaponDefs[id]!.icon, weaponDefs[id]!.color),
    for (final id in perkIds) (perkDefs[id]!.icon, perkDefs[id]!.color),
    for (final id in bonusIds) (bonusDefs[id]!.icon, bonusDefs[id]!.color),
  ];

  String get _color => chestTiers[tier].color;

  double _rnd(int a, int b) => hash(seed, a, b) / 4294967296;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value * time.end;
    final ctx = Ctx2D(canvas);
    // the chest stands large in the middle, then makes room for the machine
    final away = _smooth(_span(t, time.rise - 0.15, time.rise + 0.4));
    final r0 = math.min(118.0, math.min(size.height * 0.17, size.width * 0.2));
    final r = r0 + (at.chestR - r0) * away;
    final cy0 = size.height / 2 + r0 * 0.9;
    final x = size.width / 2, y = cy0 + (at.chest.dy - cy0) * away;

    final open = _span(t, time.burst, time.burst + 0.32);
    if (open > 0) _rays(ctx, x, y - r, open, t);
    _paintChest(ctx, x, y, r, t);
    if (t > time.rise) _machine(ctx, t);
    if (!simple) {
      _sparks(ctx, cy0 - r0, r0, t);
      final flash = 1 - _span(t, time.burst, time.burst + 0.28);
      if (t >= time.burst && flash > 0) {
        ctx.fillStyle = withAlpha(chestLight(tier), 0.4 * flash);
        ctx.fillRect(-200, -200, size.width + 400, size.height + 400);
      }
    }
    ctx.dispose();
  }

  void _paintChest(Ctx2D ctx, double x, double y, double r, double t) {
    final fall = _span(t, 0, time.land);
    final drop = simple ? 0.0 : (1 - fall * fall) * -(at.size.height * 0.5 + r * 2);
    // it gives a little when it hits the ground
    final hit = simple || t < time.land ? 0.0 : math.exp(-(t - time.land) * 13) * math.cos((t - time.land) * 26);
    var tilt = 0.0, crack = 0.0;
    if (!simple && t > time.land && t < time.burst) {
      // three throws from inside, each harder than the last
      final u = _span(t, time.land + 0.14, time.burst);
      final beat = (u * 3) % 1;
      final force = 0.4 + 0.3 * (u * 3).floorToDouble();
      tilt = u <= 0 || u >= 1 ? 0 : math.sin(beat * math.pi * 5) * math.exp(-beat * 3) * 0.075 * force;
      crack = 0.02 + 0.07 * u + 0.03 * math.exp(-beat * 5) * force;
      if (u <= 0) crack = 0;
    }
    final open = simple ? 1.0 : _outBack(_span(t, time.burst, time.burst + 0.34));
    ctx.save();
    ctx.translate(x, y);
    ctx.fillStyle = 'rgba(4,2,7,${(0.5 * (simple ? 1 : fall)).toStringAsFixed(2)})';
    ellipse(ctx, 0, r * 0.04, r * 1.55, r * 0.2);
    ctx.fill();
    if (!simple && t > time.land && t < time.land + 0.4) _dust(ctx, r, _span(t, time.land, time.land + 0.4));
    ctx.translate(0, drop);
    ctx.rotate(tilt);
    ctx.scale(1 + 0.1 * hit, 1 - 0.13 * hit);
    drawChest(ctx, 0, 0, r, tier, open: t < time.burst ? crack : math.max(crack, open), lock: !simple && t < time.burst, t: t);
    ctx.restore();
    // the lock is blown off
    final fly = t - time.burst;
    if (!simple && fly > 0 && fly < 0.9) {
      ctx.save();
      ctx.translate(x + fly * r * 3.4, y - r + (fly * fly * 9 - fly * 5.2) * r);
      ctx.rotate(fly * 11);
      drawChestLock(ctx, r, tier);
      ctx.restore();
    }
  }

  void _dust(Ctx2D ctx, double r, double u) {
    ctx.fillStyle = withAlpha('#a89a90', 0.6 * (1 - u));
    for (var i = 0; i < 8; i++) {
      final side = i.isEven ? 1.0 : -1.0;
      final d = r * (1.2 + u * (0.6 + _rnd(i, 1) * 0.9)), s = r * (0.1 + _rnd(i, 2) * 0.12) * (1 - u * 0.5);
      ellipse(ctx, side * d, -r * u * _rnd(i, 3) * 0.5, s * 1.5, s);
      ctx.fill();
    }
  }

  /// Flat beams fanning out of the mouth of the chest.
  void _rays(Ctx2D ctx, double x, double y, double open, double t) {
    final reach = (at.size.width + at.size.height) * 0.62 * _smooth(open);
    final last = loot.last.rarity == rarities.length - 1 && t >= time.stops.last;
    ctx.fillStyle = withAlpha(last ? rarities.last.color : _color, last ? 0.2 : 0.13);
    const n = 11;
    for (var i = 0; i < n; i++) {
      final a = i * tau / n + (simple ? 0 : t * 0.09), half = 0.11 + 0.07 * _rnd(i, 9);
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.lineTo(x + math.cos(a - half) * reach, y + math.sin(a - half) * reach);
      ctx.lineTo(x + math.cos(a + half) * reach, y + math.sin(a + half) * reach);
      ctx.closePath();
      ctx.fill();
    }
  }

  /// Coins and splinters of light thrown out when the lid goes.
  void _sparks(Ctx2D ctx, double y, double r, double t) {
    final dt = t - time.burst;
    if (dt <= 0 || dt > 1.3) return;
    final n = 14 + tier * 8;
    for (var i = 0; i < n; i++) {
      final life = 0.7 + 0.6 * _rnd(i, 11);
      if (dt > life) continue;
      final vx = (_rnd(i, 12) - 0.5) * r * 9, vy = -r * (4 + 6 * _rnd(i, 13));
      final px = at.size.width / 2 + vx * dt, py = y + vy * dt + r * 9 * dt * dt;
      final s = r * (0.06 + 0.07 * _rnd(i, 14)) * (1 - 0.6 * dt / life);
      ctx.save();
      ctx.translate(px, py);
      ctx.rotate(dt * 9 * (_rnd(i, 15) - 0.5));
      ctx.beginPath();
      ctx.moveTo(0, -s * 1.5);
      ctx.lineTo(s, 0);
      ctx.lineTo(0, s * 1.5);
      ctx.lineTo(-s, 0);
      ctx.closePath();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.fillStyle = i % 3 == 0 ? '#ffd97a' : chestLight(tier);
      ctx.fill();
      ctx.restore();
    }
  }

  // ------------------------------------------------------------ the machine

  void _machine(Ctx2D ctx, double t) {
    final up = simple ? 1.0 : _outBack(_span(t, time.rise, time.rise + 0.45));
    if (up <= 0) return;
    final c = at.cabinet, small = at.small;
    ctx.save();
    // it grows out of the open chest
    ctx.translate(at.chest.dx, at.chest.dy - at.chestR);
    ctx.scale(up, up);
    ctx.translate(-at.chest.dx, -(at.chest.dy - at.chestR));
    // legendary: the whole machine jolts
    final jolt = simple || loot.last.rarity < rarities.length - 1 ? 0.0 : t - time.stops.last;
    if (jolt > 0 && jolt < 0.5) {
      final k = 7 * math.pow(1 - jolt / 0.5, 2);
      ctx.translate(math.sin(jolt * 78) * k, math.cos(jolt * 61) * k * 0.6);
    }
    _lever(ctx, c, t);
    cutPath(ctx, c.left + 4, c.top + 8, c.width, c.height, 16, 5);
    ctx.fillStyle = 'rgba(4,2,7,0.55)';
    ctx.fill();
    _crest(ctx, c, small ? 0.62 : 1);
    inkFrame(ctx, c.left, c.top, c.width, c.height, rim: small ? 5 : 7, cut: small ? 11 : 16, seed: 5, face: '#221b27');
    _studs(ctx, c, t);
    for (var i = 0; i < loot.length; i++) {
      _reel(ctx, i, t);
    }
    ctx.restore();
  }

  void _lever(Ctx2D ctx, Rect c, double t) {
    final k = at.small ? 0.58 : 1.0;
    final down = _smooth(_span(t, time.pull, time.pull + 0.2)) * (1 - _smooth(_span(t, time.pull + 0.26, time.pull + 0.6)));
    final x = c.right + 9 * k, y = c.center.dy + 8 * k;
    final kx = x + (22 + 12 * down) * k, ky = y + (-88 + 150 * down) * k;
    ctx.lineCap = 'round';
    for (final (color, w) in [(outline, 15.0 * k), (iron, 9.0 * k), (ironLit, 2.6 * k)]) {
      final o = color == ironLit ? -2.4 * k : 0.0;
      ctx.strokeStyle = color;
      ctx.lineWidth = w;
      ctx.beginPath();
      ctx.moveTo(x + o, y);
      ctx.lineTo(kx + o, ky);
      ctx.stroke();
    }
    ctx.lineCap = 'butt';
    ellipse(ctx, kx, ky, 15 * k, 15 * k);
    ctx.strokeStyle = outline;
    ctx.lineWidth = 5 * k;
    ctx.stroke();
    ctx.fillStyle = '#b3202c';
    ctx.fill();
    ellipse(ctx, kx - 4.5 * k, ky - 5 * k, 5 * k, 3.6 * k, -0.6);
    ctx.fillStyle = '#ff8b7d';
    ctx.fill();
    inkFrame(ctx, c.right - 8 * k, y - 19 * k, 26 * k, 38 * k, rim: 3 * k, cut: 6 * k, seed: 8, face: ironDark);
  }

  /// Two horns and the tier's stone over the middle of the machine.
  void _crest(Ctx2D ctx, Rect c, double k) {
    ctx.save();
    ctx.translate(c.center.dx, c.top + 3);
    ctx.scale(k, k);
    ctx.lineJoin = 'round';
    for (final s in const [-1.0, 1.0]) {
      ctx.beginPath();
      ctx.moveTo(s * 12, 4);
      ctx.quadraticCurveTo(s * 58, 6, s * 66, -30);
      ctx.quadraticCurveTo(s * 48, -12, s * 14, -20);
      ctx.closePath();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 6;
      ctx.stroke();
      ctx.fillStyle = '#cbbfae';
      ctx.fill();
      ctx.beginPath();
      ctx.moveTo(s * 14, 4);
      ctx.quadraticCurveTo(s * 58, 6, s * 66, -30);
      ctx.quadraticCurveTo(s * 52, -4, s * 14, -5);
      ctx.fillStyle = 'rgba(10,6,24,0.4)';
      ctx.fill();
    }
    ctx.beginPath();
    ctx.moveTo(-22, 6);
    ctx.lineTo(-20, -18);
    ctx.lineTo(0, -33);
    ctx.lineTo(20, -18);
    ctx.lineTo(22, 6);
    ctx.closePath();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 6;
    ctx.stroke();
    ctx.fillStyle = iron;
    ctx.fill();
    ctx.beginPath();
    ctx.moveTo(0, -25);
    ctx.lineTo(11, -11);
    ctx.lineTo(0, 3);
    ctx.lineTo(-11, -11);
    ctx.closePath();
    ctx.lineWidth = 4;
    ctx.stroke();
    ctx.fillStyle = _color;
    ctx.fill();
    ctx.beginPath();
    ctx.moveTo(0, -25);
    ctx.lineTo(-11, -11);
    ctx.lineTo(-1, -12);
    ctx.fillStyle = 'rgba(255,240,214,0.55)';
    ctx.fill();
    ctx.restore();
  }

  /// Studs along both edges: a chase of light while the reels turn, all lit
  /// once they have stopped.
  void _studs(Ctx2D ctx, Rect c, double t) {
    final step = at.small ? 15.0 : 22.0, r = at.small ? 2.6 : 4.0;
    final n = ((c.width - at.band * 2) / step).floor();
    final done = t >= time.stops.last, turning = t >= time.spin && !done;
    final head = (t * 15).floor();
    final lit = done ? rarities[loot.last.rarity].color : _color;
    for (var row = 0; row < 2; row++) {
      final y = row == 0 ? c.top + at.band * 0.56 : c.bottom - at.band * 0.56;
      for (var i = 0; i < n; i++) {
        final on = done || (turning && (i + (row == 0 ? -head : head)) % 4 == 0);
        ellipse(ctx, c.center.dx + (i - (n - 1) / 2) * step, y, r, r);
        ctx.strokeStyle = outline;
        ctx.lineWidth = 3;
        ctx.stroke();
        ctx.fillStyle = on ? lit : ironDark;
        ctx.fill();
      }
    }
  }

  /// What passes by on reel [i]: rare faces turn up as often as this chest
  /// really holds them.
  _Cell _cell(int i, int k) {
    if (k == time.target(i)) return (faces[i].$1, faces[i].$2, loot[i].rarity);
    final (icon, color) = _symbols[hash(seed, i + 40, k) % _symbols.length];
    var r = _rnd(i + 60, k), rarity = 0;
    for (var j = rarities.length - 1; j > 0; j--) {
      if (r < chestTiers[tier].loot[j]) {
        rarity = j;
        break;
      }
      r -= chestTiers[tier].loot[j];
    }
    return (icon, color, rarity);
  }

  void _reel(Ctx2D ctx, int i, double t) {
    final w = at.windows[i], small = at.small;
    final since = t - time.stops[i], stopped = since >= 0;
    final rarity = rarities[loot[i].rarity];
    final rare = loot[i].rarity > 0;
    inkFrame(
      ctx,
      w.left,
      w.top,
      w.width,
      w.height,
      rim: small ? 3.5 : 5,
      cut: small ? 6 : 9,
      seed: 20 + i,
      metal: stopped ? tint(rarity.color, iron, rare ? 0.85 : 0.3) : iron,
      lit: stopped && rare ? tint('#ffffff', rarity.color, 0.5) : ironLit,
    );
    final inner = w.deflate(small ? 5 : 7);
    var pos = time.travel(i, t);
    if (stopped && since < 0.2) pos += 0.1 * math.sin(math.pi * since / 0.2); // it rocks against the catch
    // how many cells pass in a frame decides how smeared they look
    final speed = stopped ? 0.0 : (time.travel(i, t + 0.016) - pos).abs();
    final cellH = inner.height * 0.86, icon = math.min(inner.height * 0.56, inner.width * 0.6);
    ctx.save();
    ctx.canvas.clipRect(inner);
    for (var k = pos.floor() - 1; k <= pos.floor() + 2; k++) {
      final cy = inner.center.dy + (pos - k) * cellH;
      final (glyph, color, tone) = _cell(i, k);
      final tone0 = rarities[tone].color;
      ctx.fillStyle = tint(tone0, hollow, tone == 0 ? 0.1 : 0.3);
      ctx.fillRect(inner.left, cy - cellH / 2 + 1.5, inner.width, cellH - 3);
      ctx.fillStyle = outline;
      ctx.fillRect(inner.left, cy - cellH / 2 - 1.5, inner.width, 3);
      final landed = stopped && k == time.target(i);
      final pop = landed && !simple && since < 0.3 ? 1 + 0.35 * (1 - since / 0.3) : 1.0;
      if (speed > 0.09) {
        // two ghosts along the way
        for (final d in const [-0.3, 0.3]) {
          paintGlyph(ctx.canvas, glyph, Offset(inner.center.dx, cy + d * cellH * speed * 2), icon, cssColor(color).withValues(alpha: 0.35));
        }
      }
      ctx.save();
      ctx.translate(inner.center.dx, cy);
      if (pop != 1) ctx.scale(pop, pop);
      paintGlyph(ctx.canvas, glyph, Offset(0, icon * 0.05), icon, cssColor(outline));
      paintGlyph(ctx.canvas, glyph, Offset.zero, icon, cssColor(color).withValues(alpha: speed > 0.09 ? 0.7 : 1));
      ctx.restore();
    }
    // the drum turns away at both ends
    ctx.fillStyle = 'rgba(8,5,12,0.5)';
    ctx.fillRect(inner.left, inner.top, inner.width, inner.height * 0.12);
    ctx.fillRect(inner.left, inner.bottom - inner.height * 0.12, inner.width, inner.height * 0.12);
    ctx.restore();
    _pointers(ctx, w, stopped ? rarity.color : '#d8362f');
    if (stopped) {
      if (!simple && since < 0.4) _strike(ctx, w, rarity.color, since / 0.4, 8 + loot[i].rarity * 4);
      _ribbon(ctx, w, rarity, simple ? 1 : _smooth(_span(since, 0, 0.18)));
    }
  }

  /// The payline: a flint point on either side of the window.
  void _pointers(Ctx2D ctx, Rect w, String color) {
    final s = at.small ? 5.0 : 8.0;
    for (final d in const [1.0, -1.0]) {
      final x = d > 0 ? w.left - s * 0.3 : w.right + s * 0.3;
      ctx.beginPath();
      ctx.moveTo(x + d * s * 1.7, w.center.dy);
      ctx.lineTo(x - d * s * 0.4, w.center.dy - s);
      ctx.lineTo(x - d * s * 0.4, w.center.dy + s);
      ctx.closePath();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 3.5;
      ctx.lineJoin = 'round';
      ctx.stroke();
      ctx.fillStyle = color;
      ctx.fill();
    }
  }

  /// Pen strokes struck off the frame as a reel locks.
  void _strike(Ctx2D ctx, Rect w, String color, double u, int n) {
    ctx.lineCap = 'round';
    ctx.strokeStyle = withAlpha(color, 1 - u * u);
    ctx.lineWidth = (at.small ? 2.5 : 4) * (1 - u * 0.6);
    ctx.beginPath();
    for (var i = 0; i < n; i++) {
      final a = (i + 0.5) * tau / n;
      final rx = w.width * 0.56, ry = w.height * 0.56, near = 1 + 0.35 * u, far = 1.12 + 0.6 * math.sqrt(u);
      ctx.moveTo(w.center.dx + math.cos(a) * rx * near, w.center.dy + math.sin(a) * ry * near);
      ctx.lineTo(w.center.dx + math.cos(a) * rx * far, w.center.dy + math.sin(a) * ry * far);
    }
    ctx.stroke();
    ctx.lineCap = 'butt';
  }

  /// The rarity, on a brush stroke across the foot of the window.
  void _ribbon(Ctx2D ctx, Rect w, Rarity rarity, double reach) {
    final small = at.small, h = small ? 17.0 : 23.0, y = w.bottom - 1;
    final width = math.min(w.width * 0.72, small ? 76.0 : 104.0);
    swash(ctx, w.center.dx, y, width + 5, h + 6, outline, rag: 12, reach: reach);
    swash(ctx, w.center.dx, y, width, h, rarity.color, rag: 10, reach: reach);
    if (reach < 0.6) return;
    ctx.font = 'bold ${small ? 14 : 18}px $displayFont';
    ctx.textAlign = 'center';
    ctx.fillStyle = outline;
    ctx.fillText(rarity.name, w.center.dx, y + (small ? 4.5 : 6));
  }

  @override
  bool shouldRepaint(ChestScene old) => old.at != at || old.time != time || old.simple != simple;
}
