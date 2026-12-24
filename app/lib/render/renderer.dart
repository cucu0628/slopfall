// Draws a GameState: world, entities, effects and the HUD, in that order.

import 'dart:math' as math;
import 'dart:ui' show Canvas;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:nightfall_sim/nightfall_sim.dart';

import '../platform/window.dart' show isSoftwareGpu, setFpsCap, setRenderScale;
import 'bosses/index.dart';
import 'canvas2d.dart';
import 'effects.dart';
import 'entities/allies.dart';
import 'entities/enemies.dart';
import 'entities/enemy_sprites.dart';
import 'entities/hostile.dart';
import 'entities/pickups.dart';
import 'entities/projectiles.dart';
import 'entities/shared.dart' show rnd;
import 'entities/shots.dart';
import 'entities/zones.dart';
import 'heroes/index.dart';
import 'hud.dart';
import 'hud_ink.dart';
import 'map.dart';
import 'minimap.dart';
import 'quality.dart';
import 'sprites.dart';

const double _viewW = 1400;
const double _viewH = 800;
const double _viewWPortrait = 1300;

double _lerp(double a, double b, double t) => a + (b - a) * t;

class AimPreview {
  final double x, y, r;
  const AimPreview(this.x, this.y, this.r);
}

/// Lowers the resolution on the web when a slow graphics card can't keep up,
/// and takes it back if that was not what held the game up, or once there has
/// been room to spare for a while.
class Resolution {
  static const _steps = [1.0, 0.75, 0.55];
  static const _patience = 3; // seconds, before and after a change

  /// Returns false where the resolution cannot be changed.
  final bool Function(double scale) _apply;
  Resolution(this._apply);

  int _step = 0, _slow = 0, _trial = 0, _good = 0;
  int _wait = 30; // smooth seconds before a step back up
  double _before = 0, _sum = 0;
  bool _done = false;
  double _manual = -1;

  double get scale => _manual > 0 ? _manual : _steps[_step];
  bool get overridden => _manual > 0;

  /// Forces a specific web scale (used by quality presets). Passing <= 0
  /// returns control to adaptive scaling. The page outlives this object, so it
  /// is told every time.
  void setOverride(double scale) {
    _manual = scale > 0 ? scale : -1;
    _apply(this.scale);
  }

  /// Called once a second with the frame rate of that second. [target] is the
  /// rate that counts as smooth.
  void observe(double fps, {double target = 60}) {
    if (_manual > 0) return;
    if (_trial > 0) {
      // the first second still has the change itself in it
      if (_trial <= _patience) _sum += fps;
      if (--_trial > 0) return;
      if (_sum / _patience < _before * 1.12) {
        _done = true;
        _apply(_steps[--_step]);
        return;
      }
      _sum = 0;
    }
    _good = _step > 0 && fps >= target * 0.915 ? _good + 1 : 0;
    if (_good >= _wait) {
      _good = 0;
      _wait = math.min(_wait * 2, 480);
      _apply(_steps[--_step]);
      return;
    }
    if (_done) return;
    _slow = fps < target * 2 / 3 ? _slow + 1 : 0;
    _sum = _slow == 0 ? 0 : (_slow == 1 ? fps : _sum + fps);
    if (_slow < _patience) return;
    if (_step == _steps.length - 1) {
      _slow = 0;
      return;
    }
    if (!_apply(_steps[_step + 1])) {
      _done = true;
      return;
    }
    _step++;
    _before = _sum / _patience;
    _sum = 0;
    _slow = 0;
    _trial = _patience + 1;
  }
}

class Renderer {
  double w = 0;
  double h = 0;
  double scale = 1;
  double camX = 0;
  double camY = 0;
  final WorldRenderer _world = WorldRenderer();
  final EnemySprites _sprites = EnemySprites();
  final GemBatch _gems = GemBatch();
  final GlowBatch _glows = GlowBatch();
  final SquareBatch _squares = SquareBatch();
  final NumberBatch numbers = NumberBatch();
  final ShotBatch _shots = ShotBatch();
  final MinionBatch _minions = MinionBatch();
  final PoolBatch _pools = PoolBatch();
  final Baked baked = Baked(); // the parts of the HUD that rarely change
  final List<(Enemy, double, double, double, double)> _live = []; // drawn one by one

  bool get winter => _world.winter;
  set winter(bool value) {
    if (value == winter) return;
    _world.winter = value;
    minimap.winter = value;
    _sprites.clear();
  }

