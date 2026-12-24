// Player settings (audio, graphics, animations and telemetry), stored next to the save slot.

import '../render/quality.dart';
import 'kv.dart';

class Settings {
  final KeyValueStore _kv;
  Settings(this._kv);

  double get volume => double.tryParse(_kv.get('nightfall.volume') ?? '') ?? 1;
  set volume(double v) => _kv.set('nightfall.volume', v.toStringAsFixed(2));

  bool get winter => _kv.get('nightfall.winter') == '1';
  set winter(bool v) => _kv.set('nightfall.winter', v ? '1' : '0');

  String? get lastPatch => _kv.get('nightfall.lastPatch');
  set lastPatch(String id) => _kv.set('nightfall.lastPatch', id);

  bool get muted => _kv.get('nightfall.muted') == '1';
  set muted(bool v) => _kv.set('nightfall.muted', v ? '1' : '0');

  /// Co-op: the name others see, and the last address joined by hand.
  String get playerName => _kv.get('nightfall.name') ?? '';
  set playerName(String v) => _kv.set('nightfall.name', v);

  String get coopAddress => _kv.get('nightfall.coopAddress') ?? '';
  set coopAddress(String v) => _kv.set('nightfall.coopAddress', v);

  /// "Simple" animations for weaker devices; null until the player chooses.
  bool? get simpleAnimations => switch (_kv.get('nightfall.animations')) {
        'simple' => true,
        'full' => false,
        _ => null,
      };
  set simpleAnimations(bool? v) => _kv.set('nightfall.animations', v == true ? 'simple' : 'full');

  /// Graphics quality tier (Auto / High / Medium / Low / Potato).
  QualityPreset get qualityPreset => QualityPreset.parse(_kv.get('nightfall.quality'));
  set qualityPreset(QualityPreset v) => _kv.set('nightfall.quality', v.name);

  /// Frame-rate cap (Auto / 60 / 30). Auto drops to 30 on Potato.
  FpsCap get fpsCap => FpsCap.parse(_kv.get('nightfall.fpsCap'));
  set fpsCap(FpsCap v) => _kv.set('nightfall.fpsCap', v == FpsCap.auto ? 'auto' : '${v.hz}');

  /// Show the live Afterburner-style performance HUD (also toggled by F3).
  bool get perfOverlay => _kv.get('nightfall.perfOverlay') == '1';
  set perfOverlay(bool v) => _kv.set('nightfall.perfOverlay', v ? '1' : '0');

  /// Automatically record every run's telemetry for JSON report export.
  bool get perfRecord => _kv.get('nightfall.perfRecord') == '1';
  set perfRecord(bool v) => _kv.set('nightfall.perfRecord', v ? '1' : '0');
}
