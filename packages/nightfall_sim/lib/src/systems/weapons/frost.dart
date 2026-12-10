// Frost Ring: a ring of chilling ice shards (evolution: Absolute Zero).
// Shards hit chilled enemies harder, so the second volley is the one that
// kills: the weapon rewards fighting inside a crowd it has already slowed.

import '../../content/weapons.dart';
import '../../entities.dart';
import '../../fdlibm.dart';
import '../../rng.dart';
import '../../spatial.dart';
import '../../types.dart';
import 'shared.dart';

/// Damage multiplier of a shard against an enemy that is already slowed.
const double frostShatterMul = 1.5;

/// Slow strength of a shard; Absolute Zero's freeze is near-total.
const double frostChill = 0.5;
const double frostFreeze = 0.9;

/// Radius of the ice burst when a shard kills a frozen enemy (Absolute Zero).
const double frostBurstRadius = 80;

/// One shard of the ring points at the nearest enemy in this range, so a
/// lone target is never missed by the gaps between shards.
const double _aimRange = 520;

void fireFrost(GameState s, Player p, WeaponInst w, WStats st, double dt) {
  if (w.cd > 0) return;
  w.cd = st.cd;
  final t = nearestEnemy(s, p.x, p.y, _aimRange);
  final a0 = t != null ? jsAtan2(t.y - p.y, t.x - p.x) : rand(s) * tau;
  for (var i = 0; i < st.amount; i++) {
    final a = a0 + (i * tau) / st.amount;
    addProjectile(
      s,
      owner: p.id,
      src: 'frost',
      kind: w.evolved ? 'shard2' : 'shard',
      x: p.x,
      y: p.y, //
      vx: jsCos(a) * st.speed,
      vy: jsSin(a) * st.speed,
      speed: st.speed,
      ang: a,
      dmg: st.dmg,
      radius: 8 * st.area,
      pierce: st.pierce,
      life: st.duration,
      knock: st.knock,
      slow: w.evolved ? frostFreeze : frostChill,
    );
  }
  s.events.add(const SfxEvent('frost'));
}

bool isChilled(Enemy e) => e.slowT > 0;

bool isIceBound(Enemy e) => e.slowT > 0 && e.slowAmt >= 0.8;

/// A shard killed a frozen enemy: it bursts, hurting and chilling its neighbours.
/// Burst kills do not burst again, so it cannot chain across the whole screen.
void frostBurst(GameState s, Player owner, Projectile pr, Enemy e) {
  final r = frostBurstRadius * owner.stats.area + e.radius;
  addZone(
    s,
    owner: owner.id,
    src: 'frost',
    kind: 'iceburst',
    x: e.x,
    y: e.y,
    r: r,
    life: 0.3,
    dmg: pr.dmg * 0.6,
    knock: 120,
    slow: frostChill,
  );
}
