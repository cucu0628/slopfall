import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/perf/perf_recorder.dart';
import 'package:nightfall/render/quality.dart';
import 'package:nightfall/render/renderer.dart';
import 'package:nightfall/storage/kv.dart';
import 'package:nightfall/storage/run_storage.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

class _MemKv implements KeyValueStore {
  final Map<String, String> data = {};
  @override
  String? get(String key) => data[key];
  @override
  bool set(String key, String value) {
    data[key] = value;
    return true;
  }

  @override
  void remove(String key) => data.remove(key);
}

void main() {
  group('auto quality', () {
    // plays [seconds] of frames [ms] long
    void play(Renderer r, double seconds, double ms, {double hitch = 0}) {
      for (var s = 0; s < seconds; s++) {
        var left = 1.0;
        if (hitch > 0) {
          r.observeFrame(hitch / 1000);
          left -= hitch / 1000;
        }
        for (; left > 0; left -= ms / 1000) {
          r.observeFrame(ms / 1000);
        }
      }
    }

    late Renderer r;
    setUp(() => r = Renderer());
    tearDown(() => r.dispose());

    test('a fast machine keeps everything, whatever single frames do', () {
      play(r, 120, 1000 / 144, hitch: 55); // worse than any second of the recorded co-op run
      expect(r.qualityLevel, QualityLevel.high);
      play(r, 120, 1000 / 60, hitch: 150);
      expect(r.qualityLevel, QualityLevel.high);
    });

    test('a hidden tab is not a slow machine', () {
      for (var i = 0; i < 60; i++) {
        r.observeFrame(1); // what Firefox gives one
      }
      expect(r.qualityLevel, QualityLevel.high);
    });

    test('two slow seconds are forgiven, a slow machine gets to Low and not to 30 FPS', () {
      play(r, 2, 40);
      play(r, 2, 1000 / 60);
      play(r, 2, 40);
      expect(r.qualityLevel, QualityLevel.high);
      play(r, 30, 200); // 5 FPS
      expect(r.qualityLevel, QualityLevel.low);
      expect(r.effectiveFpsCap, 0);
    });

    test('30 FPS on purpose is not slow', () {
      r.fpsCap = FpsCap.fps30;
      play(r, 60, 1000 / 28.8); // every fifth refresh at 144 Hz
      expect(r.qualityLevel, QualityLevel.high);
    });

    test('the way back up takes longer each time', () {
      final aq = AdaptiveQuality();
      int until(double fps, QualityLevel level) {
        for (var i = 1; i < 200; i++) {
          aq.observe(fps);
          if (aq.level == level) return i;
        }
        return -1;
      }

      expect(until(30, QualityLevel.medium), 3);
      expect(until(60, QualityLevel.high), 5);
      expect(until(30, QualityLevel.medium), 3);
      expect(until(60, QualityLevel.high), 10);
    });
  });

  test('leanSnapshot matches nightfall_sim snapshot byte-for-byte', () {
    final s = createGame(42, [const PlayerSetup('p1', 'mage')]);
    startWave(s, 5); // spawns a boss
    for (var i = 0; i < 120; i++) {
      step(s, {'p1': InputCmd(mx: 1)});
    }
    addPickup(s, 'chest', 100, 100, 0, true);
    addPickup(s, 'xp', 50, 50, 5);
    const ts = 1700000000000;
    expect(jsonEncode(leanSnapshot(s, ts)), jsonEncode(snapshot(s, ts)));
  });

  test('PerfRecorder builds a complete JSON report with 1% low, spikes and timeline', () {
    final rec = PerfRecorder();
    final s = createGame(7, [const PlayerSetup('p1', 'knight')]);
    rec.startRecording(charId: 'knight', winter: false, coop: false);
    for (var i = 0; i < 120; i++) {
      final slow = i == 60;
      rec.recordSimUs(300);
      rec.recordDrawUs(slow ? 9500 : 1200);
      if (slow) rec.recordAutosaveUs(4500);
      rec.recordFrame(
        dtSeconds: slow ? 0.045 : 1 / 60,
        state: s,
        particles: 40,
        texts: 12,
        quality: QualityLevel.low,
        preset: QualityPreset.auto,
        worldScale: 0.75,
        webScale: 1.0,
        fpsCap: 60,
        logicalW: 1280,
        logicalH: 720,
        dpr: 1.0,
        winter: false,
        coop: false,
        charId: 'knight',
      );
    }
    rec.stopRecording();
    final report = rec.buildReport();
    expect(report['format'], 'nightfall-perf-v1');
    final summary = report['summary']! as Map<String, Object?>;
    expect(summary['frames'], 120);
    expect(summary['fps1PctLow']! as num, greaterThan(0));
    expect((report['worstSpikes']! as List).isNotEmpty, isTrue);
    expect((report['timeline1s']! as List).length, greaterThanOrEqualTo(2));
    expect(rec.suggestedFileName(), startsWith('nightfall-perf-knight-w'));
    rec.dispose();
  });

  test('PerfRecorder checkpoints to storage and recovers after an abrupt crash', () {
    final kv = _MemKv();
    final rec = PerfRecorder(storage: kv);
    final s = createGame(7, [const PlayerSetup('p1', 'ranger')]);
    rec.startRecording(charId: 'ranger', winter: true, coop: true);
    // 6 seconds of frames triggers the 5-second automatic checkpoint without stopRecording().
    for (var i = 0; i < 360; i++) {
      rec.recordFrame(
        dtSeconds: 1 / 60,
        state: s,
        particles: 10,
        texts: 5,
        quality: QualityLevel.high,
        preset: QualityPreset.auto,
        worldScale: 1.0,
        webScale: 1.0,
        fpsCap: 0,
        logicalW: 1280,
        logicalH: 720,
        dpr: 1.0,
        winter: true,
        coop: true,
        charId: 'ranger',
      );
    }
    rec.dispose(); // simulates abrupt exit / browser reload without stopRecording()

    final nextSession = PerfRecorder(storage: kv);
    expect(nextSession.hasLiveReport, isFalse);
    expect(nextSession.hasRecoveredReport, isTrue);
    expect(nextSession.hasReport, isTrue);
    expect(nextSession.suggestedFileName(), startsWith('nightfall-perf-recovered-'));
    final raw = kv.get('nightfall.perf.recovery');
    expect(raw, isNotNull);
    final decoded = jsonDecode(raw!) as Map<String, Object?>;
    expect(decoded['recoveredCheckpoint'], isTrue);
    expect((decoded['run']! as Map<String, Object?>)['fpsCap'], 0);
    expect(nextSession.report()['timeline1s'], hasLength(5));
    nextSession.dispose();
  });

  test('a long recording is recovered in order, and saving it stays small', () {
    final kv = _MemKv();
    final rec = PerfRecorder(storage: kv);
    final s = createGame(7, [const PlayerSetup('p1', 'ranger')]);
    void play(int seconds) {
      for (var i = 0; i < seconds * 50; i++) {
        s.time += 0.02;
        rec.recordFrame(
          dtSeconds: 0.02,
          state: s,
          particles: 0,
          texts: 0,
          quality: QualityLevel.high,
          preset: QualityPreset.auto,
          worldScale: 1,
          webScale: 1,
          fpsCap: 0,
          logicalW: 1280,
          logicalH: 720,
          dpr: 1,
          winter: false,
          coop: false,
          charId: 'ranger',
        );
      }
    }

    rec.startRecording(charId: 'ranger', winter: false, coop: false);
    play(400); // more than is kept
    final size = kv.data.values.map((v) => v.length).reduce((a, b) => a + b), keys = kv.data.length;
    play(400);
    rec.stopRecording();
    expect(kv.data.length, keys);
    expect(kv.data.values.map((v) => v.length).reduce((a, b) => a + b), lessThan(size * 1.05));
    expect((rec.report()['timeline1s']! as List).length, greaterThan(780)); // the live one has it all

    final next = PerfRecorder(storage: kv);
    final waves = [for (final b in next.report()['timeline1s']! as List) (b as Map)['wallSec'] as num];
    expect(waves.length, inInclusiveRange(290, 300));
    expect([for (var i = 1; i < waves.length; i++) waves[i] - waves[i - 1]], everyElement(closeTo(1, 0.05)));
    rec.dispose();
    next.dispose();
  });

  test('the histogram agrees with the sorted frames', () {
    final h = FrameHistogram();
    final all = [for (var i = 0; i < 1000; i++) (i * 37 % 1000) / 20]..forEach(h.add);
    all.sort();
    final [p50, p99] = h.percentiles(const [0.5, 0.99]);
    expect(p50, closeTo(all[500], 0.11));
    expect(p99, closeTo(all[989], 0.11));
    expect(h.over(33.4), closeTo(all.where((x) => x > 33.4).length / 10, 0.3));
    expect(h.lowFps(0.01), closeTo(1000 / (all.sublist(990).reduce((a, b) => a + b) / 10), 0.1));
    h.add(900);
    expect(h.max, 900);
    expect(h.lowFps(0.0001), closeTo(1000 / 900, 0.01));
  });
}
