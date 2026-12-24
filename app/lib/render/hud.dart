import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:nightfall_sim/nightfall_sim.dart';

import 'canvas2d.dart';
import 'effects.dart';
import 'glyphs.dart';
import 'heroes/shared.dart' show outline;
import 'hud_ink.dart';
import 'minimap.dart';
import 'renderer.dart';

// The HUD is inked like the world under it (see hud_ink): the hero's portrait
// on a gauge of blood, the wave on a brush stroke, iron sockets for the
// arsenal. Text is outlined so it reads over any ground.

const String _font = 'system-ui, sans-serif'; // Grenze (see canvas2d)
const String _display = 'display'; // Grenze Gotisch

const String _bone = '#f0e6d4';

final Stopwatch _clock = Stopwatch()..start();

Image2D? _damageVignetteImg;

Image2D _damageVignette() => _damageVignetteImg ??= offscreen(64, 64, (g) {
      final grad = g.createRadialGradient(32, 32, 19, 32, 32, 45);
      grad.addColorStop(0, 'rgba(200,0,30,0)');
      grad.addColorStop(1, 'rgba(200,0,30,1)');
      g.fillStyle = grad;
      g.fillRect(0, 0, 64, 64);
    });

String fmtTime(double sec) {
  final m = (sec / 60).floor(), s = (sec % 60).floor();
  return '$m:${s.toString().padLeft(2, '0')}';
}

void _text(
  Ctx2D ctx,
  String str,
  double x,
  double y,
  double size,
  String color, {
  String align = 'left',
  String weight = 'bold',
  bool display = false,
}) {
  ctx.font = '$weight ${jsNum(size)}px ${display ? _display : _font}';
  ctx.textAlign = align;
  // blackletter clogs under a heavy outline: give it a finer one
  ctx.lineWidth = math.max(2, size / (display ? 6.5 : 5));
  ctx.strokeStyle = outline;
  ctx.lineJoin = 'round';
  ctx.strokeText(str, x, y);
  ctx.fillStyle = color;
  ctx.fillText(str, x, y);
}

/// A small cut gem with a lit half.
void _gem(Ctx2D ctx, double x, double y, double r, Object color, {bool lit = true}) {
  ctx.beginPath();
  ctx.moveTo(x, y - r);
  ctx.lineTo(x + r, y);
  ctx.lineTo(x, y + r);
  ctx.lineTo(x - r, y);
  ctx.closePath();
  ctx.strokeStyle = outline;
  ctx.lineWidth = 2.6;
  ctx.stroke();
  ctx.fillStyle = color;
  ctx.fill();
  if (!lit) return;
  ctx.fillStyle = 'rgba(255,240,214,0.4)';
  ctx.beginPath();
  ctx.moveTo(x, y - r);
  ctx.lineTo(x, y);
  ctx.lineTo(x - r, y);
  ctx.fill();
}

