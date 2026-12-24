import 'dart:typed_data';

import 'js.dart';
import 'types.dart';

final Float64List _f = Float64List(1);
final Uint32List _bits = _f.buffer.asUint32List();

/// A cheap 32-bit fingerprint of a run, for machines that simulate the same
/// game to check that they still agree. It covers what every other part of the
/// state depends on (the RNG above all), not each field.
int stateDigest(GameState s) {
  var h = 0x811c9dc5;
  void add(int v) => h = u32(imul(h ^ u32(v), 0x01000193));
  void num(double v) {
    _f[0] = v;
    add(_bits[0]);
    add(_bits[1]);
  }

  add(s.rng);
  add(s.tick);
  add(s.nextId);
  add(s.kills);
  add(s.wave.n);
  add(s.projectiles.length);
  add(s.pickups.length);
  for (final p in s.players) {
    num(p.x);
    num(p.y);
    num(p.hp);
    num(p.xp);
    add(p.level);
    add(p.dead ? 1 : 0);
  }
  for (final e in s.enemies) {
    add(e.id);
    num(e.x);
    num(e.y);
    num(e.hp);
  }
  return h;
}
