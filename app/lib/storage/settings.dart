// Player settings (audio and appearance), stored next to the save slot.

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
}