/// [view] is who the camera follows: [me], or a teammate while the player is down.
void drawHud(Ctx2D ctx, Renderer r, GameState s, Player me, Player view, Effects fx) {
  final w0 = r.w, h0 = r.h;
  ctx.textBaseline = 'alphabetic';

  // damage vignette (pre-baked on High/Medium; cheap thin border pulse on Low/Potato)
  final fallen = me.dead && s.cfg.coop && !s.gameOver;
  final low = fallen ? 0.0 : 1 - me.hp / me.stats.maxHp;
  final vig = math.max(fx.hurtFlash, low > 0.65 ? (low - 0.65) * 1.5 * (0.7 + math.sin(fx.time * 6) * 0.3) : 0.0);
  if (vig > 0.01) {
    final alpha = math.min(0.55, vig);
    if (r.quality.damageVignette) {
      ctx.globalAlpha = alpha;
      ctx.imageSmoothingQuality = 'low';
      ctx.drawImage(_damageVignette(), 0, 0, w0, h0);
      ctx.imageSmoothingQuality = 'medium';
      ctx.globalAlpha = 1;
    } else {
      // Cheap 4-edge red pulse (~3% of screen pixels instead of 100% fill).
      final b = math.min(w0, h0) * 0.018;
      ctx.fillStyle = withAlpha('#c8001e', alpha * 0.85);
      ctx.fillRect(0, 0, w0, b);
      ctx.fillRect(0, h0 - b, w0, b);
      ctx.fillRect(0, b, b, h0 - b * 2);
      ctx.fillRect(w0 - b, b, b, h0 - b * 2);
    }
  }

  // experience: a band of soul light along the top, notched in tenths
  const xpH = 9.0;
  ctx.fillStyle = hollow;
  ctx.fillRect(0, 0, w0, xpH);
  final xw = w0 * math.max(0.0, math.min(1.0, me.xp / me.xpNext));
  for (final (y0, y1, color) in const [(0.0, 1.0, '#5f92d6'), (0.0, 0.3, '#a9cdf5'), (0.7, 1.0, '#3c6099')]) {
    ctx.fillStyle = color;
    ctx.fillRect(0, xpH * y0, xw, xpH * (y1 - y0));
  }
  ctx.fillStyle = outline;
  if (xw > 0) ctx.fillRect(xw - 1, 0, 2, xpH);
  ctx.beginPath();
  for (var i = 1; i < 10; i++) {
    final y = xpH * (i == 5 ? 0.2 : 0.5);
    ctx.rect((w0 * i / 10).roundToDouble() - 0.5, y, 1.5, xpH - y);
  }
  ctx.rect(0, xpH, w0, 3);
  ctx.fill();

  // health, flowing out of the hero's portrait
  final c = characterDefs[me.charId]!;
  final hpEnd = 12 + math.min(260.0, w0 * 0.3), pr = w0 < 600 ? 19.0 : 23.0;
  final px = 10 + pr, py = 18 + pr, bar = px + pr - 3;
  r.baked.draw(ctx, 'vitals', me.charId, bar - 8, 15, math.max(hpEnd - bar + 16, 130), 52, r.dpr, (g) {
    inkFrame(g, bar - 3, 21, hpEnd - bar + 6, 21, cut: 5, seed: 4);
    _text(g, c.name, bar + 6, 59, 16, c.accent, display: true);
  });
  inkGauge(ctx, bar, 24, hpEnd - bar, 15, me.hp / me.stats.maxHp, '#c02a3c', seed: 4, frame: false);
  r.portrait.draw(ctx, me.charId, c.accent, px, py, pr, r.dpr);
  r.numbers.add('${me.hp.ceil()} / ${roundInt(me.stats.maxHp)}', (bar + 4 + hpEnd) / 2, 36.5, 14, '#fff4ea', 1);

  // wave and time
  final w = s.wave;
  final waveColor = w.bossWave ? '#ffd9c4' : _bone;
  final center = w0 / 2;
  final titleW = math.min(w0, 330.0);
  r.baked.draw(ctx, 'wave', '${w.n}/${w.bossWave}', center - titleW / 2, 12, titleW, 44, r.dpr, (g) {
    g.font = 'bold 30px $_display';
    final half = g.measureText('Wave ${w.n}') / 2;
    // blood red when a boss is about, plain ink otherwise
    swash(g, center, 34, half * 2 + math.min(56, w0 * 0.05), 37, w.bossWave ? '#8a1f22' : 'rgba(11,9,16,0.86)', rag: math.min(24, w0 * 0.03));
    _text(g, 'Wave ${w.n}', center, 44, 30, waveColor, align: 'center', display: true);
  });
  final bosses = s.enemies.where((e) => e.boss && !e.dead).toList();
  final secret = w.bossWave && bosses.any((e) => e.type == 'goldfang');
  final anchored = bosses.where((e) => e.anchorT > 0).firstOrNull;
  final objective = anchored != null
      ? 'Smash every ${enemyDefs[bossScripts[anchored.type]!.anchor]!.name} to break the ward!'
      : (bosses.length > 1 ? 'Defeat the bosses!' : 'Defeat the boss!');
  final sub = secret ? 'Catch him before he escapes!' : (w.bossWave ? objective : 'Next wave in ${w.timer.ceil()} s');
  final subColor = secret ? '#ffc83d' : (w.bossWave ? '#ffb3a8' : '#e1d3c3');
  final subW = math.min(w0, 520.0);
  r.baked.draw(ctx, 'waveSub', '$sub/$subColor', center - subW / 2, 48, subW, 24, r.dpr, (g) {
    _text(g, sub, center, 66, 14, subColor, align: 'center', weight: 'normal');
  });
  r.baked.draw(ctx, 'level', '${me.level}', w0 - 140, 12, 134, 28, r.dpr, (g) {
    _text(g, 'Level ${me.level}', w0 - 12, 32, 18, '#a9cdf5', align: 'right', display: true);
  });
  r.numbers.add(fmtTime(s.time), w0 - 12, 52, 16, _bone, 1, align: 'right');
  final killText = '${s.kills}';
  r.numbers.add(killText, w0 - 12, 72, 14, '#e0a9a0', 1, align: 'right');
  r.baked.draw(ctx, 'skullIcon', '${killText.length}', w0 - 24 - killText.length * 8.5 - 14, 56, 22, 22, r.dpr, (g) {
    _text(g, '☠', w0 - 20 - killText.length * 8.5, 72, 14, '#e0a9a0', align: 'right');
  });
  final mm = jsRound(math.min(160, w0 * 0.18));
  final mx = w0 - mm - 14;
  r.minimap.draw(ctx, s, view, mx, 88, mm, fx.time, r.dpr);
  r.baked.draw(ctx, 'map', '', mx - 8, 80, mm + 16, mm + 16, r.dpr, (g) => Minimap.drawFrame(g, mx, 88, mm));

  // Reserve space for both rows, including slot-free rewards on touch screens.
  final columns = math.max(me.weapons.length, me.perks.length);
  final slotEdge = 16 + columns * (26 + _slotGap) - _slotGap;
  final margin = r.touchMode ? math.max(slotEdge + 10, mm + 76) : mm + 20;
  final bossWidth = math.min(520.0, math.max(80.0, w0 - 2 * margin));

  // Share one row when both names fit. On narrow screens stack the gauges
  // and reserve their full height before drawing the announcement.
  const gap = 12.0;
  final across = bosses.length == 2 && bossWidth >= 200 ? 2 : 1;
  final bw = (bossWidth - gap * (across - 1)) / across;
  final rows = (bosses.length / across).ceil();
  final hudBottom = 68.0 + rows * 36;
  if (bosses.isNotEmpty) {
    // Bake boss labels + bar frames (only changes when boss list or Goldfang countdown changes).
    final bossKey = [
      for (final b in bosses) b.type == 'goldfang' ? '${b.type}:${math.max(0.0, b.t).ceil()}' : b.type,
    ].join('|');
    r.baked.draw(ctx, 'bossFrames', '$bossKey/$across/${bossWidth.round()}', center - bossWidth / 2 - 8, 66, bossWidth + 16, rows * 36 + 26, r.dpr, (g) {
      for (var i = 0; i < bosses.length; i++) {
        final b = bosses[i];
        final bx = center - bossWidth / 2 + (i % across) * (bw + gap);
        final by = 86.0 + (i ~/ across) * 36;
        final gold = b.type == 'goldfang';
        final name = enemyDefs[b.type]!.name;
        final label = gold ? '$name, escapes in ${math.max(0.0, b.t).ceil()} s' : name;
        _text(g, label, bx + bw / 2, by - 2, 17, gold ? '#ffe08a' : '#ffd6d2', align: 'center', display: true);
        inkFrame(g, bx - 3, by + 2, bw + 6, 15, cut: 5, seed: 12 + i);
      }
    });
    for (var i = 0; i < bosses.length; i++) {
      final b = bosses[i];
      final bx = center - bossWidth / 2 + (i % across) * (bw + gap);
      final by = 86.0 + (i ~/ across) * 36;
      final gold = b.type == 'goldfang';
      // brighter with every phase; pale while warded, golden while exposed
      final fill = gold || b.exposed > 0 ? '#d29a2c' : (b.ward > 0 ? '#8d86a8' : const ['#9c2438', '#bd2c34', '#e23c2c'][math.min(2, b.phase)]);
      inkGauge(ctx, bx, by + 5, bw, 9, b.hp / b.maxHp, fill, seed: 12 + i, frame: false);
      if (gold) continue;
      // where the next phases begin
      ctx.fillStyle = outline;
      for (final k in phaseFloors) {
        ctx.fillRect(bx + bw * k - 1.5, by + 3, 3, 13);
      }
    }
  }

  // anti-AFK warning
  final warning = !me.dead && me.idleT > idleGrace - idleWarning;
  if (warning) {
    final blink = 0.55 + math.sin(fx.time * 10) * 0.45;
    ctx.globalAlpha = blink;
    _text(
      ctx,
      me.idleT >= idleGrace ? 'Meteors incoming. Move!' : 'Move! Standing still draws meteors',
      w0 / 2,
      math.max(hudBottom + 25, h0 * 0.22),
      26,
      '#ff9a3d',
      align: 'center',
      display: true,
    );
    ctx.globalAlpha = 1;
  }

  if (r.touchMode) {
    _drawSlots(ctx, r, s, me, 16, 70, 26); // bottom of the screen belongs to the thumbs
  } else {
    final size = ((w0 / 2 - 64) / math.max(1, columns) - _slotGap).clamp(18.0, 36.0);
    _drawSlots(ctx, r, s, me, 16, h0 - size * 2 - _slotGap - 16, size);
    _drawAbility(ctx, r, me, w0, h0);
  }
  _drawIndicators(ctx, r, s, view);
  // on touch screens the arsenal sits where the team would start
  if (s.cfg.coop) _drawTeam(ctx, r, s, me, r.touchMode ? 146 : 92);
  if (fallen) {
    final y = math.max(hudBottom + 30, h0 * 0.24);
    swash(ctx, center, y - 6, math.min(380, w0 * 0.6), 46, 'rgba(96,20,24,0.86)', rag: 30);
    _text(ctx, 'You have fallen', center, y + 4, 30, '#ffdccb', align: 'center', display: true);
    final priest = livingPlayers(s).any((p) => p.charId == 'priest');
    final when = w.bossWave ? 'once the boss is dead' : 'with the next wave';
    _text(ctx, 'You rise again $when${priest ? ', or when your Priest calls you' : ''}', center, y + 34, 15, _bone, align: 'center');
  }

  final banner = fx.activeBanner;
  if (banner != null) {
    // When the bars fill the space above the hero, their labels already
    // identify the bosses. Never cover them with a second copy.
    final room = h0 / 2 - hudBottom;
    final compact = room < 136;
    final y = math.max(hudBottom + (compact ? 35 : 62), h0 * 0.3);
    final width = compact && r.touchMode ? bossWidth : math.max(100.0, w0 - 2 * (mm + 24));
    if (!banner.bossIntro || (room >= 64 && width >= 260 && !warning)) {
      _banner(ctx, banner, center, y, width, compact);
    }
  }
  for (var i = 0; i < fx.toasts.length; i++) {
    final b = fx.toasts[i];
    final k = b.life / b.max;
    ctx.globalAlpha = math.min(1, k * 4);
    final y = h0 * 0.62 + i * 48;
    ctx.font = 'bold 25px $_display';
    swash(ctx, w0 / 2, y - 8, ctx.measureText(b.text) + 34, 32, 'rgba(11,9,16,0.72)', rag: 16, reach: math.min(1, (b.max - b.life) * 6));
    _text(ctx, b.text, w0 / 2, y, 25, b.color, align: 'center', display: true);
    if (b.sub.isNotEmpty) _text(ctx, b.sub, w0 / 2, y + 24, 14, _bone, align: 'center', weight: 'normal');
    ctx.globalAlpha = 1;
  }
  r.numbers.flush(ctx.canvas);
}

