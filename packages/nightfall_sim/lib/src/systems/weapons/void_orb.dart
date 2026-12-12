import 'dart:math' as math;

import '../../combat.dart';
import '../../content/weapons.dart';
import '../../entities.dart';
import '../../js.dart';
import '../../spatial.dart';
import '../../types.dart';

void fireVoidOrb(GameState s, Player p, WeaponInst w, WStats st, double dt) {
  if (w.cd > 0) return;
  final first = nearestEnemy(s, p.x, p.y, 550);
  if (first == null) return;
  w.cd = st.cd;
  final centers = [first];
  final radius = 105 * st.area;
  final kind = w.evo == 'singularity' ? 'singularity' : 'vortex';
  for (var i = 0; i < st.amount; i++) {
    // Prefer separate packs. Against a lone boss the sequence stays on target.
    if (i > 0) {
      final next = nearestEnemy(s, p.x, p.y, 550, (e) {
        for (final c in centers) {
          final dx = c.x - e.x, dy = c.y - e.y;
          if (dx * dx + dy * dy < radius * radius) return true;
        }
        return false;
      });
      centers.add(next ?? first);
    }
    final target = centers.last;
    addZone(s, owner: p.id, src: w.id, kind: kind, x: target.x, y: target.y, r: radius, life: st.duration, delay: i * 0.35, dmg: st.dmg);
  }
  s.events.add(const SfxEvent('nova'));
}

/// Sample the grid ten times per second, using the existing knockback velocity
/// for smooth motion between pulses. Age is derived from serialized zone data.
void updateVortex(GameState s, Player owner, Zone z, double dt) {
  final age = z.maxLife - z.life;
  int interval(double t) => (t * 10 + 1e-8).floor();
  final n = interval(age);
  if (!z.dead && interval(age - dt) == n) return;
  final pulse = n % 3 == 0;
  final pull = z.kind == 'singularity' ? 215.0 : 145.0;
  forEnemiesInCircle(z.x, z.y, z.r, (e) {
    if (e.intangible) return;
    if (!z.dead && !e.boss) {
      final dx = z.x - e.x, dy = z.y - e.y;
      final d = math.max(24.0, hypot(dx, dy));
      final impulse = (e.elite ? pull * 0.4 : pull) / d;
      e.kx += dx * impulse;
      e.ky += dy * impulse;
    }
    if (z.dead || pulse) damageEnemy(s, e, z.dmg * (z.dead ? 4 : 1), owner, z.src);
  });
  if (z.dead) s.events.add(ExplodeEvent(z.x, z.y, z.r, '#bd8bff'));
}
