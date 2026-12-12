// Turret: deployable auto-firing turrets (evolutions: Tesla Array, Mortar Battery).

import 'dart:math' as math;

import '../../combat.dart';
import '../../content/weapons.dart';
import '../../entities.dart';
import '../../fdlibm.dart';
import '../../js.dart';
import '../../map.dart';
import '../../spatial.dart';
import '../../types.dart';
import 'shared.dart';

const double _recallDistance = 250;
const double _goldenAngle = 2.399963229728653;
const double turretShotInterval = 0.45;

WeaponInst? _turretWeapon(Player p) {
  for (final w in p.weapons) {
    if (w.id == 'turret') return w;
  }
  return null;
}

void deployTurret(GameState s, Player p, WeaponInst w, WStats st, double dt) {
  if (w.cd > 0) return;
  final count = countOwnedTurrets(s, p.id);
  if (isOverclocked(p)) {
    // The formation is fixed for this cast. Snapshots omit turrets, so a
    // resumed Overclock must restore its bonus sentries as well.
    if (count == 0) regroupTurrets(s, p);
    return;
  }
  if (count >= st.amount) return;
  w.cd = st.cd;
  placeTurret(s, p, st.duration);
  s.events.add(const SfxEvent('deploy'));
}

// Keep a sentry stationary while its owner is nearby. A fixed angle per
// sentry spreads recalls out without rolling the gameplay RNG.
void _position(GameState s, Player p, Turret t, double angle) {
  t.x = p.x + jsCos(angle) * 74;
  t.y = p.y + jsSin(angle) * 74;
  resolveObstacles(s.mapSeed, t, 12);
}

void placeTurret(GameState s, Player p, double life, {double? angle}) {
  final id = s.nextId++;
  final a = angle ?? id * _goldenAngle;
  final t = Turret(id: id, owner: p.id, x: p.x, y: p.y, life: life, cd: 0, ang: a);
  _position(s, p, t, a);
  s.turrets.add(t);
}

/// Rebuild the full formation, even on the first frame or a recast.
/// Bonus sentries expire with the ability and never replace regular ones.
void regroupTurrets(GameState s, Player p) {
  final w = _turretWeapon(p);
  final st = w == null ? null : weaponStats(p, w);
  final regular = st?.amount.toInt() ?? 0;
  final total = regular + p.abilityLevel;
  for (final t in s.turrets) {
    if (t.owner == p.id) t.dead = true;
  }
  for (var i = 0; i < total; i++) {
    // Stagger the regular sentries' expiry to avoid losing the entire
    // formation at once. Bonus sentries only last for the current cast.
    final life = i < regular ? st!.duration + i * st.cd : p.abilityT;
    placeTurret(s, p, life, angle: tau * i / total);
  }
  if (w != null) w.cd = 0;
  s.events.add(const SfxEvent('deploy'));
}

void updateTurrets(GameState s, double dt) {
  for (var i = 0; i < s.turrets.length; i++) {
    final t = s.turrets[i];
    if (t.dead) continue;
    t.life -= dt;
    if (t.life <= 0) {
      t.dead = true;
      continue;
    }
    final owner = findPlayer(s, t.owner);
    if (owner == null || owner.dead) {
      t.dead = true;
      continue;
    }
    final dx = owner.x - t.x, dy = owner.y - t.y;
    if (dx * dx + dy * dy > _recallDistance * _recallDistance) {
      _position(s, owner, t, t.id * _goldenAngle);
    }
    t.cd -= dt * attackRate(owner) * (isOverclocked(owner) ? 3 : 1);
    // Acquire once per shot, not once per simulation tick per sentry.
    if (t.cd > 0) continue;
    final target = nearestEnemy(s, t.x, t.y, 540);
    if (target == null) {
      t.cd = 0.1;
      continue;
    }
    t.ang = jsAtan2(target.y - t.y, target.x - t.x);
    final w = _turretWeapon(owner);
    final st = w != null ? weaponStats(owner, w) : baseWeaponStats(weaponDefs['turret']!, 1);
    final interval = math.sqrt(owner.stats.cooldown);
    if (w?.evo == 'tesla') {
      t.cd = 0.8 * interval;
      chainLightning(s, owner, 'turret', t.x, t.y, target, 3, 160 * st.area, st.dmg);
    } else if (w?.evo == 'mortar') {
      t.cd = 1.2 * interval;
      final d = hypot(target.x - t.x, target.y - t.y);
      const sp = 420.0;
      addProjectile(
        s,
        owner: owner.id,
        src: 'turret',
        kind: 'shell',
        x: t.x,
        y: t.y, //
        vx: jsCos(t.ang) * sp,
        vy: jsSin(t.ang) * sp,
        speed: sp,
        dmg: st.dmg,
        radius: 8,
        pierce: 0,
        life: math.max(0.15, d / sp),
        data: 80 * st.area,
        knock: 0,
      );
    } else {
      t.cd = turretShotInterval * interval;
      addProjectile(
        s,
        owner: owner.id,
        src: 'turret',
        kind: 'bullet',
        x: t.x,
        y: t.y, //
        vx: jsCos(t.ang) * st.speed,
        vy: jsSin(t.ang) * st.speed,
        speed: st.speed,
        dmg: st.dmg,
        radius: 5 * st.area,
        pierce: st.pierce,
        life: 1,
        knock: st.knock,
      );
    }
  }
}