  final Minimap minimap = Minimap();
  final HudPortrait portrait = HudPortrait();

  // ---- quality tiers & frame-rate cap
  QualityPreset _preset = QualityPreset.auto;
  final AdaptiveQuality _adaptive = AdaptiveQuality(initial: isSoftwareGpu ? QualityLevel.potato : QualityLevel.high);
  FpsCap _fpsCap = FpsCap.auto;
  int _appliedWebFps = -1;
  final FrameRate _rate = FrameRate();

  QualityPreset get qualityPreset => _preset;
  set qualityPreset(QualityPreset v) {
    if (_preset == v) return;
    _preset = v;
    if (v == QualityPreset.auto) {
      _adaptive.reset(isSoftwareGpu ? QualityLevel.potato : QualityLevel.high);
    }
    _syncQualityResources(allowAtlasResize: true);
  }

  FpsCap get fpsCap => _fpsCap;
  set fpsCap(FpsCap v) {
    if (_fpsCap == v) return;
    _fpsCap = v;
    _syncQualityResources();
  }

  QualityLevel get qualityLevel => switch (_preset) {
        QualityPreset.auto => _adaptive.level,
        QualityPreset.high => QualityLevel.high,
        QualityPreset.medium => QualityLevel.medium,
        QualityPreset.low => QualityLevel.low,
        QualityPreset.potato => QualityLevel.potato,
      };

  QualitySpec get quality => QualitySpec.of(qualityLevel);

  /// Frame rate limit of the game loop: the player's, 30 on Potato, 60 on
  /// phones (theirs run at 90 or 120 Hz). 0 is every refresh of the screen.
  int get effectiveFpsCap {
    if (_fpsCap != FpsCap.auto) return _fpsCap.hz;
    if (quality.autoFps == 30) return 30;
    return touchMode && !kIsWeb ? quality.autoFps : 0;
  }

  /// Legacy compatibility shim for benchmarks and tests.
  bool get reducedEffects => qualityLevel != QualityLevel.high;
  set reducedEffects(bool value) {
    qualityPreset = value ? QualityPreset.low : QualityPreset.high;
  }

  /// What is left to give up when the decorations are gone already (web DPR).
  final Resolution resolution = Resolution(setRenderScale);

  /// Native stays at 1.0 (avoiding per-frame GPU toImageSync FBO allocation,
  /// which triggers driver hangs and flicker on weak GPUs). Web scales via DPR.
  double get nativeWorldScale => 1.0;

  void _syncQualityResources({bool allowAtlasResize = false}) {
    final q = quality;
    _world.cacheBudget = q.groundCacheBudget;
    // Never rebuild sprite atlases mid-combat on Auto transitions — synchronous
    // GPU texture rebuilds during a slow frame cause driver hangs / flicker.
    if (allowAtlasResize) {
      // Auto: as sharp as the screen shows them
      final spriteRes = _preset != QualityPreset.auto ? q.spriteRes : (isSoftwareGpu ? 1.0 : (scale * dpr * 2).ceil() / 2);
      _sprites.setResolution(spriteRes);
      _shots.setResolution(spriteRes);
    }
    if (kIsWeb) {
      if (isSoftwareGpu) {
        resolution.setOverride(math.min(0.55, q.worldScale));
      } else if (_preset != QualityPreset.auto) {
        resolution.setOverride(q.worldScale);
      } else if (resolution.overridden || allowAtlasResize) {
        resolution.setOverride(0);
      }
      final targetWebFps = _fpsCap != FpsCap.auto ? _fpsCap.hz : (q.autoFps == 30 ? 30 : 0);
      if (targetWebFps != _appliedWebFps) {
        _appliedWebFps = targetWebFps;
        setFpsCap(targetWebFps);
      }
    }
  }

  /// Auto: a machine that stays slow first gives up decorations, and only when
  /// that is not enough some of the resolution. The way back is the reverse.
  void observeFrame(double seconds) {
    if (_preset != QualityPreset.auto || isSoftwareGpu) return;
    final fps = _rate.add(seconds);
    if (fps == null) return;
    final target = effectiveFpsCap == 30 ? 30.0 : 60.0;
    if (_adaptive.level == QualityLevel.low) resolution.observe(fps, target: target);
    if (_adaptive.observe(fps, target: target, mayRaise: resolution.scale == 1)) _syncQualityResources();
  }

