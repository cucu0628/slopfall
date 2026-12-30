// Runs one game: fixed-timestep simulation, event -> effects translation and
// rendering. In demo mode a simple bot drives the player (main menu backdrop).
// In co-op the ticks come out of a lockstep (net/lockstep.dart) that keeps
// every player's machine on the same run.

import 'dart:math' as math;
import 'dart:ui' show Canvas;

import 'package:nightfall_sim/nightfall_sim.dart';

import '../net/lockstep.dart';
import '../net/room.dart';
import '../perf/perf_recorder.dart';
import '../render/bosses/index.dart' show bossAccent;
import '../render/effects.dart';
import '../render/renderer.dart';
import 'input.dart';
import 'touch.dart';

const String localId = 'p1';

/// In co-op the others fight on while someone picks a card: the first one is
/// taken for a player who has not chosen after this many seconds.
const double choiceTime = 30;

/// What the session needs from the audio engine.
abstract interface class SoundSink {
  /// [pan] is where it sounds from (-1 left, 1 right), [gain] how loud it is there.
  void play(String name, {double pan, double gain});
}

class Session {
  final String charId;
  final Renderer renderer;
  final Input? input;
  final SoundSink? sound;
  final void Function(GameState s)? onFrame;
  final void Function(GameState s)? onGameOver;
  final CoopRun? coop;
  final PerfRecorder? perf;
  final Stopwatch _perfSw = Stopwatch();

  /// Co-op: the player is in a menu while the run goes on, so their hero gets
  /// no commands (other than a chosen card).
  bool away = false;

  /// Replaced as a whole when a co-op guest has to be put right.
  late GameState state;
  final Effects fx = Effects();
  bool paused = false;
  double _acc = 0;
  double _overT = 0;
  bool _overFired = false;
  double _lastDodge = -1;
  double _sendAcc = 0;

  /// A guest's reserve against an uneven connection, in ticks, and how long
  /// it has been waiting for the next one.
  double _cushion = 2, _dry = 0;

  /// A guest's own hero as this player sees them: already where the commands
  /// on their way to the host will take them. [_offX], [_offY] is what is left
  /// of the last surprises, on its way to 0, so that the hero never jumps.
  Player? _ahead;
  double _offX = 0, _offY = 0;

  // the chest or cards waiting for the player, for how long, and whether the
  // answer is already on its way
  Object? _decision;
  double _decisionT = 0;
  bool _decided = false;

  bool get demo => input == null;

  Session(this.charId, this.renderer, {this.input, this.sound, this.onFrame, this.onGameOver, this.coop, this.perf, GameState? initial}) {
    renderer.names = {
      if (coop != null)
        for (final m in coop!.team) m.id: m.name,
    };
    if (coop != null) {
      state = coop!.createState();
      return;
    }
    final seed = math.Random().nextInt(1 << 31);
    state = initial ?? createGame(seed, [PlayerSetup(localId, charId)], godMode: input == null);
  }

  String get myId => coop?.myId ?? localId;

  Player get me => _player(myId);

  Player _player(String id) => state.players.firstWhere((p) => p.id == id, orElse: () => state.players[0]);

  /// Who the camera follows: the player, or a teammate while they are down.
  Player get watched => coop != null && me.dead ? livingPlayers(state).firstOrNull ?? me : me;

  InputCmd _command() {
    final s = state;
    final me = this.me;
    final inp = input;
    if (inp == null) return _botCommand();
    final (hx, hy) = here;
    final (sx, sy) = renderer.screenOf(hx, hy);
    final cmd = inp.sample(sx, sy, renderer.scale);
    if (inp.usingTouch) {
      final cast = inp.lastCast;
      if (cast != null && cast.dragged) {
        // aimed by dragging the ability button
        final (ax, ay) = _touchAimOffset(cast.dx, cast.dy);
        cmd
          ..ax = ax
          ..ay = ay;
      } else {
        // no mouse on touch screens: aim at the nearest enemy, else straight ahead
        final e = nearestEnemy(s, hx, hy, 700);
        cmd
          ..ax = e != null ? e.x - hx : me.fx * 120
          ..ay = e != null ? e.y - hy : me.fy * 120;
      }
    }
    return cmd;
  }

  /// Ability-button drag (px) to a world offset; full drag = max meteor range,
  /// kept inside the visible area so the target is always on screen.
  (double, double) _touchAimOffset(double dx, double dy) {
    const k = meteorRange / aimDrag;
    final r = renderer;
    final hw = (r.w / 2 / r.scale) * 0.9, hh = (r.h / 2 / r.scale) * 0.9;
    return (math.max(-hw, math.min(hw, dx * k)), math.max(-hh, math.min(hh, dy * k)));
  }