/// A banner is painted: a brush stroke runs out from the middle while the word
/// drops into place on it; it holds, and at the end it dies down slowly. Times
/// are in seconds.
void _banner(Ctx2D ctx, Banner b, double cx, double baseline, double width, bool compact) {
  final age = b.max - b.life;
  double ease(double t) => 1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();
  final strike = ease(age / 0.42);
  final a = math.min(strike, math.min(1.0, b.life / 0.6));
  if (a <= 0) return;
  ctx.save();
  ctx.globalAlpha = a;
  ctx.font = '900 54px $_display';
  final half = ctx.measureText(b.text) / 2 + 26;
  final scale = math.min(compact ? 0.52 : 1.0, width / (2 * half));
  ctx.translate(cx, baseline);
  ctx.scale(scale, scale);
  swash(ctx, 0, -17, half * 2 - 20, 74, b.bossIntro ? 'rgba(96,20,24,0.9)' : 'rgba(11,9,16,0.8)', rag: 40, reach: ease(age / 0.5));
  // the word drops into place instead of shrinking into it: text drawn at a
  // new scale every frame rasterizes its glyphs anew, a moving one does not
  _text(ctx, b.text, 0, -10 * (1 - strike), 54, b.bossIntro ? '#ffdccb' : b.color, align: 'center', weight: '900', display: true);
  if (b.sub.isNotEmpty && !(compact && b.bossIntro)) {
    ctx.globalAlpha = a * ease((age - 0.2) / 0.4);
    _text(ctx, b.sub, 0, 42, compact ? 24 : 18, '#ece2d0', align: 'center');
  }
  ctx.restore();
}