  /// Device pixels per logical pixel (set by the game view).
  double dpr = 1;

  /// Highest resolution (pixels per world unit) of the cached ground; phones
  /// use less to spare GPU memory and fill rate.
  double? maxGroundResOverride;
  double get maxGroundRes => maxGroundResOverride ?? quality.groundRes(touch: touchMode);
  set maxGroundRes(double v) => maxGroundResOverride = v;

  /// Phones/tablets: HUD laid out around the touch controls.
  bool touchMode = false;

  /// When set, [draw] adds the time spent per phase (µs) here (benchmarks / recorder).
  Map<String, int>? profile;

  /// Worst single-frame time per phase (µs), alongside [profile].
  final Map<String, int> profileWorst = {};

  /// Benchmark hook: omit one named layer to isolate its raster cost.
  String? skipLayer;

  final Stopwatch _sw = Stopwatch();
  void _mark(String phase) {
    final p = profile;
    if (p == null) return;
    final us = _sw.elapsedMicroseconds;
    p[phase] = (p[phase] ?? 0) + us;
    if (us > (profileWorst[phase] ?? 0)) profileWorst[phase] = us;
    _sw.reset();
  }

  /// Co-op: the players' names by id. Empty in a lone run.
  Map<String, String> names = const {};

  /// Touch aiming: where the ability will land (world coords).
  AimPreview? aimPreview;

  /// Logical size of the view (Flutter takes care of the device pixel ratio).
  void resize(double width, double height) {
    w = width;
    h = height;
    // portrait screens (phones) get a tall view instead of a wide one
    scale = h > w ? math.max(w / _viewH, h / _viewWPortrait) : math.max(w / _viewW, h / _viewH);
  }

  /// Screen position (logical px) of a world point.
  (double, double) screenOf(double wx, double wy) => ((wx - camX) * scale + w / 2, (wy - camY) * scale + h / 2);

  double _prepared = 0;

  /// Makes the bitmaps a run starts with (the ground around [me] and the
  /// enemies), a slice per call. Returns how much is done, 1 at the end.
  double prepare(GameState s, Player me) {
    _syncQualityResources(allowAtlasResize: true);
    final hw = w / 2 / scale + 80, hh = h / 2 / scale + 80;
    final ground = _world.prepare(s.mapSeed, me.x - hw, me.y - hh, me.x + hw, me.y + hh, scale * dpr * nativeWorldScale, maxGroundRes);
    if (ground < 1) return ground * 0.55;
    final sprites = _sprites.prepare(winter);
    if (sprites < 1) return 0.55 + sprites * 0.35;
    if (_world.prepareOverhead()) return _prepared = math.min(0.98, math.max(0.9, _prepared) + 0.03);
    _prepared = 0;
    _shots.prepare();
    _pools.prepare();
    numbers.prepare();
    return 1;
  }

  /// The camera follows [watchId], the local player unless they are down (co-op).
  void draw(Canvas canvas, GameState s, String localId, double alpha, Effects fx, {bool hud = true, String? watchId}) {
    final q = quality;
    _world.cacheBudget = q.groundCacheBudget;
    if (profile != null) _sw..reset()..start();
    final me = s.players.firstWhere((p) => p.id == localId, orElse: () => s.players[0]);
    final view = watchId == null ? me : s.players.firstWhere((p) => p.id == watchId, orElse: () => me);
    camX = _lerp(view.px, view.x, alpha);
    camY = _lerp(view.py, view.y, alpha);

    final ctx = Ctx2D(canvas);
    _drawWorld(ctx, s, me, view, alpha, fx, q, 1.0);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    if (q.vignette && skipLayer != 'vignette') _world.drawVignette(ctx, w, h);
    if (hud && skipLayer != 'hud') drawHud(ctx, this, s, me, view, fx);
    _mark('hud+minimap');
    ctx.dispose();
  }