  /// Target marker while the player drags the ability button.
  void _updateAimPreview() {
    final t = input?.touch;
    final me = this.me;
    if (t == null || !t.aiming || !t.aimDragged || me.dead) {
      renderer.aimPreview = null;
      return;
    }
    final (ax, ay) = _touchAimOffset(t.aimDX, t.aimDY);
    final (hx, hy) = here;
    final r = 170 * me.stats.area * (1 + 0.12 * (me.abilityLevel - 1));
    renderer.aimPreview = AimPreview(hx + ax, hy + ay, r);
  }

  InputCmd _botCommand() {
    final s = state;
    final p = me;
    var rx = math.cos(s.time / 4), ry = math.sin(s.time / 4);
    for (final e in s.enemies) {
      final dx = p.x - e.x, dy = p.y - e.y, d2 = dx * dx + dy * dy;
      if (d2 < 160 * 160) {
        rx += (dx / d2) * 300;
        ry += (dy / d2) * 300;
      }
    }
    final e = nearestEnemy(s, p.x, p.y, 500);
    return InputCmd(
      mx: rx,
      my: ry,
      ax: e != null ? e.x - p.x : 100,
      ay: e != null ? e.y - p.y : 0,
      ability: e != null && s.tick % 600 < 5,
      choose: p.deciding ? s.tick % 3 : -1,
    );
  }

  /// A command for the co-op lockstep. Unlike in a lone run it may take effect
  /// a few ticks later: a choice is sent once, not again until the next one is due.
  InputCmd _coopCommand() {
    final me = this.me;
    final cmd = away ? InputCmd(ax: me.ax, ay: me.ay, choose: input?.takeChoice() ?? -1) : _command();
    final Object? decision = me.chests.firstOrNull ?? me.choices;
    if (!identical(decision, _decision)) {
      _decision = decision;
      _decisionT = 0;
      _decided = false;
    }
    if (decision == null || _decided) return cmd..choose = -1;
    if (cmd.choose < 0 && _decisionT > choiceTime) cmd.choose = 0;
    _decided = cmd.choose >= 0;
    return cmd;
  }

  void _tick(Map<String, InputCmd> inputs) {
    final s = state;
    step(s, inputs);
    _handleEvents(s.events);
    for (final p in s.players) {
      if (p.dashT > 0 && s.tick % 2 == 0) fx.ghost(p.x, p.y, p.radius, characterDefs[p.charId]!.accent);
    }
  }

  void _advance(double real) {
    _acc += real;
    var n = 0;
    while (_acc >= dt60 && n < 5) {
      _tick({localId: _command()});
      _acc -= dt60;
      n++;
    }
    if (n == 5) _acc = 0;
  }

  /// Ticks a hero runs ahead of the host at most; then they wait.
  static const _farthest = 40;

  void _advanceCoop(double real, CoopRun run) {
    final link = run.link;
    if (link.leads) return _runTicks(real, run);
    _decisionT += real;
    _sendAcc += real;
    while (_sendAcc >= dt60) {
      _sendAcc -= dt60;
      link.sendInput(_coopCommand());
    }
    // the same moment before and after the host's news: the difference is what
    // nobody could foresee
    final expected = foresee(state, me, link.pending.take(_farthest));
    _runTicks(real, run);
    final now = _ahead = foresee(state, me, link.pending.take(_farthest));
    _offX += expected.x - now.x;
    _offY += expected.y - now.y;
    final fade = hypot(_offX, _offY) > 250 ? 0.0 : math.exp(-real * 4);
    _offX *= fade;
    _offY *= fade;
  }

  /// Where the player sees their hero.
  (double, double) get here {
    final a = _ahead;
    if (a == null) return (me.x, me.y);
    // between two commands, or waiting
    final f = coop!.link.pending.length > _farthest ? 1.0 : math.min(1.0, _sendAcc / dt60);
    return (a.px + (a.x - a.px) * f + _offX, a.py + (a.y - a.py) * f + _offY);
  }

  /// Milliseconds after which a frame stops catching up with the host.
  static const _budget = 12;

