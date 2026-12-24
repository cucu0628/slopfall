// The chest screen: its timing, skipping and layout. Also writes PNGs of its
// moments to $SNAPSHOT_DIR for review.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/ui/icon_glyph.dart';
import 'package:nightfall/ui/screens/chest.dart';
import 'package:nightfall/ui/screens/chest_scene.dart';
import 'package:nightfall/ui/theme.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'render_snapshot_test.dart' show loadFonts;

final _key = GlobalKey();

/// A chest of [tier], opened by a hero with a build of some breadth.
(Player, ChestOpening) _opened(int tier, {int seed = 1, bool evolve = false}) {
  final s = createGame(seed, [const PlayerSetup('p1', 'mage')]);
  final p = s.players[0];
  p.weapons = [for (final id in ['bolt', 'nova', 'frost', 'axe']) WeaponInst(id: id, level: 2)];
  p.perks = [for (final id in ['might', 'area', 'regen', 'crit', 'lifesteal']) PerkInst(id: id)];
  if (evolve) p.weapons[0].level = maxWeaponLevel;
  refreshStats(p);
  openChest(s, p, tier);
  return (p, p.chests.first);
}

Future<void> _show(WidgetTester tester, Size size, int tier, {int seed = 1, bool evolve = false, List<String>? sounds, VoidCallback? onDone, bool touch = false}) async {
  await tester.binding.setSurfaceSize(size);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final (p, chest) = _opened(tier, seed: seed, evolve: evolve);
  await tester.pumpWidget(RepaintBoundary(
    key: _key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: nightfallTheme(),
      builder: (context, child) => MotionScope(child: child!),
      home: Material(
        color: const Color(0xff2a3a30),
        child: ChestScreen(key: UniqueKey(), chest: chest, player: p, touch: touch, onSound: sounds?.add ?? (_) {}, onDone: onDone ?? () {}),
      ),
    ),
  ));
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SNAPSHOT_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final img = await (_key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  });
}

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < seconds * 60; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  setUp(() => Nf.simpleMotion.value = false);
  tearDown(() => Nf.simpleMotion.value = false);

  testWidgets('plays through, then waits without drawing', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(warmUpIconGlyphs);
    final sounds = <String>[];
    var done = 0;
    await _show(tester, const Size(1280, 720), 3, sounds: sounds, onDone: () => done++);
    var at = 0.0;
    for (final (i, t) in const [0.25, 1.1, 1.42, 1.8, 2.2, 3.4, 5.0, 12.0].indexed) {
      await _play(tester, t - at);
      at = t;
      await _shot(tester, 'chest_wide_$i');
    }
    expect(find.text('Kingsgrave chest'), findsOneWidget);
    expect(sounds.where((s) => s == 'reel'), hasLength(5));
    expect(sounds.where((s) => s == 'jackpot'), isNotEmpty);
    expect(sounds.indexOf('chestland'), lessThan(sounds.indexOf('chestopen')));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(done, 0);
    await tester.tap(find.text('Collect'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space, physicalKey: PhysicalKeyboardKey.space);
    expect(done, 1);
    await _play(tester, 1);
  });

  testWidgets('one reel, and a phone from landing to the last reel', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(warmUpIconGlyphs);
    await _show(tester, const Size(1280, 720), 0, seed: 3);
    await _play(tester, 6);
    await _shot(tester, 'chest_one');
    await _show(tester, const Size(844, 390), 2, touch: true);
    var at = 0.0;
    for (final (i, t) in const [0.45, 1.25, 1.72, 3.2].indexed) {
      await _play(tester, t - at);
      at = t;
      await _shot(tester, 'chest_phone_$i');
    }
    await _play(tester, 8);
  });

  testWidgets('skips on a key or a tap, but not by accident', (tester) async {
    var done = 0;
    Future<void> space() => tester.sendKeyEvent(LogicalKeyboardKey.space, physicalKey: PhysicalKeyboardKey.space);
    await _show(tester, const Size(1280, 720), 2, onDone: () => done++);
    await _play(tester, 0.1);
    await space(); // still mashing from the fight
    await _play(tester, 0.4);
    expect(find.text('Collect'), findsNothing);
    await space();
    await tester.pump();
    await space(); // a double press doesn't collect unseen loot
    expect(done, 0);
    await _play(tester, 0.4);
    expect(find.text('Collect'), findsOneWidget);
    await space();
    expect(done, 1);

    await _show(tester, const Size(844, 390), 1, touch: true, onDone: () => done++);
    await _play(tester, 0.6);
    await tester.tapAt(const Offset(60, 200));
    await _play(tester, 0.4);
    await tester.tapAt(const Offset(60, 200)); // only the button collects
    expect(done, 1);
    await tester.tap(find.text('Collect'));
    await tester.pump();
    expect(done, 2);
    await _play(tester, 1);
  });

  testWidgets('simple animations are short, reduced motion shows the result at once', (tester) async {
    Nf.simpleMotion.value = true;
    await _show(tester, const Size(844, 390), 3);
    await _play(tester, 1.7);
    expect(find.text('Collect'), findsOneWidget);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _show(tester, const Size(844, 390), 3);
    await tester.pump();
    expect(find.text('Collect'), findsOneWidget);
  });

  testWidgets('fits every screen with any number of reels', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(warmUpIconGlyphs);
    for (final size in const [Size(1920, 1080), Size(1280, 720), Size(844, 390), Size(740, 360), Size(390, 844)]) {
      final screen = Offset.zero & size;
      for (var n = 1; n <= 6; n++) {
        final at = ChestLayout(size, n);
        for (final r in [at.cabinet, ...at.windows, ...at.captions]) {
          expect(screen.contains(r.topLeft) && screen.contains(r.bottomRight), isTrue, reason: '$size with $n: $r');
        }
        expect(at.cabinet.top, greaterThanOrEqualTo(at.top + at.titleH));
        expect(at.buttonY, greaterThanOrEqualTo(at.cabinet.bottom), reason: '$size with $n');
        expect(at.buttonY + (at.small ? 40 : 50), lessThanOrEqualTo(size.height), reason: '$size with $n');
      }
      for (final (tier, evolve) in const [(0, false), (1, true), (2, false), (3, true)]) {
        await _show(tester, size, tier, evolve: evolve, seed: 7 + tier, touch: size.height < 520);
        await _play(tester, 12);
        expect(tester.takeException(), isNull);
        await _shot(tester, 'chest_${size.width.toInt()}_$tier');
      }
    }
  });
}
