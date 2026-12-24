// Soul Chain (co-op only): a chain between heroes that sears what it touches
// (evolutions: Lifeline, Chain of Wrath). It has no entity of its own: it is
// wherever the two heroes are.

import 'dart:math' as math;

import '../../combat.dart';
import '../../content/weapons.dart';
import '../../js.dart';
import '../../types.dart';
import '../coop.dart';

const double _range = 480;
const double _halfWidth = 30;

/// What a chain without a teammate to bind adds to the damage of the others.
const double _spareBonus = 0.3;

const double _lifelineHeal = 1.5; // per second

/// The teammates [p]'s chain binds right now, nearest first.
List<Player> tetheredMates(GameState s, Player p, WeaponInst w) => _bound(s, p, weaponStats(p, w));

List<Player> _bound(GameState s, Player p, WStats st) {
  double d(Player q) => hypot(q.x - p.x, q.y - p.y);
  final mates = matesNear(s, p, _range)
    ..sort((a, b) {
      final c = d(a).compareTo(d(b));
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final n = st.amount.floor();
  return mates.length > n ? mates.sublist(0, n) : mates;
}

void updateTether(GameState s, Player p, WeaponInst w, WStats st, double dt) {
  w.r = _halfWidth * st.area;
  if (w.cd > 0) return;
  final mates = _bound(s, p, st);
  if (mates.isEmpty) return;
  w.cd = st.cd;
  final dmg = st.dmg * (1 + _spareBonus * (st.amount.floor() - mates.length));
  final n = s.enemies.length; // not those born from the blows
  for (final q in mates) {
    final vx = q.x - p.x, vy = q.y - p.y, l2 = or1(vx * vx + vy * vy);
    for (var i = 0; i < n; i++) {
      final e = s.enemies[i];
      if (e.dead || e.intangible) continue;
      final k = math.max(0.0, math.min(1.0, ((e.x - p.x) * vx + (e.y - p.y) * vy) / l2));
      final dx = e.x - (p.x + vx * k), dy = e.y - (p.y + vy * k), d = hypot(dx, dy);
      if (d > w.r + e.radius) continue;
      damageEnemy(s, e, dmg, p, 'tether', dx / or1(d), dy / or1(d), st.knock);
      if (w.evo == 'wrath') slowEnemy(e, 0.4, 0.6);
    }
    if (w.evo == 'lifeline') healPlayer(s, q, _lifelineHeal * st.cd);
  }
  if (w.evo == 'lifeline') healPlayer(s, p, _lifelineHeal * st.cd);
}
