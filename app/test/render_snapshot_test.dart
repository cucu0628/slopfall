// Renders a few seconds of demo play into PNG files so the artwork can be
// checked by eye. Writes to $SNAPSHOT_DIR (skipped when unset).

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/game/input.dart';
import 'package:nightfall/game/session.dart';
import 'package:nightfall/game/touch.dart';
import 'package:nightfall/render/canvas2d.dart';
import 'package:nightfall/render/entities/enemies.dart';
import 'package:nightfall/render/glyphs.dart';
import 'package:nightfall/render/renderer.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

Future<void> loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }

  await family('NightfallSans', ['NightfallSans-Regular.ttf', 'NightfallSans-SemiBold.ttf', 'NightfallSans-Bold.ttf', 'NightfallSans-ExtraBold.ttf', 'NightfallSans-Black.ttf']);
  await family('NightfallSerif', ['NightfallSerif-Regular.ttf', 'NightfallSerif-Italic.ttf', 'NightfallSerif-Bold.ttf']);
  final icons = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
  for (final c in ['A', 'B', 'C', 'D']) {
    await family('NightfallIcons$c', ['NightfallIcons$c.ttf']);
  }
}

Future<void> snap(Session s, double w, double h, String path, [double dpr = 1]) async {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec)..scale(dpr);
  s.renderer
    ..resize(w, h)
    ..dpr = dpr;
  // ground chunks are created two per frame: warm the cache first
  for (var i = 0; i < 12; i++) {
    s.paint(ui.Canvas(ui.PictureRecorder()));
  }
  s.paint(canvas);
  final img = await rec.endRecording().toImage((w * dpr).toInt(), (h * dpr).toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  final dir = Platform.environment['SNAPSHOT_DIR'];

  testWidgets('regular enemies in both themes', (tester) async {
    await tester.runAsync(() async {
      final defs = enemyDefs.values.where((d) => !d.boss).toList();
      final sheet = offscreen(144 * defs.length, 288, (g) {
        for (var row = 0; row < 2; row++) {
          g.fillStyle = row == 0 ? '#15231a' : '#344e68';
          g.fillRect(0, row * 144, 144 * defs.length, 144);
          for (var i = 0; i < defs.length; i++) {
            final def = defs[i];
            final e = Enemy(id: i, type: def.id, x: 0, y: 0)..radius = def.radius;
            g.save();
            g.translate(i * 144 + 72, row * 144 + 78);
            g.scale(2.4, 2.4);
            drawEnemy(g, e, 0, 0, 0.4, 0, 1, winter: row == 1);
            g.restore();
          }
        }
      });
      if (dir != null) {
        final bytes = await sheet.image.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/enemies.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      }
      sheet.dispose();
    });
  });

  testWidgets('Void Orb renders with both timed perk indicators', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await warmUpIconGlyphs();
      final r = Renderer()..resize(1280, 720);
      final state = createGame(12, [const PlayerSetup(localId, 'mage')], godMode: true);
      final s = Session('mage', r, input: Input(TouchState()), initial: state);
      final p = state.players.single;
      p.weapons = [WeaponInst(id: 'void', level: 8, evolved: true, evo: 'horizon')];
      p.perks = [for (final id in ['bloodlust', 'precision', 'shatter', 'afterimage', 'duration']) PerkInst(id: id)];
      refreshStats(p);
      for (final (x, y) in [(-260.0, -70.0), (210.0, 140.0), (310.0, -150.0)]) {
        spawnEnemy(state, 'bat', p.x + x, p.y + y, const EnemyScale(hp: 500, dmg: 0, speed: 0));
      }
      killEnemy(state, spawnEnemy(state, 'bat', p.x, p.y + 400, waveScale(1)), p);
      step(state, {localId: InputCmd(dash: true, my: -1)});
      for (var i = 0; i < 60; i++) {
        s.update(dt60);
      }
      expect(state.zones.where((z) => z.kind == 'vortex' && z.delay <= 0), hasLength(3));
      expect(p.bloodlustStacks, greaterThan(0));
      expect(p.afterimageT, greaterThan(0));
      final rec = ui.PictureRecorder();
      s.paint(ui.Canvas(rec));
      rec.endRecording().dispose();
      if (dir != null) await snap(s, 1280, 720, '$dir/void_orb.png');
      p.perks.addAll([PerkInst(id: 'area'), PerkInst(id: 'haste'), PerkInst(id: secretPerk)]);
      expect(slottedPerks(p.perks), maxPerkSlots);
      startWave(state, 20);
      r.touchMode = true;
      if (dir != null) await snap(s, 740, 360, '$dir/full_perks.png');
      r.dispose();
    });
  });

  testWidgets('Engineer starts Overclock with a full formation', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await warmUpIconGlyphs();
      final r = Renderer()..resize(844, 390)..touchMode = true;
      final state = createGame(40, [const PlayerSetup(localId, 'engineer')], godMode: true);
      final s = Session('engineer', r, input: Input(TouchState()), initial: state);
      final p = state.players.single;
      p.weapons.single.level = 8;
      p.abilityLevel = 2;
      for (var i = 0; i < 10; i++) {
        spawnEnemy(state, 'zombie', p.x + 340 * jsCos(i * 0.63), p.y + 240 * jsSin(i * 0.63), waveScale(10));
      }
      step(state, {localId: InputCmd(ability: true)});
      for (var i = 0; i < 15; i++) {
        s.update(dt60);
      }
      expect(state.turrets, hasLength(5));
      final rec = ui.PictureRecorder();
      s.paint(ui.Canvas(rec));
      rec.endRecording().dispose();
      if (dir != null) await snap(s, 844, 390, '$dir/overclock.png');
      r.dispose();
    });
  });

  testWidgets('renders gameplay', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await warmUpIconGlyphs();
      for (final (name, charId, seconds, wave) in [('knight', 'knight', 20.0, 3), ('mage', 'mage', 12.0, 5), ('necro', 'necro', 14.0, 20), ('snowman', 'snowman', 16.0, 8)]) {
        final r = Renderer()..resize(1280, 720);
        final s = Session(charId, r, input: Input(TouchState()), initial: createGame(11 + wave, [PlayerSetup(localId, charId)], godMode: true));
        if (wave > 1) {
          s.state.enemies = [];
          startWave(s.state, wave);
        }
        for (var i = 0; i < seconds * 60; i++) {
          final p = s.state.players[0];
          if (p.choices != null) s.input!.choose(0);
          s.input!.keys
            ..clear()
            ..add((i ~/ 90) % 2 == 0 ? PhysicalKeyboardKey.keyD : PhysicalKeyboardKey.keyS);
          if (i % 300 == 0) s.input!.keys.add(PhysicalKeyboardKey.space);
          s.update(1 / 60);
        }
        if (dir != null) await snap(s, 1280, 720, '$dir/$name.png');
        if (dir != null && name == 'mage') await snap(s, 390, 844, '$dir/${name}_portrait.png');
        if (dir != null && name == 'mage') await snap(s, 960, 540, '$dir/${name}_hidpi.png', 2);
        if (dir != null) {
          r.winter = true;
          await snap(s, 1280, 720, '$dir/${name}_winter.png');
          r.winter = false;
        }
        r.dispose();
        expect(s.state.tick, greaterThan(0));
      }
    });
  });
}