  void _runTicks(double real, CoopRun run) {
    final link = run.link;
    if (link.leads) _decisionT += real;
    link.elapsed(real);
    // a guest that has fallen behind plays a little faster, or much faster
    // after a longer break, until it is back with the others
    _cushion = math.max(2, _cushion - real * 0.1);
    final late = link.backlog - _cushion.round();
    final most = late > 30 ? 30 : 12;
    _acc += late <= 0 ? real : (late > 30 ? most * dt60 : real * (1 + 0.1 * late));
    var n = 0;
    final spent = Stopwatch()..start();
    while (_acc >= dt60 && n < most) {
      // catching up must not hold up the picture: a slow computer would fall
      // further behind with every frame
      if (n * dt60 >= real && spent.elapsedMilliseconds >= _budget) {
        _acc = dt60;
        return;
      }
      if (link.leads) link.sendInput(_coopCommand());
      switch (link.next(state)) {
        case null:
          // nothing here yet: run it the moment it comes
          _acc = dt60;
          _dry += real;
          return;
        case StateStep(state: final fresh):
          state = fresh;
        case TickStep(:final inputs, :final left):
          for (final id in left) {
            dropPlayer(state, id);
            fx.toast('${run.nameOf(id)} has left', 'The fight goes on', '#c1b3a5');
          }
          // a gap in what arrives: keep as much in hand from now on
          if (!link.leads && _dry > 1.5 * dt60 && _dry < 0.5) _cushion = math.max(_cushion, math.min(12, _dry / dt60 + 1));
          _dry = 0;
          _tick(inputs);
          link.ran(state);
          _acc -= dt60;
          n++;
      }
    }
    if (n == most) _acc = 0;
  }

  /// Advances by [real] seconds of wall time (capped) and lets the renderer catch up.
  void update(double real) {
    real = math.min(0.1, real);
    final p = perf;
    if (!paused) {
      final q = renderer.quality;
      fx
        ..reducedEffects = renderer.reducedEffects
        ..maxParticles = q.maxParticles
        ..particleScale = q.particleScale
        ..maxTexts = q.maxDamageNumbers;
      if (p != null) _perfSw..reset()..start();
      final run = coop;
      run == null ? _advance(real) : _advanceCoop(real, run);
      _bossSound(real);
      fx.update(real);
      if (p != null) p.recordSimUs(_perfSw.elapsedMicroseconds);
    }
    final s = state;
    if (input != null) _updateAimPreview();
    onFrame?.call(s);

    if (s.gameOver && !_overFired) {
      _overT += real;
      if (_overT > 1.6) {
        _overFired = true;
        onGameOver?.call(s);
      }
    } else if (!s.gameOver) {
      _overT = 0;
      _overFired = false; // a co-op guest had it wrong
    }
  }

  void paint(Canvas canvas) {
    final s = state;
    final p = perf;
    final alpha = paused || isFrozen(s) || s.gameOver ? 1.0 : math.min(1.0, _acc / dt60);
    void draw() {
      if (p != null) {
        renderer.profile = p.recording ? p.phaseUs : null;
        _perfSw..reset()..start();
      }
      renderer.draw(canvas, s, myId, alpha, fx, hud: input != null, watchId: watched.id);
      if (p != null) {
        p.recordDrawUs(_perfSw.elapsedMicroseconds);
        if (p.recording) {
          for (final e in renderer.profileWorst.entries) {
            if (e.value > (p.phaseWorstUs[e.key] ?? 0)) p.phaseWorstUs[e.key] = e.value;
          }
          renderer.profileWorst.clear();
        }
      }
    }
    final a = _ahead, mePlayer = me;
    if (a == null || mePlayer.dead) return draw();
    // drawn ahead of the run, which must not notice
    final was = (mePlayer.x, mePlayer.y, mePlayer.px, mePlayer.py, mePlayer.fx, mePlayer.fy);
    final (hx, hy) = here;
    mePlayer
      ..px = hx - (a.x - a.px) * alpha
      ..py = hy - (a.y - a.py) * alpha
      ..x = mePlayer.px + a.x - a.px
      ..y = mePlayer.py + a.y - a.py
      ..fx = a.fx
      ..fy = a.fy;
    try {
      draw();
    } finally {
      mePlayer
        ..x = was.$1
        ..y = was.$2
        ..px = was.$3
        ..py = was.$4
        ..fx = was.$5
        ..fy = was.$6;
    }
  }

  final _bossRandom = math.Random();
  double _bossDelay = 7;

  void _bossSound(double elapsed) {
    if (sound == null || state.gameOver || isFrozen(state) || me.dead) return;
    _bossDelay -= elapsed;
    if (_bossDelay > 0) return;
    _bossDelay = 7 + _bossRandom.nextDouble() * 5;
    final view = watched;
    Enemy? closest;
    var distance = 1100.0 * 1100;
    for (final e in state.enemies) {
      if (e.dead || !enemyDefs[e.type]!.boss) continue;
      final dx = view.x - e.x, dy = view.y - e.y;
      final d = dx * dx + dy * dy;
      if (d < distance) {
        closest = e;
        distance = d;
      }
    }
    if (closest != null) _playAt('growl', closest.x, closest.y);
  }

