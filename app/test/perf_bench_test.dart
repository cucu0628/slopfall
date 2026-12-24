// Frame cost breakdown of a heavy scene (wave 35, multiple bosses, 500 enemies)
// across every quality preset plus per-layer software raster isolation.
//   flutter test test/perf_bench_test.dart --reporter expanded

import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/game/input.dart';
import 'package:nightfall/game/session.dart';
import 'package:nightfall/game/touch.dart';
import 'package:nightfall/render/glyphs.dart';
import 'package:nightfall/render/quality.dart';
import 'package:nightfall/render/renderer.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'render_snapshot_test.dart' show loadFonts;

Future<(Session, Renderer)> _warmScene(QualityPreset preset) async {
  final r = Renderer()
    ..resize(1920, 1080)
    ..winter = const bool.fromEnvironment('WINTER')
    ..qualityPreset = preset
    ..dpr = 1;
  final s = Session('engineer', r, input: Input(TouchState()), initial: createGame(5, [const PlayerSetup(localId, 'engineer')], godMode: true));
  s.state.enemies = [];
  startWave(s.state, pairedBossWave);
  final p = s.state.players[0];
  p.weapons = [
    WeaponInst(id: 'frost', level: 8),
    WeaponInst(id: 'orbs', level: 8),
    WeaponInst(id: 'aura', level: 1),
  ];
  p.perks = [PerkInst(id: 'might', level: 1, power: -9)];
  refreshStats(p);
  for (var i = 0; i < 3600; i++) {
    s.input!.keys
      ..clear()
      ..add((i ~/ 120) % 2 == 0 ? PhysicalKeyboardKey.keyD : PhysicalKeyboardKey.keyW);
    if (p.deciding) s.input!.choose(0);
    s.update(1 / 60);
    if (i % 4 == 0) {
      final rec = ui.PictureRecorder();
      s.paint(ui.Canvas(rec));
      rec.endRecording().dispose();
    }
    if (i % 60 == 0) await Future<void>.delayed(Duration.zero);
  }
  return (s, r);
}

void main() {
  testWidgets('frame cost', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await warmUpIconGlyphs();
      final preset = const bool.fromEnvironment('REDUCED') ? QualityPreset.low : QualityPreset.high;
      final (s, r) = await _warmScene(preset);
      final p = s.state.players[0];
      final prof = <String, int>{};
      r.profile = prof;
      final sim = Stopwatch(), draw = Stopwatch(), raster = Stopwatch();
      const frames = 300, sampleEvery = 10;
      var worst = 0;
      for (var i = 0; i < frames; i++) {
        s.input!.keys
          ..clear()
          ..add((i ~/ 120) % 2 == 0 ? PhysicalKeyboardKey.keyD : PhysicalKeyboardKey.keyW);
        if (p.deciding) s.input!.choose(0);
        sim.start();
        s.update(1 / 60);
        sim.stop();
        final t0 = draw.elapsedMicroseconds;
        draw.start();
        final rec = ui.PictureRecorder();
        s.paint(ui.Canvas(rec));
        final pic = rec.endRecording();
        draw.stop();
        worst = (draw.elapsedMicroseconds - t0) > worst ? draw.elapsedMicroseconds - t0 : worst;
        if (i % sampleEvery == 0) {
          raster.start();
          final img = await pic.toImage(1920, 1080);
          raster.stop();
          img.dispose();
        }
        pic.dispose();
      }
      final st = s.state;
      // ignore: avoid_print
      print('enemies ${st.enemies.length}, projectiles ${st.projectiles.length}, pickups ${st.pickups.length}, '
          'particles ${s.fx.particles.length}, texts ${s.fx.texts.length}');
      // ignore: avoid_print
      print('sim  ${(sim.elapsedMicroseconds / frames / 1000).toStringAsFixed(2)} ms/frame');
      // ignore: avoid_print
      print('draw ${(draw.elapsedMicroseconds / frames / 1000).toStringAsFixed(2)} ms/frame (worst ${(worst / 1000).toStringAsFixed(1)} ms)');
      // ignore: avoid_print
      print('  (chunk record total ${((prof['chunk record'] ?? 0) / 1000).toStringAsFixed(1)} ms, raster start total ${((prof['chunk raster start'] ?? 0) / 1000).toStringAsFixed(1)} ms over $frames frames)');
      prof.remove('chunk record');
      prof.remove('chunk raster start');
      for (final e in prof.entries) {
        // ignore: avoid_print
        print('  ${e.key.padRight(28)} ${(e.value / frames / 1000).toStringAsFixed(2)} ms   worst ${((r.profileWorst[e.key] ?? 0) / 1000).toStringAsFixed(1)} ms');
      }
      // ignore: avoid_print
      print('software raster [${preset.name}] ${(raster.elapsedMicroseconds * sampleEvery / frames / 1000).toStringAsFixed(1)} ms/frame (CPU, not the GPU path)');

      // Measure every quality preset on the exact same warmed frame.
      r.profile = null;
      for (final tier in [QualityPreset.high, QualityPreset.medium, QualityPreset.low, QualityPreset.potato]) {
        r.qualityPreset = tier;
        // Let sprites rebuild once before timing.
        final warmRec = ui.PictureRecorder();
        s.paint(ui.Canvas(warmRec));
        warmRec.endRecording().dispose();
        await Future<void>.delayed(Duration.zero);

        final swDraw = Stopwatch(), swRaster = Stopwatch();
        const samples = 10;
        for (var i = 0; i < samples; i++) {
          swDraw.start();
          final rec = ui.PictureRecorder();
          s.paint(ui.Canvas(rec));
          final pic = rec.endRecording();
          swDraw.stop();
          swRaster.start();
          final img = await pic.toImage(1920, 1080);
          swRaster.stop();
          img.dispose();
          pic.dispose();
        }
        final dMs = swDraw.elapsedMicroseconds / samples / 1000;
        final rMs = swRaster.elapsedMicroseconds / samples / 1000;
        // ignore: avoid_print
        print('preset ${tier.name.padRight(8)} draw ${dMs.toStringAsFixed(2)} ms   raster ${rMs.toStringAsFixed(1)} ms   total ${(dMs + rMs).toStringAsFixed(1)} ms   (fpsCap ${r.effectiveFpsCap})');
      }
      r.dispose();
    });
  }, timeout: const Timeout(Duration(minutes: 5)));
}
