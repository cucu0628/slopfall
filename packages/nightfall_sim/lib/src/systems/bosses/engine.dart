// How a boss fight runs. A boss has three phases; each deals its attacks
// ("moves") from a shuffled deck, so no two rounds look alike and nothing
// repeats back to back. Losing enough HP breaks a phase: the boss is warded
// for a moment, transforms and draws from a new deck. Its biggest attacks
// leave it exposed for a while, which is when to hit it.
//
// A move is a function called every tick until it returns true. All it knows
// lives on the Enemy (`state` = step, `t` = time in that step, t2, t3, tx, ty,
// sx, sy free to use), so a fight can be saved at any moment.

import 'dart:math' as math;

import '../../combat.dart' show waveScale;
import '../../entities.dart';
import '../../fdlibm.dart';
import '../../js.dart';
import '../../rng.dart';
import '../../types.dart';

const double tau = math.pi * 2;

/// HP share at which phase 1 and phase 2 end.
const List<double> phaseFloors = [0.66, 0.33];

/// Seconds a boss cannot be hurt while it changes.
const double phaseWard = 1.7;

/// Damage an exposed boss takes.
const double exposedMul = 1.5;

/// Anchors (soul jars, eyelets) that keep a boss warded break on their own
/// after this long, so a build that cannot reach them is not stuck.
const double anchorTime = 14;

/// Further away than this a boss stops walking and uses its fastest move.
const double _chaseFrom = 700;

class BossTick {
  final GameState s;
  final Enemy e;
  final Player target;
  final double d; // distance to target
  final double nx; // unit vector toward target
  final double ny;
  final double sp; // current move speed (slows applied)
  final double dt;
  const BossTick(this.s, this.e, this.target, this.d, this.nx, this.ny, this.sp, this.dt);

  int get phase => e.phase;
  double get toTarget => jsAtan2(ny, nx);

  /// On to step [state] of the move.
  void go(int state) {
    e.state = state;
    e.t = 0;
  }

  /// Runs [act] every [gap] seconds, the first time at once.
  void every(double gap, void Function() act) {
    e.t2 -= dt;
    if (e.t2 > 0) return;
    e.t2 += gap;
    act();
  }

  /// Winded or stuck: stands still and takes more damage.
  void expose(double time) => e.exposed = math.max(e.exposed, time);

  /// [act] for every boss hazard: they all vanish with the boss.
  Hazard hazard(
    String kind, {
    double? x,
    double? y,
    required double dmg,
    double r = 0,
    double w = 16,
    double speed = 0,
    double ang = 0,
    double angVel = 0,
    double len = 0,
    double warn = 0,
    double life = 0.3,
    String leaves = '',
  }) => addHazard(
    s,
    kind,
    x: x ?? e.x,
    y: y ?? e.y,
    dmg: e.dmg * dmg,
    src: e.id,
    r: r,
    w: w,
    speed: speed,
    ang: ang,
    angVel: angVel,
    len: len,
    warn: warn,
    life: life,
  )..leaves = leaves;

  /// A shockwave from the boss; [gap] leaves a safe opening of that half
  /// angle toward [ang].
  void wave(double speed, double dmg, {double life = 1.6, double gap = 0, double ang = 0}) =>
      hazard('ring', r: e.radius, w: 14, speed: speed, life: life, dmg: dmg, len: gap, ang: ang);

  /// A shockwave with its opening [off] to one side of the hero.
  void gapWave(double speed, double dmg, {double life = 1.6, double gap = 0.5, double off = 0.6}) =>
      wave(speed, dmg, life: life, gap: gap, ang: toTarget + (rand(s) < 0.5 ? -off : off));

  void shots(int n, double speed, double dmg, double offset, String kind) {
    for (var i = 0; i < n; i++) {
      final a = offset + (i * tau) / n;
      addEnemyProjectile(s, kind, e.x, e.y, jsCos(a) * speed, jsSin(a) * speed, e.dmg * dmg, 8, 6);
    }
  }

  void fan(int n, double spread, double speed, double dmg, String kind, {double r = 8, double life = 4, double turn = 0}) {
    for (var i = 0; i < n; i++) {
      final a = toTarget + turn + (i - (n - 1) / 2) * spread;
      addEnemyProjectile(s, kind, e.x, e.y, jsCos(a) * speed, jsSin(a) * speed, e.dmg * dmg, r, life);
    }
  }

