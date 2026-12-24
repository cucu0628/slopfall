// Plays the sound effects (assets/sounds) with SoLoud.
// Audio starts on the first user interaction (browsers require a gesture).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../game/session.dart';
import 'mixer.dart';

/// Engine volume at 100 %. About 9 dB louder than the original WebAudio
/// master gain (0.22); the limiter below keeps busy moments from clipping.
const double _masterVolume = 0.62;

class Sound implements SoundSink {
  final Map<String, List<AudioSource>> _sources = {};
  final SoundMixer _mixer = SoundMixer();
  final Stopwatch _clock = Stopwatch()..start();
  Future<void>? _starting;
  bool muted = false;

  /// Player volume, 0..1 (on top of the master gain).
  double volume = 1;

  /// False in tests: no audio device is touched.
  final bool enabled;

  Sound({this.enabled = true});

  double get _now => _clock.elapsedMicroseconds / 1e6;

  /// Starts the audio engine and loads the sounds (once).
  Future<void> unlock() => _starting ??= (enabled ? _start() : Future.value());

  Future<void> _start() async {
    try {
      final soloud = SoLoud.instance;
      if (!soloud.isInitialized) await soloud.init(bufferSize: 1024);
      soloud.setMaxActiveVoiceCount(32);
      // many sounds at once (a wave of kills, explosions) would clip at this
      // volume: a limiter on the final mix keeps it clean instead
      try {
        final limiter = soloud.filters.limiterFilter;
        if (!limiter.isActive) limiter.activate();
        limiter.threshold.value = -4;
        limiter.outputCeiling.value = -1;
      } catch (e) {
        debugPrint('limiter unavailable: $e');
      }
      _applyVolume();
      // each sound can be heard as soon as it is there
      for (final MapEntry(key: name, value: count) in soundTakes.entries) {
        final takes = <AudioSource>[];
        for (var i = 0; i < count; i++) {
          takes.add(await soloud.loadAsset('assets/sounds/${name}_$i.ogg'));
          // a picture in between: decoding keeps the page's only thread busy
          await Future<void>.delayed(Duration.zero);
        }
        _sources[name] = takes;
      }
    } catch (e) {
      // no audio device (or blocked): the game simply stays silent
      debugPrint('audio unavailable: $e');
    }
  }

  void _applyVolume() {
    final soloud = SoLoud.instance;
    if (soloud.isInitialized) soloud.setGlobalVolume(muted ? 0 : _masterVolume * volume * volume); // squared: feels linear
  }

  void toggleMute() {
    muted = !muted;
    _applyVolume();
  }

  void setVolume(double v) {
    volume = v.clamp(0.0, 1.0);
    if (volume > 0) muted = false;
    _applyVolume();
  }

  @override
  void play(String name, {double pan = 0, double gain = 1}) {
    final takes = _sources[name];
    if (takes == null || muted) return;
    final voice = _mixer.next(name, _now, gain: gain, takes: takes.length);
    if (voice == null) return;
    try {
      final h = SoLoud.instance.play(takes[voice.take], volume: voice.volume, pan: pan);
      if (voice.speed != 1) SoLoud.instance.setRelativePlaySpeed(h, voice.speed);
    } catch (_) {
      // a full voice pool just drops the sound
    }
  }
}
