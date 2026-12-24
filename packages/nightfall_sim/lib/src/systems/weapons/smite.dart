// Smite: pillars of light on the enemies that press the most wounded hero
// (evolutions: Judgement, Saving Grace). The blow itself is a zone (zones.dart).

import '../../combat.dart';
import '../../content/weapons.dart';
import '../../entities.dart';
import '../../js.dart';
import '../../spatial.dart';
import '../../types.dart';

const double _range = 620;
const double _radius = 62;

/// The living hero in reach with the smallest share of health left.
Player _neediest(GameState s, Player p) {
  var best = p;
  for (final q in s.players) {
    if (q.dead || hypot(q.x - p.x, q.y - p.y) > _range) continue;
    if (q.hp / q.stats.maxHp < best.hp / best.stats.maxHp) best = q;
  }
  return best;
}

void fireSmite(GameState s, Player p, WeaponInst w, WStats st, double dt) {
  if (w.cd > 0) return;
  final hero = _neediest(s, p);
  final first = nearestEnemy(s, hero.x, hero.y, _range);
  if (first == null) return;
  w.cd = st.cd;
  final r = _radius * st.area;
  final spots = <Enemy>[];
  for (var i = 0; i < st.amount; i++) {
    // each pillar somewhere else, or all on the only one there is
    final t = nearestEnemy(s, hero.x, hero.y, _range, (e) => spots.any((o) => hypot(e.x - o.x, e.y - o.y) < r)) ?? first;
    spots.add(t);
    addZone(
      s,
      owner: p.id,
      src: 'smite',
      kind: w.evo == 'judgement' ? 'smite2' : 'smite',
      x: t.x,
      y: t.y,
      r: r,
      delay: 0.25 + i * 0.07,
      life: st.duration,
      dmg: st.dmg,
      knock: st.knock,
      burn: w.evo == 'judgement' ? st.dmg * igniteDps : 0,
      heal: i > 0 ? 0 : (w.evo == 'grace' ? 4 : 1),
    );
  }
  s.events.add(const SfxEvent('zap'));
}

/// The light of the first pillar heals beyond the blow itself, and Saving
/// Grace farther still.
void blessHeroes(GameState s, Zone z) {
  final reach = z.r + (z.heal > 1 ? 240 : 70);
  for (final q in s.players) {
    if (!q.dead && hypot(q.x - z.x, q.y - z.y) < reach) healPlayer(s, q, z.heal);
  }
}