  void _drawWorld(Ctx2D ctx, GameState s, Player me, Player view, double alpha, Effects fx, QualitySpec q, double worldScale) {
    final t = fx.time;
    final shx = (rnd() - 0.5) * fx.shake, shy = (rnd() - 0.5) * fx.shake;
    final sc = scale;
    ctx.setTransform(sc, 0, 0, sc, w / 2 - (camX + shx) * sc, h / 2 - (camY + shy) * sc);

    final hw = w / 2 / scale + 80, hh = h / 2 / scale + 80;
    final minX = camX - hw, maxX = camX + hw, minY = camY - hh, maxY = camY + hh;
    bool vis(double x, double y, [double m = 0]) => x > minX - m && x < maxX + m && y > minY - m && y < maxY + m;

    final seed = s.mapSeed;
    _mark('setup');
    _world
      ..profile = profile
      ..profileWorst = profile != null ? profileWorst : null;
    if (skipLayer != 'ground') {
      _world.drawGround(ctx, seed, minX, minY, maxX, maxY, scale * dpr * worldScale, maxGroundRes);
      if (winter && q.snow) {
        ctx.canvas.save();
        ctx.canvas.translate(camX + shx - w / (2 * sc), camY + shy - h / (2 * sc));
        _world.drawSnow(ctx, w / sc, h / sc, t);
        ctx.canvas.restore();
      }
    }
    _mark('ground');

    // Vortices stay beneath hostile telegraphs and all combatants.
    if (skipLayer != 'telegraphs') {
      for (final z in s.zones) {
        if ((z.kind == 'vortex' || z.kind == 'singularity' || z.kind == 'hallow') && z.delay <= 0 && vis(z.x, z.y, z.r)) drawZone(ctx, z, t);
      }
      // ground telegraphs: batched pools first, so they never hide a warning
      for (final hz in s.hazards) {
        if (poolKinds.contains(hz.kind) && hz.warn <= 0 && vis(hz.x, hz.y, hz.r)) {
          _pools.add(hz, t, bubbles: q.poolBubbles);
        }
      }
      _pools.flush(ctx);
      for (final hz in s.hazards) {
        if (!(poolKinds.contains(hz.kind) && hz.warn <= 0) && vis(hz.x, hz.y, hz.r + hz.len)) {
          drawHazardGround(ctx, hz, t);
        }
      }
      for (final z in s.zones) {
        if (z.kind == 'meteor' || z.kind == 'rain') drawZone(ctx, z, t);
      }

      // auras
      for (final p in s.players) {
        if (p.dead) continue;
        // how far a teammate may stray from the Priest's prayer
        if (s.cfg.coop && p.charId == 'priest') {
          ctx.strokeStyle = rgba(characterDefs[p.charId]!.accent, 0.22);
          ctx.lineWidth = 2;
          ctx.beginPath();
          ctx.arc(_lerp(p.px, p.x, alpha), _lerp(p.py, p.y, alpha), bondRange, 0, math.pi * 2);
          ctx.stroke();
        }
        for (final wp in p.weapons) {
          if (wp.id == 'tether') {
            final (x, y) = (_lerp(p.px, p.x, alpha), _lerp(p.py, p.y, alpha));
            for (final q in tetheredMates(s, p, wp)) {
              drawTether(ctx, x, y, _lerp(q.px, q.x, alpha), _lerp(q.py, q.y, alpha), wp.r, wp.evo, t);
            }
          }
          if (wp.id != 'aura') continue;
          final x = _lerp(p.px, p.x, alpha), y = _lerp(p.py, p.y, alpha);
          final col = wp.evolved ? '#fff2b0' : '#ffe08a';
          ctx.fillStyle = rgba(col, 0.08 + math.sin(t * 3) * 0.02);
          ctx.beginPath();
          ctx.arc(x, y, wp.r, 0, math.pi * 2);
          ctx.fill();
          ctx.strokeStyle = rgba(col, 0.35);
          ctx.lineWidth = 2;
          if (q.level == QualityLevel.potato) {
            ctx.stroke();
          } else {
            ctx.setLineDash(const [10, 8]);
            ctx.lineDashOffset = -t * 30;
            ctx.stroke();
            ctx.setLineDash(const []);
          }
        }
      }

      final a = aimPreview;
      if (a != null) {
        ctx.fillStyle = 'rgba(255,140,60,0.12)';
        ctx.beginPath();
        ctx.arc(a.x, a.y, a.r, 0, math.pi * 2);
        ctx.fill();
        ctx.strokeStyle = 'rgba(255,190,110,0.9)';
        ctx.lineWidth = 3;
        ctx.setLineDash(const [12, 8]);
        ctx.lineDashOffset = -t * 40;
        ctx.stroke();
        ctx.setLineDash(const []);
        ctx.beginPath();
        ctx.moveTo(a.x - 14, a.y);
        ctx.lineTo(a.x + 14, a.y);
        ctx.moveTo(a.x, a.y - 14);
        ctx.lineTo(a.x, a.y + 14);
        ctx.stroke();
      }
      if (q.flames && skipLayer != 'flames') _world.drawFlameLayer(ctx, seed, minX, minY, maxX, maxY, t);

      // dash afterimages
      for (final g in fx.ghosts) {
        ctx.globalAlpha = (g.life / g.max) * 0.45;
        ctx.fillStyle = g.color;
        ctx.beginPath();
        ctx.arc(g.x, g.y, g.r, 0, math.pi * 2);
        ctx.fill();
      }
      ctx.globalAlpha = 1;
    }

    _mark('telegraphs/obstacles/lights');
    if (skipLayer != 'glows') {
      // glow under pickups and enemies
      ctx.globalCompositeOperation = 'lighter';
      if (q.lightGlows) _world.addLightGlows(_glows, seed, minX, minY, maxX, maxY, t);
      for (final pk in s.pickups) {
        if (pk.kind == 'xp' && !q.gemGlows) continue;
        if (pk.kind == 'coin' && !q.gemGlows) continue;
        final x = _lerp(pk.px, pk.x, alpha), y = _lerp(pk.py, pk.y, alpha);
        if (!vis(x, y)) continue;
        _glows.add(pickupColor(pk), x, y, pk.kind == 'chest' || pk.kind == 'relic' ? 50 : (pk.kind == 'xp' ? 16 : 26), 0.6);
      }
      if (q.enemyGlows) {
        for (final e in s.enemies) {
          if (!(e.boss || e.elite || e.type == 'exploder' || e.type == 'shaman')) continue;
          final x = _lerp(e.px, e.x, alpha), y = _lerp(e.py, e.y, alpha);
          if (!vis(x, y, e.radius)) continue;
          _glows.add(e.elite ? '#ffd166' : enemyColor(e), x, y, e.radius * 2.6, e.boss ? 0.5 : 0.4);
        }
        for (final p in s.players) {
          if (p.dead) continue;
          _glows.add(characterDefs[p.charId]!.accent, _lerp(p.px, p.x, alpha), _lerp(p.py, p.y, alpha), 46, 0.35);
        }
      }
      _glows.flush(ctx.canvas);
      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = 'source-over';
    }

    if (skipLayer != 'pickups') {
      for (final pk in s.pickups) {
        final x = _lerp(pk.px, pk.x, alpha), y = _lerp(pk.py, pk.y, alpha);
        if (!vis(x, y)) continue;
        if (pk.kind == 'xp') {
          _gems.add(pk, x, y, t);
        } else if (pk.kind == 'coin') {
          _shots.addCoin(x, y + math.sin(t * 4 + pk.id) * 2, 7, t + pk.id);
        } else {
          drawPickup(ctx, pk, x, y, t);
        }
      }
      _gems.flush(ctx);
      _shots.flush(ctx);
      for (final z in s.zones) {
        if (z.kind == 'nova' || z.kind == 'nova2' || z.kind == 'nova3' || z.kind == 'bash' || z.kind == 'raise') drawZone(ctx, z, t);
      }
      for (final tu in s.turrets) {
        if (!vis(tu.x, tu.y)) continue;
        final owner = findPlayer(s, tu.owner);
        final evo = owner?.weapons.where((w) => w.id == 'turret').firstOrNull?.evo ?? '';
        drawTurret(ctx, tu, t, evo, owner != null && isOverclocked(owner));
      }
    }

    _mark('glows+pickups+zones');
    if (skipLayer != 'enemies') {
      ctx.imageSmoothingQuality = 'low';
      _drawTies(ctx, s, alpha, t);
      // enemies, nearest local player provides the facing direction
      final elites = <(double, double, double)>[];
      for (final e in s.enemies) {
        final x = _lerp(e.px, e.x, alpha), y = _lerp(e.py, e.y, alpha);
        if (!vis(x, y, e.radius * 2)) continue;
        final dx = view.x - x, dy = view.y - y;
        final time = t + e.id * 0.1;
        if (_sprites.add(e, x, y, time, dx, dy, winter)) {
          if (e.elite) elites.add((x, y, e.radius));
          continue;
        }
        _live.add((e, x, y, dx, dy));
      }
      _sprites.flush(ctx);
      if (elites.isNotEmpty) drawEliteRings(ctx, elites, t);
      // the big and special ones stand out above the crowd
      for (final (e, x, y, dx, dy) in _live) {
        var d = hypot(dx, dy);
        if (d == 0) d = 1;
        drawEnemy(ctx, e, x, y, t + e.id * 0.1, dx / d, dy / d, winter: winter);
      }
      _live.clear();
      ctx.imageSmoothingQuality = 'medium';
      for (final m in s.minions) {
        final mx = _lerp(m.px, m.x, alpha), my = _lerp(m.py, m.y, alpha);
        if (vis(mx, my, 20)) _minions.add(m, mx, my, t);
      }
      _minions.flush(ctx);

      for (final p in s.players) {
        if (p.dead) continue;
        final x = _lerp(p.px, p.x, alpha), y = _lerp(p.py, p.y, alpha);
        drawPlayer(ctx, p, x, y, t);
        _drawPlayerBar(ctx, p, x, y);
        if (isSheltered(s, p)) _drawShelter(ctx, x, y, p.radius, t);
        if (!identical(p, me)) _drawName(ctx, p, x, y);
      }
    }

    _mark('enemies+players');
    if (skipLayer != 'canopies') {
      _world.drawOverhead(ctx, seed, minX, minY, maxX, maxY, camX, camY, t, sway: q.treeSway);
    }

    if (skipLayer != 'projectiles') {
      for (final z in s.zones) {
        if (z.kind == 'slash' || z.kind == 'slash2' || z.kind == 'slash3' || z.kind == 'bolt' || z.kind == 'smite' || z.kind == 'smite2') drawZone(ctx, z, t);
      }

      for (final pr in s.projectiles) {
        final x = _lerp(pr.px, pr.x, alpha), y = _lerp(pr.py, pr.y, alpha);
        if (vis(x, y, pr.radius) && !_shots.add(pr, x, y)) drawProjectile(ctx, pr, x, y);
      }
      for (final b in s.eprojectiles) {
        final x = _lerp(b.px, b.x, alpha), y = _lerp(b.py, b.y, alpha);
        if (vis(x, y, b.r) && !_shots.addHostile(b, x, y)) drawEnemyProjectile(ctx, b, x, y);
      }
      _shots.flush(ctx);
      for (final hz in s.hazards) {
        if (vis(hz.x, hz.y, hz.r + hz.len + 60)) drawHazardAir(ctx, hz, t);
      }
    }

    _mark('canopies+projectiles');
    if (skipLayer != 'particles') {
      // Keep hostile shots prominent even in Low and Potato modes.
      ctx.globalCompositeOperation = 'lighter';
      if (q.playerProjGlows) {
        for (final pr in s.projectiles) {
          final x = _lerp(pr.px, pr.x, alpha), y = _lerp(pr.py, pr.y, alpha);
          if (vis(x, y)) _glows.add(projectileColor(pr.kind), x, y, pr.radius * 3.2, 0.55);
        }
      }
      for (final b in s.eprojectiles) {
        if (b.kind == 'stone') continue; // the rest shine, rocks don't
        final x = _lerp(b.px, b.x, alpha), y = _lerp(b.py, b.y, alpha);
        if (vis(x, y)) _glows.add(eprojColor(b.kind), x, y, b.r * 3.5, 0.6);
      }
      _glows.flush(ctx.canvas);
      for (final p in fx.particles) {
        if (!vis(p.x, p.y)) continue;
        _squares.add(tinted(p.color, p.life / p.max), p.x, p.y, p.size);
      }
      _squares.flush(ctx.canvas);
      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = 'source-over';

      for (final r in fx.rings) {
        if (!vis(r.x, r.y, r.maxR)) continue;
        final k = r.life / r.max;
        ctx.strokeStyle = rgba(r.color, k);
        ctx.lineWidth = r.width * k + 1;
        ctx.beginPath();
        ctx.arc(r.x, r.y, r.r + (r.maxR - r.r) * (1 - k * k), 0, math.pi * 2);
        ctx.stroke();
      }
    }

    _mark('proj glows+particles+rings');
    if (skipLayer != 'texts') {
      ctx.textAlign = 'center';
      ctx.lineJoin = 'round';
      final firstNumber = math.max(0, fx.texts.length - q.maxDamageNumbers);
      for (var i = 0; i < fx.texts.length; i++) {
        final ft = fx.texts[i];
        // Retain player damage, healing, dodge and other status messages.
        if (i < firstNumber && (ft.color == '#ffffff' || ft.color == '#ff9a3d' || ft.color == '#ffd166')) continue;
        if (!vis(ft.x, ft.y)) continue;
        final k = ft.life / ft.max;
        if (NumberBatch.has(ft.text)) {
          numbers.add(ft.text, ft.x, ft.y, ft.size, ft.color, math.min(1, k * 2));
          continue;
        }
        ctx.globalAlpha = math.min(1, k * 2);
        ctx.font = 'bold ${jsNum(ft.size)}px system-ui, sans-serif';
        ctx.lineWidth = 3;
        ctx.strokeStyle = 'rgba(0,0,0,0.7)';
        ctx.strokeText(ft.text, ft.x, ft.y);
        ctx.fillStyle = ft.color;
        ctx.fillText(ft.text, ft.x, ft.y);
      }
      ctx.globalAlpha = 1;
      numbers.flush(ctx.canvas);
    }
    _mark('float texts');
  }

