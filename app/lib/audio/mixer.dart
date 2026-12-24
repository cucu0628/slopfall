// Decides whether, how loud and how fast a sound is played. Late waves
// ask for twenty sounds a second; played as they come they are a wall of noise.
// So everything that repeats steps back the more often it is heard, a crowd of
// sounds makes room for the ones that matter, and those push the rest down
// while they last.

import 'dart:math' as math;

class SoundRule {
  /// Shortest time between two of the same, in seconds.
  final double gap;

  /// How far the speed (and with it the pitch) strays, as a share of it.
  final double stray;

  /// Bed sounds are the first to be left out of a crowd.
  final bool bed;

  /// How long the sound holds the others down.
  final double hold;

  const SoundRule({this.gap = 0.05, this.stray = 0, this.bed = false, this.hold = 0});
}

const _fire = SoundRule(gap: 0.11, stray: 0.06);

/// How many recordings of each sound there are: `assets/sounds/<name>_<take>.ogg`,
/// made by tool/sounds/build.py. A sound heard often needs a few, or it turns
/// into a machine gun. The menu's own sound is loaded first.
const Map<String, int> soundTakes = {
  'select': 1, //
  'swing': 4, 'bolt': 3, 'arrow': 3, 'zap': 3, 'frost': 3, 'nova': 2, 'deploy': 2, //
  'hit': 5, 'kill': 5, 'gem': 4, 'coin': 3, //
  'dash': 2, 'ability': 1, 'pickup': 1, 'hurt': 3, 'death': 1, //
  'explode': 3, 'warn': 1, 'wave': 1, 'boss': 1, 'phase': 1, 'wardbreak': 1, 'windup': 3, 'growl': 3, //
  'levelup': 1, 'chest': 1, 'victory': 1, //
  'chestland': 1, 'chestrattle': 3, 'chestopen': 1, 'lever': 1, 'tick': 4, 'reel': 2, 'reelrare': 1, 'jackpot': 1, //
};

const Map<String, SoundRule> soundRules = {
  'hit': SoundRule(gap: 0.21, stray: 0.1, bed: true),
  'kill': SoundRule(gap: 0.46, stray: 0.1, bed: true),
  'gem': SoundRule(gap: 0.09, stray: 0.12, bed: true),
  'coin': SoundRule(gap: 0.09, stray: 0.05, bed: true),
  'swing': _fire, 'bolt': _fire, 'arrow': _fire, 'zap': _fire, 'frost': _fire, 'nova': _fire, 'deploy': _fire, //
  'explode': SoundRule(gap: 0.72, stray: 0.08),
  'growl': SoundRule(gap: 7, stray: 0.05),
  'windup': SoundRule(gap: 0.65, stray: 0.08),
  'dash': SoundRule(gap: 0.1, stray: 0.05),
  'hurt': SoundRule(gap: 0.25, stray: 0.05, hold: 0.15),
  'ability': SoundRule(hold: 0.25),
  'warn': SoundRule(gap: 0.35, hold: 0.45),
  'levelup': SoundRule(gap: 0.3, hold: 0.6),
  'chest': SoundRule(hold: 0.6),
  'wave': SoundRule(hold: 0.8),
  'wardbreak': SoundRule(hold: 0.4),
  'phase': SoundRule(hold: 1.1),
  'boss': SoundRule(hold: 2.4),
  'victory': SoundRule(hold: 1.8),
  'death': SoundRule(hold: 1.8),
  'tick': SoundRule(stray: 0.03),
};

/// How to play one sound.
typedef Voice = ({int take, double volume, double speed});

class SoundMixer {
  final math.Random _rnd;
  SoundMixer([math.Random? rnd]) : _rnd = rnd ?? math.Random();

  final Map<String, double> _last = {}, _heat = {};
  final Map<String, int> _take = {};
  double _crowd = 0, _crowdAt = 0;
  double _heldUntil = -1;
  double _nextLaunch = 0, _nextLoot = 0;

  /// The voice for [name] at [now] (seconds), or null to leave it out.
  /// [gain] is how loud it is where it happens, [takes] how many versions of
  /// it there are.
  Voice? next(String name, double now, {double gain = 1, int takes = 1}) {
    final rule = soundRules[name] ?? const SoundRule();
    final last = _last[name] ?? -1e9;
    if (gain <= 0.02 || now - last < rule.gap) return null;
    if (name == 'growl' && now < _heldUntil) return null;
    final crowd = _crowd * math.exp((_crowdAt - now) / 0.4);
    var volume = gain;
    // Leave separate slots for blows and deaths even under continuous fire.
    // Jitter keeps periodic weapons from always winning the same slot.
    if (identical(rule, _fire)) {
      if (now < _nextLaunch) return null;
      _nextLaunch = now + 0.38 + _rnd.nextDouble() * 0.16;
      volume *= crowd > 1.5 ? 0.57 : 0.9;
    } else if (name == 'hit' && crowd > 2 && now - last < 0.46) {
      return null;
    } else if (rule.bed && name != 'hit' && name != 'kill') {
      if (now < _nextLoot) return null;
      _nextLoot = now + (crowd > 2 ? 0.9 : 0.19);
    }
    if (rule.hold > 0) {
      _heldUntil = math.max(_heldUntil, now + rule.hold);
    } else {
      final heat = (_heat[name] ?? 0) * math.exp((last - now) / 1.5);
      _heat[name] = heat + 1;
      _crowd = crowd + 1;
      _crowdAt = now;
      // down to half of it when it never stops
      volume *= math.max(0.5, 1 / (1 + 0.12 * heat));
      volume *= math.max(0.6, 1 / (1 + 0.1 * crowd));
      if (rule.stray > 0) volume *= 0.85 + 0.15 * _rnd.nextDouble();
      // held down, then let up over half a second
      volume *= 0.35 + 0.65 * ((now - _heldUntil) / 0.5).clamp(0.0, 1.0);
    }
    _last[name] = now;

    // by chance, never in steps: a rising pitch is what makes an arcade
    final speed = 1 + rule.stray * (_rnd.nextDouble() * 2 - 1);
    // never the same take twice in a row
    var take = 0;
    if (takes > 1) {
      final before = _take[name];
      take = before == null ? _rnd.nextInt(takes) : (before + 1 + _rnd.nextInt(takes - 1)) % takes;
      _take[name] = take;
    }
    return (take: take, volume: volume, speed: speed);
  }
}