/// An arsenal socket: an iron frame (gold once evolved) around a face in the
/// item's colour, its symbol, and the level in the corner.
void _slot(Ctx2D ctx, double x, double y, double size, String icon, String color, int level, int max, bool evolved) {
  inkFrame(
    ctx, x, y, size, size,
    rim: math.max(2, size * 0.08), cut: size * 0.17, seed: icon.codeUnitAt(0), face: tint(color, hollow, 0.2), //
    metal: evolved ? '#b8862f' : iron, lit: evolved ? '#f4d486' : ironLit,
  );
  // the lower half of the face lies in shade
  final i = size * 0.13;
  ctx.fillStyle = 'rgba(10,6,24,0.34)';
  ctx.beginPath();
  ctx.moveTo(x + size - i, y + size * 0.42);
  ctx.lineTo(x + size - i, y + size - i);
  ctx.lineTo(x + i, y + size - i);
  ctx.lineTo(x + i, y + size * 0.74);
  ctx.fill();
  paintGlyph(ctx.canvas, icon, Offset(x + size / 2, y + size / 2), size * 0.55, cssColor(color));
  final maxed = level >= max;
  final label = maxed ? (evolved ? '★' : 'Max') : '$level';
  ctx.font = 'bold ${jsNum(size * (maxed && !evolved ? 0.3 : 0.36))}px $_font';
  ctx.textAlign = 'right';
  ctx.lineWidth = 3;
  ctx.strokeStyle = outline;
  ctx.strokeText(label, x + size - 3, y + size - 3);
  ctx.fillStyle = maxed ? '#f0c070' : _bone;
  ctx.fillText(label, x + size - 3, y + size - 3);
}

