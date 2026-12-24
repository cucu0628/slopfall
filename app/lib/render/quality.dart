// Quality tiers and adaptive performance controller.
//
// Weak hardware needs more than a binary "reduced effects" flag: different
// tiers trade off ground/sprite resolution, decorative glows, vignettes,
// particles and (on Potato) render frame rate while keeping gameplay and
// hostile telegraphs readable.

import 'dart:math' as math;

/// Player's choice in Settings. [auto] adjusts [QualityLevel] to the frame rate.
enum QualityPreset {
  auto('Auto', 'Adjusts graphics to keep frame times steady.'),
  high('High', 'Full glows, vignettes, snow and sharp sprites.'),
  medium('Medium', 'Drops decorative glows and snow; keeps full sharpness.'),
  low('Low', 'No vignettes, minimal glows, softer world resolution.'),
  potato('Potato', 'Lowest resolution, 30 FPS cap, hostile glows only.');

  final String label, desc;
  const QualityPreset(this.label, this.desc);

  static QualityPreset parse(String? raw) => switch (raw) {
        'high' => QualityPreset.high,
        'medium' => QualityPreset.medium,
        'low' => QualityPreset.low,
        'potato' => QualityPreset.potato,
        _ => QualityPreset.auto,
      };
}

/// Concrete rendering tier active for a frame.
enum QualityLevel {
  high,
  medium,
  low,
  potato;

  QualityLevel? get lower => switch (this) {
        QualityLevel.high => QualityLevel.medium,
        QualityLevel.medium => QualityLevel.low,
        QualityLevel.low => QualityLevel.potato,
        QualityLevel.potato => null,
      };

  QualityLevel? get higher => switch (this) {
        QualityLevel.high => null,
        QualityLevel.medium => QualityLevel.high,
        QualityLevel.low => QualityLevel.medium,
        QualityLevel.potato => QualityLevel.low,
      };
}

/// Frame-rate limit chosen by the player (`auto` = every refresh of the
/// screen, 60 on phones, 30 on Potato).
enum FpsCap {
  auto(0, 'Auto'),
  fps60(60, '60'),
  fps30(30, '30');

  final int hz;
  final String label;
  const FpsCap(this.hz, this.label);

  static FpsCap parse(String? raw) => switch (raw) {
        '60' => FpsCap.fps60,
        '30' => FpsCap.fps30,
        _ => FpsCap.auto,
      };
}

/// Rendering knobs derived from one [QualityLevel].
class QualitySpec {
  final QualityLevel level;
  final double maxGroundRes;
  final double maxGroundResTouch;
  final double spriteRes;

  /// Share of the screen's resolution on the web when the player picks this
  /// level. Auto leaves it to Resolution (renderer.dart).
  final double worldScale;
  final bool vignette;
  final bool damageVignette;
  final bool snow;
  final bool lightGlows;
  final bool gemGlows;
  final bool playerProjGlows;
  final bool enemyGlows;
  final bool flames;
  final bool treeSway;
  final bool blurOverlay;
  final bool poolBubbles;
  final int groundCacheBudget;
  final int maxParticles;
  final double particleScale;
  final int maxDamageNumbers;
  final double minimapHz;

  /// Frame rate limit on phones when [FpsCap.auto] is selected.
  final int autoFps;

  const QualitySpec({
    required this.level,
    required this.maxGroundRes,
    required this.maxGroundResTouch,
    required this.spriteRes,
    required this.worldScale,
    required this.vignette,
    required this.damageVignette,
    required this.snow,
    required this.lightGlows,
    required this.gemGlows,
    required this.playerProjGlows,
    required this.enemyGlows,
    required this.flames,
    required this.treeSway,
    required this.blurOverlay,
    required this.poolBubbles,
    required this.groundCacheBudget,
    required this.maxParticles,
    required this.particleScale,
    required this.maxDamageNumbers,
    required this.minimapHz,
    required this.autoFps,
  });

  double groundRes({required bool touch}) => touch ? maxGroundResTouch : maxGroundRes;

  static const QualitySpec high = QualitySpec(
    level: QualityLevel.high,
    maxGroundRes: 2.0,
    maxGroundResTouch: 1.5,
    spriteRes: 2.0,
    worldScale: 1.0,
    vignette: true,
    damageVignette: true,
    snow: true,
    lightGlows: true,
    gemGlows: true,
    playerProjGlows: true,
    enemyGlows: true,
    flames: true,
    treeSway: true,
    blurOverlay: true,
    poolBubbles: true,
    groundCacheBudget: 48,
    maxParticles: 1500,
    particleScale: 1.0,
    maxDamageNumbers: 90,
    minimapHz: 60,
    autoFps: 60,
  );

