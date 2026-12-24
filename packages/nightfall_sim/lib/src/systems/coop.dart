// Co-op rules (SimConfig.coop). The run cannot wait for one player, so nothing
// pauses it:
// - a hero looking through a chest or picking a card is sheltered: they stand
//   still, keep firing and cannot be hurt;
// - experience goes to the whole team, and everyone finds something in a chest;
// - the fallen get up again when the next wave starts, or when a Priest calls
//   them;
// - some weapons and perks are only offered while there is a teammate.

import 'dart:math' as math;

import '../types.dart';
import 'leveling.dart';

const int maxTeam = 4;

/// Share of max HP a hero gets up with.
const double reviveHp = 0.5;

/// ... and when a Priest has called them, in the middle of a wave.
const double raisedHp = 0.35;
const double _reviveInvuln = 3;

/// Safe for this long after the last card, to get one's bearings.
const double _shelterEnd = 1.2;

List<Player> livingPlayers(GameState s) => [
  for (final p in s.players)
    if (!p.dead) p,
];

/// Teammates this close fight side by side: the reach of the Priest's prayer
/// and of the perks only a team can take.
const double bondRange = 320;

/// Someone to fight with, on their feet or not.
bool hasTeam(GameState s, Player p) => s.cfg.coop && s.players.any((q) => !identical(q, p) && !q.gone);

bool _near(Player p, Player q, double range) {
  if (q.dead || identical(p, q)) return false;
  final dx = q.x - p.x, dy = q.y - p.y;
  return dx * dx + dy * dy < range * range;
}

List<Player> matesNear(GameState s, Player p, [double range = bondRange]) => [
  for (final q in s.players)
    if (_near(p, q, range)) q,
];

int countMatesNear(GameState s, Player p) {
  var n = 0;
  for (final q in s.players) {
    if (_near(p, q, bondRange)) n++;
  }
  return n;
}

const double _maxGuard = 0.35;

/// Share of a blow the Guardians keep from [p]: the strongest one counts, and
/// nobody guards alone.
double guardOf(GameState s, Player p) {
  var best = 0.0, together = false;
  for (final q in s.players) {
    if (!_near(p, q, bondRange)) continue;
    together = true;
    best = math.max(best, q.stats.guard);
  }
  return together ? math.min(_maxGuard, math.max(best, p.stats.guard)) : 0;
}

/// How much faster enemies come at a team of [n].
double teamSpawnRate(int n) => 0.6 + 0.4 * n;

bool isSheltered(GameState s, Player p) => s.cfg.coop && p.deciding;

/// What a sheltered hero does: nothing, facing where they were aiming. They
/// are not idling either.
InputCmd holdStill(Player p) {
  p.idleT = 0;
  return InputCmd(ax: p.ax, ay: p.ay);
}

void leaveShelter(Player p) => p.invuln = math.max(p.invuln, _shelterEnd);

/// Experience picked up by anyone. The bigger waves of a team drop more of it
/// ([teamSpawnRate]); dividing by the same factor levels everyone at the pace
/// of a lone hero.
void shareXp(GameState s, double amount) {
  final team = livingPlayers(s);
  final each = amount / teamSpawnRate(team.length);
  for (final p in team) {
    addXp(s, p, each);
  }
}

/// Puts the fallen back on their feet next to someone still standing.
void reviveFallen(GameState s) {
  final team = livingPlayers(s);
  if (team.isEmpty) return;
  for (var i = 0; i < s.players.length; i++) {
    final p = s.players[i];
    if (!p.dead || p.gone) continue;
    final mate = team[i % team.length];
    _raise(p, mate.x + (i.isEven ? 40 : -40), mate.y, reviveHp);
    s.events.add(ReviveEvent(p.id));
  }
}

void _raise(Player p, double x, double y, double hpShare) {
  p
    ..dead = false
    ..hp = p.stats.maxHp * hpShare
    ..x = x
    ..y = y
    ..px = x
    ..py = y
    ..anchorX = x
    ..anchorY = y
    ..invuln = _reviveInvuln
    ..hurtT = 0
    ..dashT = 0
    ..slowT = 0
    ..idleT = 0
    ..skyfallCd = 0
    ..skyfallN = 0;
}

/// A Priest calls the nearest of the fallen to their side. Returns whether
/// there was one.
bool raiseFallen(GameState s, Player priest) {
  Player? best;
  var bestD = double.infinity;
  for (final p in s.players) {
    if (!p.dead || p.gone) continue;
    final dx = p.x - priest.x, dy = p.y - priest.y, d = dx * dx + dy * dy;
    if (d < bestD) {
      bestD = d;
      best = p;
    }
  }
  if (best == null) return false;
  _raise(best, priest.x + 40, priest.y, raisedHp);
  s.events.add(ReviveEvent(best.id, priest.id));
  return true;
}

/// A player left the run for good; the others fight on.
void dropPlayer(GameState s, String id) {
  for (final p in s.players) {
    if (p.id != id) continue;
    p
      ..dead = true
      ..gone = true
      ..hp = 0
      ..choices = null;
    p.chests.clear();
  }
}