const _slotGap = 5.0;

void _drawSlots(Ctx2D ctx, Renderer r, GameState s, Player me, double x0, double y1, double size) {
  final y2 = y1 + size + _slotGap;
  final columns = math.max(me.weapons.length, me.perks.length);
  if (columns == 0) return;
  final key = [
    for (final w in me.weapons) '${w.id}${w.level}${w.evolved}',
    '-',
    for (final k in me.perks) '${k.id}${k.level}',
  ].join(' ');
  r.baked.draw(ctx, 'arsenal', key, x0 - 4, y1 - 4, columns * (size + _slotGap) + 8, y2 - y1 + size + 8, r.dpr, (g) => _paintSlots(g, me, x0, y1, y2, size));
  var x = x0;
  for (final k in me.perks) {
    final d = perkDefs[k.id]!;
    final remaining = switch (k.id) {
      'bloodlust' => me.bloodlustT / bloodlustDuration,
      'afterimage' => me.afterimageT / afterimageDuration,
      // the perks of a team: lit while a teammate is close enough
      'fellowship' || 'communion' || 'guardian' => countMatesNear(s, me) > 0 ? 1.0 : 0.0,
      _ => 0.0,
    };
    if (remaining > 0) {
      ctx.fillStyle = d.color;
      ctx.fillRect(x + 2, y2 + 1, (size - 4) * remaining, 3);
      if (k.id == 'bloodlust') _text(ctx, '${me.bloodlustStacks}', x + 3, y2 + 14, 11, d.color);
    }
    x += size + _slotGap;
  }
}

