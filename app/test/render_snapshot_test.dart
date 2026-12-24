// Renders a few seconds of demo play into PNG files so the artwork can be
// checked by eye. Writes to $SNAPSHOT_DIR (skipped when unset).

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/game/input.dart';
import 'package:nightfall/game/session.dart';
import 'package:nightfall/game/touch.dart';
import 'package:nightfall/render/canvas2d.dart';
import 'package:nightfall/render/chest_art.dart';
import 'package:nightfall/render/entities/enemies.dart';
import 'package:nightfall/render/entities/pickups.dart';
import 'package:nightfall/render/glyphs.dart';
import 'package:nightfall/render/heroes/index.dart';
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

  await family('NightfallDisplay', ['NightfallDisplay-Medium.ttf', 'NightfallDisplay-Bold.ttf', 'NightfallDisplay-Black.ttf']);
  await family('NightfallText', ['NightfallText-Regular.ttf', 'NightfallText-SemiBold.ttf', 'NightfallText-Bold.ttf', 'NightfallText-ExtraBold.ttf']);
  await family('NightfallSans', ['NightfallSans-Regular.ttf', 'NightfallSans-SemiBold.ttf', 'NightfallSans-Bold.ttf']);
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

  testWidgets('bosses in every phase', (tester) async {
    await tester.runAsync(() async {
      const cell = 260, cols = 9;
      const poses = <String, List<(String, int, double)>>{
        'slimeking': [('leap', 1, 0.5), ('leap', 2, 0.4), ('slide', 2, 0.2)],
        'necrolord': [('raise', 0, 0.3), ('blink', 1, 0.1), ('skulls', 0, 0.2)],
        'broodmother': [('pounce', 1, 0.4), ('drop', 2, 0.75), ('venom', 0, 0.2)],
        'golem': [('slam', 1, 0.6), ('charge', 2, 0.3), ('slam', 1, 1.1)],
        'wyrm': [('breath', 0, 0.2), ('dive', 2, 0.3), ('coil', 1, 0.4)],
        'voideye': [('laser', 1, 0.6), ('blink', 1, 0.09), ('pull', 1, 0.5)],
      };
      final sheet = offscreen(cell * cols * 2, cell * bossOrder.length * 2, (g) {
        g.scale(2, 2);
        g.fillStyle = '#26352a';
        g.fillRect(0, 0, cell * cols, cell * bossOrder.length);
        for (final (row, id) in bossOrder.indexed) {
          for (var i = 0; i < cols; i++) {
            final def = enemyDefs[id]!;
            final x = i * cell + cell / 2 + (id == 'wyrm' ? 50 : 0), y = row * cell + cell * 0.55;
            final e = Enemy(id: 1, type: id, x: x, y: y)
              ..boss = true
              ..radius = def.radius
              ..hp = def.hp
              ..maxHp = def.hp
              ..phase = i < 3 ? i : i % 3;
            if (id == 'wyrm') e.trail = [for (var k = 0; k < 9; k++) ...[x + math.sin(-k * 0.2) * 110, y + (math.cos(k * 0.2) - 1) * 110]];
            if (i >= 3 && i < 6) {
              final (move, state, at) = poses[id]![i - 3];
              e
                ..move = move
                ..state = state
                ..t = at
                ..tx = 1;
            }
            if (i == 6) e.exposed = 1;
            if (i == 7) e.ward = 0.4;
            if (i == 8) e.flash = 0.1;
            drawEnemy(g, e, x, y, 0.7 + i * 0.13, i == 1 ? -0.8 : 0.8, 0.6, winter: i == 0 && row.isOdd);
          }
        }
      });
      if (dir != null) {
        final png = await sheet.image.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/bosses.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
      sheet.dispose();
    });
  });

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

  testWidgets('heroes, standing, walking and hit', (tester) async {
    await tester.runAsync(() async {
      final sheet = offscreen(200 * characterIds.length, 620, (g) {
        g.fillStyle = '#1b1a26';
        g.fillRect(0, 0, 200 * characterIds.length, 620);
        for (final (i, id) in characterIds.indexed) {
          drawCharacterBody(g, id, i * 200 + 96, 160, 52, 0.95, 0.2, 0.4);
          drawCharacterBody(g, id, i * 200 + 104, 380, 52, -0.8, -0.6, 1.1, 2.2);
          // at the size they have in a run
          drawCharacterBody(g, id, i * 200 + 50, 550, 17, 0.95, 0.2, 0.4);
          drawCharacterBody(g, id, i * 200 + 130, 550, 17, 0.6, 0.8, 0.4, 0, true);
        }
      });
      if (dir != null) {
        final bytes = await sheet.image.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/heroes.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      }
      sheet.dispose();
    });
  });

  testWidgets('chests of every tier, closed to open', (tester) async {
    await tester.runAsync(() async {
      const opens = [0.0, 0.05, 0.4, 0.7, 1.0];
      final sheet = offscreen(230 * (opens.length + 1), 230 * chestTiers.length, (g) {
        g.fillStyle = '#24222b';
        g.fillRect(0, 0, 230 * (opens.length + 1), 230 * chestTiers.length);
        for (var tier = 0; tier < chestTiers.length; tier++) {
          for (final (i, open) in opens.indexed) {
            drawChest(g, i * 230 + 115, tier * 230 + 200, 66, tier, open: open, lock: open < 0.1);
          }
          // at the size it has on the ground
          drawPickup(g, Pickup(id: 1, kind: 'chest', x: 0, y: 0)..tier = tier, 1265, tier * 230 + 115, 0);
        }
      });
      if (dir != null) {
        final bytes = await sheet.image.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/chests.png').writeAsBytesSync(bytes!.buffer.asUint8List());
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

  testWidgets('a team with a Priest: Hallowed Ground, Smite, Soul Chain and the perks of a team', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await warmUpIconGlyphs();
      final r = Renderer()..resize(1280, 720);
      final state = createGame(12, [for (final (i, h) in ['priest', 'knight', 'mage'].indexed) PlayerSetup(i == 0 ? localId : 'p$i', h)], godMode: true, coop: true);
      final s = Session('priest', r, input: Input(TouchState()), initial: state);
      final [p, knight, mage] = state.players;
      for (final (q, x, y, evo) in [(p, 0.0, 0.0, 'judgement'), (knight, -230.0, 120.0, 'wrath'), (mage, 240.0, -60.0, 'lifeline')]) {
        q
          ..x = x
          ..y = y
          ..hp = 60
          ..weapons = [WeaponInst(id: q == p ? 'smite' : 'tether', level: 8, evolved: true, evo: evo)]
          ..perks = [for (final id in coopPerkIds) PerkInst(id: id)];
        refreshStats(q);
      }
      mage.weapons = [WeaponInst(id: 'smite'), WeaponInst(id: 'tether')];
      for (var i = 0; i < 14; i++) {
        spawnEnemy(state, i.isEven ? 'zombie' : 'skeleton', 330 * jsCos(i * 0.45), 220 * jsSin(i * 0.45), const EnemyScale(hp: 500, dmg: 0, speed: 0.2));
      }
      step(state, {localId: InputCmd(ability: true, ax: 200)});
      for (var i = 0; i < 400 && !(i > 40 && state.zones.any((z) => z.kind == 'smite2' && z.delay <= 0 && z.life > 0.2)); i++) {
        s.update(dt60);
      }
      expect(state.zones.map((z) => z.kind), containsAll(['hallow', 'smite2']));
      final rec = ui.PictureRecorder();
      s.paint(ui.Canvas(rec));
      rec.endRecording().dispose();
      if (dir != null) await snap(s, 1280, 720, '$dir/priest_team.png');
      r.dispose();
    });
  });

  testWidgets('minimap chests stand out over enemies in both themes', (tester) async {
    await tester.runAsync(() async {
      final r = Renderer();
      final state = createGame(12, [const PlayerSetup(localId, 'mage')]);
      final me = state.players.single;
      state.pickups.addAll([
        Pickup(id: 1, kind: 'chest', x: -750, y: -750),
        Pickup(id: 2, kind: 'chest', x: 1490, y: 1490, big: true),
        Pickup(id: 3, kind: 'relic', x: 750, y: -750),
        Pickup(id: 4, kind: 'bomb', x: 400, y: -750),
      ]);
      for (var i = 0; i < 80; i++) {
        state.enemies.add(Enemy(id: i + 10, type: 'bat', x: -750 + 380 * jsCos(i.toDouble()), y: -750 + 320 * jsSin(i * 3.0)));
      }
      state.enemies.add(Enemy(id: 91, type: 'bat', x: -750, y: -750)..elite = true);
      state.enemies.add(Enemy(id: 92, type: 'bat', x: -750, y: 750)..elite = true);
      state.enemies.add(Enemy(id: 93, type: 'golem', x: 680, y: 400)..boss = true);
      for (final (theme, size) in [('classic', 160), ('winter', 132)]) {
        r.winter = theme == 'winter';
        final map = offscreen(size, size, (g) => r.minimap.draw(g, state, me, 0, 0, size.toDouble(), 0, 1));
        final pixels = (await map.image.toByteData())!;
        // The lock must remain visible even with an elite at the exact same spot.
        final center = size ~/ 4;
        expect(pixels.getUint32(4 * (center * size + center)), 0xfff4afff);
        if (dir != null) {
          final bytes = await map.image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/minimap_$theme.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        }
        map.dispose();
      }
      r.dispose();
    });
  });

  testWidgets('the first paired wave announces both bosses together', (tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await warmUpIconGlyphs();
      final r = Renderer()..resize(1280, 720);
      final state = createGame(12, [const PlayerSetup(localId, 'mage')], godMode: true);
      final s = Session('mage', r, input: Input(TouchState()), initial: state);
      // Cross the wave boundary through Session so the spawn events reach the HUD.
      state.secret = SecretState(wave: 0, reward: state.secret.reward);
      state.wave
        ..n = pairedBossWave - 1
        ..timer = 0;
      for (var i = 0; i < 50; i++) {
        s.update(dt60);
      }
      final names = state.enemies.where((e) => e.boss).map((e) => enemyDefs[e.type]!.name).toList();
      expect(names, hasLength(2));
      expect(s.fx.activeBanner?.text, names.join(' & '));
      expect(s.fx.activeBanner?.sub, 'Wave $pairedBossWave bosses');
      if (dir != null) {
        await snap(s, 1280, 720, '$dir/boss_pair.png');
        r.touchMode = true;
        await snap(s, 740, 360, '$dir/boss_pair_phone.png');
        state.players.single.perks = [for (final id in [...perkIds.take(maxPerkSlots), secretPerk]) PerkInst(id: id)];
        await snap(s, 740, 360, '$dir/boss_pair_full.png');
      }
      s.fx.update(3);
      expect(s.fx.activeBanner, isNull);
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

  testWidgets('every biome in both themes', (tester) async {
    await tester.runAsync(() async {
      const game = 14;
      final seed = createGame(game, [const PlayerSetup(localId, 'knight')]).mapSeed;
      // the first chunk of each biome, spiralling out from the spawn
      final found = <String, (int, int)>{};
      for (var ring = 1; ring < 14 && found.length < 4; ring++) {
        for (var x = -ring; x <= ring; x++) {
          for (var y = -ring; y <= ring; y++) {
            final c = getChunk(seed, x, y);
            if (c.obstacles.length > 2) found.putIfAbsent(c.biome, () => (x, y));
          }
        }
      }
      expect(found.keys.toSet(), biomes.toSet());
      for (final winter in [false, true]) {
        for (final MapEntry(key: biome, value: (cx, cy)) in found.entries) {
          final r = Renderer()..winter = winter;
          final state = createGame(game, [const PlayerSetup(localId, 'knight')], godMode: true);
          final p = state.players.single;
          p
            ..x = p.px = cx * chunkSize + 256
            ..y = p.py = cy * chunkSize + 256;
          final s = Session('knight', r, input: Input(TouchState()), initial: state);
          if (dir != null) await snap(s, 1280, 720, '$dir/map_$biome${winter ? '_winter' : ''}.png', 2);
          r.dispose();
        }
      }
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
          if (p.deciding) s.input!.choose(0);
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