  /// Chains from a warded boss to the anchors that hold its ward.
  void _drawTies(Ctx2D ctx, GameState s, double alpha, double t) {
    for (final b in s.enemies) {
      final anchor = b.anchorT > 0 ? bossScripts[b.type]?.anchor : null;
      if (anchor == null) continue;
      final bx = _lerp(b.px, b.x, alpha), by = _lerp(b.py, b.y, alpha);
      for (final o in s.enemies) {
        if (o.type != anchor || o.dead) continue;
        for (final (width, color, dash) in [(7.0, '#0b0910', const <double>[]), (3.5, bossAccent(b.type), const <double>[14, 7])]) {
          ctx.strokeStyle = color;
          ctx.lineWidth = width;
          ctx.setLineDash(dash);
          ctx.lineDashOffset = -t * 60;
          ctx.beginPath();
          ctx.moveTo(o.x, o.y);
          ctx.quadraticCurveTo((o.x + bx) / 2, (o.y + by) / 2 + 24, bx, by);
          ctx.stroke();
        }
        ctx.setLineDash(const []);
      }
    }
  }

  /// A teammate's name over their head.
  void _drawName(Ctx2D ctx, Player p, double x, double y) {
    final name = names[p.id];
    if (name == null) return;
    ctx.font = 'bold 14px system-ui, sans-serif';
    ctx.textAlign = 'center';
    ctx.lineJoin = 'round';
    ctx.lineWidth = 3;
    ctx.strokeStyle = '#0b0910';
    ctx.strokeText(name, x, y - p.radius * 2.6);
    ctx.fillStyle = characterDefs[p.charId]!.accent;
    ctx.fillText(name, x, y - p.radius * 2.6);
  }