  /// Summons a ring of enemies, unless the night is full already.
  void summon(String type, int n, double dist, {bool elite = false}) {
    if (s.enemies.length >= 550) return;
    final a0 = rand(s) * tau;
    for (var i = 0; i < n; i++) {
      final a = a0 + (i * tau) / n;
      spawnEnemy(s, type, e.x + jsCos(a) * dist, e.y + jsSin(a) * dist, waveScale(s.wave.n), elite);
    }
  }

  void run(double dx, double dy, double speed) {
    e.x += dx * speed * dt;
    e.y += dy * speed * dt;
  }

  /// Keeps between [near] and [far] and circles there.
  void strafe(double near, double far, [double pace = 0.6]) {
    final side = jsSin(s.time * 0.5) > 0 ? 1 : -1;
    if (d > far) {
      run(nx, ny, sp);
    } else if (d < near) {
      run(-nx, -ny, sp);
    } else {
      run(-ny * side, nx * side, sp * pace);
    }
  }
}

typedef BossMove = bool Function(BossTick b);

class BossPhase {
  final String name;

  /// The deck, by move name.
  final List<String> moves;

  /// Pause between two moves.
  final double rest;
  const BossPhase(this.name, this.rest, this.moves);
}

class BossScript {
  final List<BossPhase> phases;
  final Map<String, BossMove> moves;

  /// How it moves between attacks.
  final void Function(BossTick b) roam;

  /// Runs every tick whatever it does.
  final void Function(BossTick b)? always;

  /// Entering a phase (the first one is not announced here).
  final void Function(BossTick b)? onPhase;

  /// Move used when the player has run far away.
  final String chase;

  /// Enemy type that keeps this boss warded while any is alive.
  final String anchor;

  const BossScript({
    required this.phases,
    required this.moves,
    required this.roam,
    required this.chase,
    this.always,
    this.onPhase,
    this.anchor = '',
  });
}

/// The phase a boss with this much HP belongs in (restored saves).
int phaseAt(Enemy e) {
  var n = 0;
  while (n < phaseFloors.length && e.hp <= e.maxHp * phaseFloors[n]) {
    n++;
  }
  return n;
}

/// HP below which damage breaks the current phase instead (0 = none left).
double phaseFloor(Enemy e) => e.phase < phaseFloors.length ? e.maxHp * phaseFloors[e.phase] : 0;

void _finish(BossTick b, BossScript script) {
  final e = b.e, s = b.s;
  e
    ..move = ''
    ..state = 0
    ..t2 = 0
    ..intangible = false;
  var rest = script.phases[e.phase].rest;
  // two bosses take turns more than they pile up
  if (s.enemies.any((o) => o.boss && !o.dead && o.id != e.id)) rest *= 1.4;
  // from the second time around they have learned to hurry
  if (s.wave.n > 30) rest *= 0.8;
  e.t = rest;
}

void _begin(BossTick b, BossScript script) {
  final e = b.e, s = b.s;
  String next;
  if (b.d > _chaseFrom) {
    next = script.chase;
  } else {
    if (e.deck.isEmpty) {
      final cards = [...script.phases[e.phase].moves];
      while (cards.isNotEmpty) {
        e.deck.add(cards.removeAt((rand(s) * cards.length).floor()));
      }
      if (e.deck.length > 1 && e.deck.first == e.lastMove) e.deck.add(e.deck.removeAt(0));
    }
    next = e.deck.removeAt(0);
  }
  e
    ..move = next
    ..lastMove = next
    ..state = 0
    ..t = 0
    ..t2 = 0
    ..t3 = 0;
  s.events.add(const SfxEvent('windup'));
}

void runBoss(BossTick b, BossScript script) {
  final e = b.e, dt = b.dt;
  script.always?.call(b);
  // anchored, it stays warded but fights on
  if (e.anchorT > 0 && _anchored(b, script)) e.ward = math.max(e.ward, dt * 2);
  if (e.ward > 0) {
    e.ward = math.max(0, e.ward - dt);
    if (e.anchorT <= 0 || e.ward > dt) return;
  }
  if (e.exposed > 0) {
    e.exposed = math.max(0, e.exposed - dt);
    if (e.move.isEmpty) return;
  }
  if (e.move.isEmpty) {
    script.roam(b);
    e.t -= dt;
    if (e.t <= 0) _begin(b, script);
    return;
  }
  e.t += dt;
  final move = script.moves[e.move];
  if (move == null || move(b)) _finish(b, script);
}