  static const QualitySpec medium = QualitySpec(
    level: QualityLevel.medium,
    maxGroundRes: 1.5,
    maxGroundResTouch: 1.25,
    spriteRes: 1.5,
    worldScale: 1.0,
    vignette: true,
    damageVignette: true,
    snow: false,
    lightGlows: false,
    gemGlows: false,
    playerProjGlows: false,
    enemyGlows: true,
    flames: true,
    treeSway: true,
    blurOverlay: true,
    poolBubbles: true,
    groundCacheBudget: 32,
    maxParticles: 500,
    particleScale: 0.5,
    maxDamageNumbers: 36,
    minimapHz: 30,
    autoFps: 60,
  );

  static const QualitySpec low = QualitySpec(
    level: QualityLevel.low,
    maxGroundRes: 1.0,
    maxGroundResTouch: 1.0,
    spriteRes: 1.25,
    worldScale: 0.75,
    vignette: false,
    damageVignette: false,
    snow: false,
    lightGlows: false,
    gemGlows: false,
    playerProjGlows: false,
    enemyGlows: false,
    flames: true,
    treeSway: false,
    blurOverlay: false,
    poolBubbles: false,
    groundCacheBudget: 20,
    maxParticles: 200,
    particleScale: 0.3,
    maxDamageNumbers: 20,
    minimapHz: 15,
    autoFps: 60,
  );

  static const QualitySpec potato = QualitySpec(
    level: QualityLevel.potato,
    maxGroundRes: 0.75,
    maxGroundResTouch: 0.75,
    spriteRes: 1.0,
    worldScale: 0.55,
    vignette: false,
    damageVignette: false,
    snow: false,
    lightGlows: false,
    gemGlows: false,
    playerProjGlows: false,
    enemyGlows: false,
    flames: false,
    treeSway: false,
    blurOverlay: false,
    poolBubbles: false,
    groundCacheBudget: 16,
    maxParticles: 80,
    particleScale: 0.2,
    maxDamageNumbers: 12,
    minimapHz: 10,
    autoFps: 30,
  );

  static QualitySpec of(QualityLevel level) => switch (level) {
        QualityLevel.high => high,
        QualityLevel.medium => medium,
        QualityLevel.low => low,
        QualityLevel.potato => potato,
      };
}

/// Frames per second, measured a second at a time.
class FrameRate {
  double _time = 0;
  int _frames = 0;

  /// Returns the rate each time a second is full. Longer gaps than half a
  /// second are a hidden tab or a stopped window, not a slow machine: they say
  /// nothing, and neither does the second they fall into.
  double? add(double seconds) {
    if (seconds <= 0) return null;
    if (seconds > 0.5) {
      _time = 0;
      _frames = 0;
      return null;
    }
    _time += seconds;
    _frames++;
    if (_time < 1) return null;
    final fps = _frames / _time;
    _time = 0;
    _frames = 0;
    return fps;
  }
}

/// Decides [level] when [QualityPreset.auto] is active.
///
/// Only the average of whole seconds counts, several in a row. Single long
/// frames happen on every machine, and reacting to them makes more of them:
/// each change costs a hitch of its own. The engine's work times are no
/// measure either: on the web they leave out the graphics card. Auto stops at
/// [QualityLevel.low]; the 30 FPS of Potato is the player's choice.
class AdaptiveQuality {
  static const _patience = 3; // slow seconds in a row before a step down

  QualityLevel _level;
  int _slow = 0, _fast = 0, _drops = 0;

  AdaptiveQuality({QualityLevel initial = QualityLevel.high}) : _level = initial;

  QualityLevel get level => _level;

  void reset([QualityLevel level = QualityLevel.high]) {
    _level = level;
    _slow = _fast = _drops = 0;
  }

  /// Smooth seconds before a step up: 5, then twice as many after each drop.
  int get _recovery => math.min(60, 5 << math.min(4, math.max(0, _drops - 1)));

  /// Called once a second with the frame rate of that second. [target] is the
  /// rate that counts as smooth. Returns true when [level] changed.
  bool observe(double fps, {double target = 60, bool mayRaise = true}) {
    _slow = fps < target * 0.75 ? _slow + 1 : 0;
    _fast = mayRaise && fps >= target * 0.915 ? _fast + 1 : 0;
    if (_slow >= _patience && _level.index < QualityLevel.low.index) {
      _level = _level.lower!;
      _drops++;
      _slow = 0;
      return true;
    }
    final up = _level.higher;
    if (up != null && _fast >= _recovery) {
      _level = up;
      _fast = 0;
      return true;
    }
    return false;
  }
}