  /// Plays a sound of the world at (x, y): from its side, and quieter the
  /// farther it is from the hero, down to nothing outside the picture.
  void _playAt(String name, double x, double y, [double gain = 1]) {
    final view = watched, dx = x - view.x, dy = y - view.y;
    final near = 1 - math.sqrt(dx * dx + dy * dy) / 1100;
    if (near > 0) sound?.play(name, pan: (dx / 1000).clamp(-0.6, 0.6), gain: gain * math.min(1, 0.25 + near));
  }

  void _handleEvents(List<SimEvent> events) {
    final snd = sound, s = state;
    final me = this.me, view = watched;
    var announcedBosses = false;
    for (final ev in events) {
      switch (ev) {
        case HitEvent():
          if ((ev.x - view.x).abs() < 900 && (ev.y - view.y).abs() < 600) {
            if (ev.dot) {
              fx.text(ev.x, ev.y, '${ev.v}', '#ff9a3d', 11, 0.5);
            } else {
              fx.text(ev.x, ev.y, '${ev.v}', ev.crit ? '#ffd166' : '#ffffff', ev.crit ? 18 : 13);
            }
            if (ev.crit) fx.burst(ev.x, ev.y, '#ffd166', 3, 120, 2, 0.3);
          }
          // what burns or bleeds is not struck again and again
          if (!ev.dot) _playAt('hit', ev.x, ev.y, ev.crit ? 1.4 : 1);
        case KillEvent():
          final color = enemyDefs[ev.type]?.color ?? '#fff';
          if (ev.boss && ev.type == 'goldfang') {
            fx.burst(ev.x, ev.y, '#ffc83d', 90, 520, 6, 1.3);
            fx.ring(ev.x, ev.y, 260, '#ffc83d', 0.8, 12);
            fx.addShake(18);
            fx.banner('Goldfang caught!', 'He dropped his treasure. Grab it!', '#ffc83d', 3);
            snd?.play('victory');
            snd?.play('coin');
          } else if (ev.boss) {
            fx.burst(ev.x, ev.y, color, 80, 500, 7, 1.2);
            fx.burst(ev.x, ev.y, '#ffffff', 40, 300, 4, 0.8);
            fx.ring(ev.x, ev.y, 300, color, 0.8, 14);
            fx.addShake(22);
            fx.banner('Boss defeated', '${enemyDefs[ev.type]!.name} has fallen', '#f0c070', 3);
            snd?.play('victory');
            snd?.play('explode');
          } else {
            fx.burst(ev.x, ev.y, color, ev.elite ? 30 : 7, ev.elite ? 260 : 150, ev.elite ? 5 : 3);
            _playAt('kill', ev.x, ev.y, ev.elite ? 1.6 : 1);
          }
        case PlayerHurtEvent():
          if (ev.pid == myId) {
            fx.hurtFlash = 0.55;
            fx.addShake(5);
            fx.text(me.x, me.y - 24, '-${ev.v}', '#ff4d4d', 16);
            snd?.play('hurt');
          }
        case PlayerDeathEvent():
          final p = _player(ev.pid), mine = identical(p, me);
          fx.burst(p.x, p.y, characterDefs[p.charId]!.accent, 60, 300, 5, 1.2);
          fx.addShake(mine ? 16 : 6);
          snd?.play('death');
          if (!mine) fx.toast('${coop?.nameOf(ev.pid)} has fallen', 'Hold out until the next wave', '#e8737c');
        case ReviveEvent():
          final p = _player(ev.pid);
          fx.ring(p.x, p.y, 130, '#6bff8f', 0.7, 8);
          fx.burst(p.x, p.y, characterDefs[p.charId]!.accent, 40, 240, 4, 0.9);
          if (ev.pid == myId) {
            fx.toast('Back on your feet', ev.by == null ? 'Your team held out' : '${coop?.nameOf(ev.by!)} called you back', '#8bdf7a');
            snd?.play('levelup');
          }
        case HealEvent():
          if (ev.pid == myId) fx.text(me.x, me.y - 24, '+${ev.v}', '#6bff8f', 15);
        case VigorEvent():
          if (ev.pid != myId) break;
          fx.toast('+${jsNum(ev.v)} max HP', 'Surviving the night hardens you', '#8bdf7a');
          fx.ring(me.x, me.y, 110, '#6bff8f', 0.6, 6);
        case LevelUpEvent():
          if (ev.pid == myId) {
            fx.ring(me.x, me.y, 120, '#4fa3ff', 0.5, 6);
            snd?.play('levelup');
          }
        case WaveEvent():
          if (!ev.boss) {
            fx.banner('Wave ${ev.n}', ev.n == 1 ? 'Survive the night' : 'They grow stronger...', '#f4ead8', 2.2);
            snd?.play('wave');
          }
        case BossEvent():
          if (ev.id == 'goldfang') {
            fx.banner(ev.name, 'A secret merchant! Catch him before he escapes', '#ffc83d', 3.5);
            snd?.play('coin');
            break;
          }
          // A whole lineup arrives in one tick. Give it one entrance.
          if (announcedBosses) break;
          announcedBosses = true;
          final names = events.whereType<BossEvent>().map((boss) => boss.name).toList();
          fx.announceBosses(names, s.wave.n);
          fx.addShake(10);
          snd?.play('boss');
        case BossPhaseEvent():
          final accent = bossAccent(ev.id);
          fx.banner(ev.name, '${enemyDefs[ev.id]!.name}, phase ${ev.phase + 1}', accent, 2.2);
          fx.burst(ev.x, ev.y, accent, 60, 460, 6, 1);
          fx.burst(ev.x, ev.y, enemyDefs[ev.id]!.color, 40, 320, 5, 0.9);
          fx.ring(ev.x, ev.y, 340, accent, 0.7, 16);
          fx.ring(ev.x, ev.y, 200, '#ffffff', 0.45, 8);
          snd?.play('phase');
        case EscapeEvent():
          fx.burst(ev.x, ev.y, '#ffc83d', 50, 300, 4, 0.9);
          fx.banner('He got away!', '${ev.name} vanished with all his gold...', '#b4a796', 3);
          snd?.play('coin');
        case UniqueEvent():
          if (ev.pid != myId) break;
          fx.banner('Unique item!', ev.name, '#ffc83d', 3.5);
          fx.toast(ev.name, ev.desc);
          fx.ring(me.x, me.y, 220, '#ffc83d', 0.8, 10);
          fx.burst(me.x, me.y, '#ffc83d', 60, 320, 5, 1);
          snd?.play('chest');
        case ExplodeEvent():
          fx.ring(ev.x, ev.y, ev.r, ev.color, 0.45, ev.r > 300 ? 20 : 8);
          if (ev.color != '#2ee6c5') {
            fx.burst(ev.x, ev.y, ev.color, math.min(50, 10 + ev.r / 8), ev.r * 2.5, 4, 0.5);
            _playAt('explode', ev.x, ev.y, (ev.r / 160).clamp(0.5, 1.6));
          }
        case PickupEvent():
          if (ev.pid != myId) break;
          if (ev.kind == 'xp') {
            snd?.play('gem');
          } else if (ev.kind == 'coin') {
            snd?.play('coin');
          } else if (ev.kind != 'chest' && ev.kind != 'relic') {
            snd?.play('pickup');
            final label = ev.kind == 'heal' ? 'HEAL' : (ev.kind == 'magnet' ? 'MAGNET' : 'BOMB!');
            fx.text(me.x, me.y - 34, label, '#ffffff', 16, 1);
          }
        case ChestEvent():
          if (ev.pid != myId) break;
          // what is inside is shown by the chest screen, with its own sounds
          fx.burst(me.x, me.y, chestTiers[ev.tier].color, 40, 260, 4, 0.9);
        case EvolveEvent():
          if (ev.pid != myId) break;
          fx.banner('Evolution!', ev.name, '#f0c070', 3);
          fx.ring(me.x, me.y, 200, '#ffd166', 0.7, 10);
          snd?.play('victory');
        case AbilityEvent():
          final p = _player(ev.pid);
          fx.ring(p.x, p.y, 90, characterDefs[p.charId]!.accent, 0.35, 6);
          if (ev.pid == myId) snd?.play('ability');
        case DashEvent():
          if (ev.pid == myId) snd?.play('dash');
        case DodgeEvent():
          if (ev.pid == myId && fx.time - _lastDodge > 0.4) {
            _lastDodge = fx.time;
            fx.text(me.x, me.y - 30, 'DODGE!', '#9ad8ff', 17, 0.8);
            snd?.play('dash', gain: 0.7);
          }
        case SfxEvent():
          if (ev.pid == null || ev.pid == myId) snd?.play(ev.name);
        case ShakeEvent():
          fx.addShake(ev.v);
      }
    }
  }
}