void _paintSlots(Ctx2D ctx, Player me, double x0, double y1, double y2, double size) {
  var x = x0;
  for (final w in me.weapons) {
    final d = weaponDefs[w.id]!;
    _slot(ctx, x, y1, size, d.icon, d.color, w.level, maxWeaponLevel, w.evolved);
    x += size + _slotGap;
  }
  x = x0;
  for (final k in me.perks) {
    final d = perkDefs[k.id]!;
    _slot(ctx, x, y2, size, d.icon, d.color, k.level, d.max, false);
    x += size + _slotGap;
  }
}

void _drawAbility(Ctx2D ctx, Renderer r, Player me, double w0, double h0) {
  final c = characterDefs[me.charId]!;
  const bigR = 31.0;
  final cx = w0 / 2, cy = h0 - bigR - 24;
  final ready = me.abilityCd <= 0;
  if (ready) {
    // short strokes around the socket, breathing in and out
    final pulse = 0.5 + math.sin(_clock.elapsedMilliseconds / 170) * 0.5;
    for (final (color, width) in [(outline, 5.5), (c.accent, 2.4)]) {
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.lineCap = 'round';
      ctx.beginPath();
      for (var i = 0; i < 12; i++) {
        final a = (i + 0.5) * math.pi / 6, r0 = bigR + 6, r1 = r0 + 2 + (i.isEven ? 4 : 1.5) * pulse;
        ctx.moveTo(cx + math.cos(a) * r0, cy + math.sin(a) * r0);
        ctx.lineTo(cx + math.cos(a) * r1, cy + math.sin(a) * r1);
      }
      ctx.stroke();
    }
    ctx.lineCap = 'butt';
  }
  const dr = 21.0;
  final dx = cx + bigR + 46, dy = cy + 6;
  final dReady = me.dashCd <= 0;
  // everything but the cooldowns stands still
  r.baked.draw(ctx, 'ability', '${me.charId}/${me.abilityLevel}/$ready/$dReady', cx - 170, cy - bigR - 32, 340, bigR * 2 + 56, r.dpr, (g) {
    if (ready) {
      inkSocket(g, cx, cy, bigR, 0, c.accent);
      _text(g, 'Ready', cx, cy + 6, 16, c.accent, align: 'center', display: true);
    }
    _keyed(g, c.ability.name, 'Space', cx, cy - bigR - 17);
    // ability level pips
    for (var i = 0; i < abilityMaxLevel; i++) {
      final px = cx - ((abilityMaxLevel - 1) * 12) / 2 + i * 12, py = cy + bigR + 13;
      _gem(g, px, py, 3.6, i < me.abilityLevel ? c.accent : ironDark, lit: i < me.abilityLevel);
    }
    if (dReady) {
      inkSocket(g, dx, dy, dr, 0, '#e9853c');
      _text(g, '»', dx, dy + 6, 19, '#ffb36b', align: 'center');
    }
    _keyed(g, '', 'Shift', dx, dy + dr + 12);
  });
  if (!ready) {
    inkSocket(ctx, cx, cy, bigR, me.abilityCd / math.max(0.01, me.abilityMaxCd), c.accent);
    r.numbers.add(me.abilityCd.toStringAsFixed(1), cx, cy + 6, 17, _bone, 1);
  }
  if (!dReady) {
    inkSocket(ctx, dx, dy, dr, me.dashCd / math.max(0.01, me.dashMaxCd), '#e9853c');
    _text(ctx, '»', dx, dy + 6, 19, '#8a7d72', align: 'center');
  }
}