/// Whether anchors still hold the ward. Smashing the last one leaves the boss
/// open; letting the time run out does not.
bool _anchored(BossTick b, BossScript script) {
  final e = b.e, s = b.s;
  final left = [
    for (final o in s.enemies)
      if (o.type == script.anchor && !o.dead) o,
  ];
  e.anchorT = math.max(0, e.anchorT - b.dt);
  if (left.isNotEmpty && e.anchorT > 0) return true;
  if (left.isEmpty) {
    e
      ..move = ''
      ..state = 0
      ..intangible = false;
    b.expose(3);
  }
  for (final o in left) {
    o.dead = true;
    s.events.add(ExplodeEvent(o.x, o.y, 60, '#c9b8ff'));
  }
  e
    ..anchorT = 0
    ..ward = 0;
  s.events.add(const SfxEvent('wardbreak'));
  return false;
}

/// Places [n] anchors around the boss; it stays warded until they are gone.
void anchorBoss(BossTick b, String type, int n, double dist) {
  final e = b.e;
  final a0 = rand(b.s) * tau;
  for (var i = 0; i < n; i++) {
    final a = a0 + (i * tau) / n;
    final o = spawnEnemy(b.s, type, e.x + jsCos(a) * dist, e.y + jsSin(a) * dist, waveScale(b.s.wave.n));
    o.hp = o.maxHp = e.maxHp * 0.025;
  }
  e.anchorT = anchorTime;
}

/// A phase has been broken: the boss changes, and the air is cleared.
void enterPhase(GameState s, Enemy e, BossScript script) {
  e
    ..phase = e.phase + 1
    ..ward = phaseWard
    ..exposed = 0
    ..move = ''
    ..state = 0
    ..t = 0.3
    ..intangible = false
    ..deck = [];
  clearBossHazards(s, e);
  for (final b in s.eprojectiles) {
    b.dead = true;
  }
  for (final o in s.enemies) {
    if (o.boss || o.dead) continue;
    final dx = o.x - e.x, dy = o.y - e.y, d = or1(hypot(dx, dy));
    if (d > 320) continue;
    o.kx += (dx / d) * 520;
    o.ky += (dy / d) * 520;
  }
  s.events.add(BossPhaseEvent(e.type, e.phase, script.phases[e.phase].name, e.x, e.y));
  s.events.add(const ShakeEvent(14));
  final target = nearestPlayer(s, e.x, e.y);
  if (target == null) return;
  final dx = target.x - e.x, dy = target.y - e.y, d = or1(hypot(dx, dy));
  script.onPhase?.call(BossTick(s, e, target, d, dx / d, dy / d, e.speed, 0));
}

/// Everything a boss had under way disappears with it.
void clearBossHazards(GameState s, Enemy e) {
  for (final h in s.hazards) {
    if (h.src == e.id) h.dead = true;
  }
}

double turnToward(double cur, double want, double rate) {
  final diff = jsMod(want - cur + math.pi * 3, tau) - math.pi;
  return cur + math.max(-rate, math.min(rate, diff));
}

/// A point [r] at most away from the target.
(double, double) around(BossTick b, double r) {
  final a = rand(b.s) * tau, d = math.sqrt(rand(b.s)) * r;
  return (b.target.x + jsCos(a) * d, b.target.y + jsSin(a) * d);
}

/// [n] lanes (see [laneKinds]) of width [w] spreading from ([x], [y]) in all
/// directions.
void starLanes(
  BossTick b,
  String kind,
  double x,
  double y,
  int n,
  double turn, {
  required double len,
  required double w,
  required double warn,
  required double dmg,
}) {
  for (var i = 0; i < n; i++) {
    b.hazard(kind, x: x, y: y, ang: turn + (i * tau) / n, len: len, w: w, warn: warn, dmg: dmg);
  }
}