  /// The ring around a hero who is choosing and cannot be hurt (co-op).
  void _drawShelter(Ctx2D ctx, double x, double y, double r, double t) {
    for (final (color, width) in const [('#0b0910', 5.0), ('#a9cdf5', 2.2)]) {
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.setLineDash(const [13, 7]);
      ctx.lineDashOffset = -t * 24;
      ctx.beginPath();
      ctx.arc(x, y, r * 2.1, 0, math.pi * 2);
      ctx.stroke();
    }
    ctx.setLineDash(const []);
  }

  void _drawPlayerBar(Ctx2D ctx, Player p, double x, double y) {
    if (p.hp >= p.stats.maxHp) return;
    const bw = 34.0;
    final k = math.max(0.0, p.hp / p.stats.maxHp);
    final top = y + p.radius + 8;
    ctx.fillStyle = '#0b0910';
    ctx.fillRect(x - bw / 2 - 2, top - 2, bw + 4, 8);
    ctx.fillStyle = k > 0.3 ? '#d2384a' : '#ff3326';
    ctx.fillRect(x - bw / 2, top, bw * k, 4);
    ctx.fillStyle = 'rgba(255,233,214,0.4)';
    ctx.fillRect(x - bw / 2, top, bw * k, 1.3);
  }

  void dispose() {
    _sprites.clear();
    _gems.clear();
    _glows.clear();
    _squares.clear();
    numbers.clear();
    _shots.clear();
    _minions.clear();
    _pools.clear();
    baked.clear();
    _world.dispose();
    minimap.dispose();
    portrait.dispose();
  }
}