/// A name with the key that triggers it, centred on [cx] around the line [y].
void _keyed(Ctx2D ctx, String name, String key, double cx, double y) {
  ctx.font = 'bold 13px $_font';
  final kw = ctx.measureText(key) + 12;
  var x = cx - kw / 2;
  if (name.isNotEmpty) {
    ctx.font = 'bold 16px $_display';
    final nw = ctx.measureText(name) + 8;
    x -= nw / 2;
    _text(ctx, name, x, y + 5, 16, _bone, display: true);
    x += nw;
  }
  inkKey(ctx, x, y - 8, kw, 16);
  ctx.font = 'bold 13px $_font';
  ctx.textAlign = 'center';
  ctx.fillStyle = _bone;
  ctx.fillText(key, x + kw / 2, y + 4);
}

/// What keeps a boss warded: worth finding when it is out of sight.
final Set<String> _anchorTypes = {for (final b in bossScripts.values) if (b.anchor.isNotEmpty) b.anchor};

/// The teammates: name, health, and whether they are down or choosing.
void _drawTeam(Ctx2D ctx, Renderer r, GameState s, Player me, double top) {
  var y = top;
  for (final p in s.players) {
    if (identical(p, me) || p.gone) continue;
    final name = r.names[p.id] ?? '';
    _text(ctx, name, 14, y, 14, p.dead ? '#8a7d72' : characterDefs[p.charId]!.accent);
    ctx.font = 'bold 14px $_font';
    final x = 14 + ctx.measureText(name) + 8;
    if (p.dead || p.deciding) _text(ctx, p.dead ? 'fallen' : 'choosing', x, y, 13, p.dead ? '#e8737c' : '#a9cdf5', weight: 'normal');
    inkGauge(ctx, 15, y + 7, 112, 6, p.hp / p.stats.maxHp, '#c02a3c', seed: 31);
    y += 33;
  }
}

/// Arrows at the screen edge pointing to offscreen bosses, their anchors,
/// chests and teammates.
void _drawIndicators(Ctx2D ctx, Renderer r, GameState s, Player me) {
  final targets = <(double, double, String)>[];
  for (final e in s.enemies) {
    if (e.boss) targets.add((e.x, e.y, '#d8362f'));
    if (_anchorTypes.contains(e.type)) targets.add((e.x, e.y, '#b48cff'));
  }
  for (final p in s.pickups) {
    if (p.kind == 'chest') targets.add((p.x, p.y, chestTiers[p.tier].color));
    if (p.kind == 'relic') targets.add((p.x, p.y, '#e8b04a'));
  }
  for (final p in s.players) {
    if (!p.dead && !identical(p, me)) targets.add((p.x, p.y, '#7ae7ff'));
  }
  for (final (tx, ty, color) in targets) {
    final (sx, sy) = r.screenOf(tx, ty);
    if (sx > 0 && sx < r.w && sy > 0 && sy < r.h) continue;
    final a = math.atan2(ty - me.y, tx - me.x);
    const m = 40.0;
    final ex = math.max(m, math.min(r.w - m, r.w / 2 + math.cos(a) * r.w));
    final ey = math.max(m + 60, math.min(r.h - m, r.h / 2 + math.sin(a) * r.h));
    ctx.save();
    ctx.translate(ex, ey);
    ctx.rotate(a);
    // a flint arrowhead, one side in shade
    ctx.beginPath();
    ctx.moveTo(18, 0);
    ctx.lineTo(-9, -11);
    ctx.lineTo(-4, 0);
    ctx.lineTo(-9, 11);
    ctx.closePath();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 4.5;
    ctx.lineJoin = 'round';
    ctx.stroke();
    ctx.fillStyle = color;
    ctx.fill();
    ctx.fillStyle = 'rgba(10,6,24,0.36)';
    ctx.beginPath();
    ctx.moveTo(18, 0);
    ctx.lineTo(-9, 11);
    ctx.lineTo(-4, 0);
    ctx.fill();
    ctx.restore();
  }
}
