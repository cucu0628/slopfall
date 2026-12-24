// Walks through every screen and writes PNGs to $SNAPSHOT_DIR for review.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/app.dart';
import 'package:nightfall/patch_notes.dart';
import 'package:nightfall/storage/run_storage.dart';
import 'package:nightfall/storage/settings.dart';
import 'package:nightfall/ui/icon_glyph.dart';
import 'package:nightfall/ui/screens/codex.dart' show codexPortraitBytes;
import 'package:shared_preferences/shared_preferences.dart';

import 'render_snapshot_test.dart' show loadFonts;

final _key = GlobalKey();

Future<void> shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SNAPSHOT_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> frames(WidgetTester tester, [int n = 34]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('every screen renders', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(warmUpIconGlyphs);
    SharedPreferences.setMockInitialValues({});
    final storage = await tester.runAsync(RunStorage.open);
    // tests run as a phone (which defaults to simple animations): walk the full ones
    Settings(storage!.store).simpleAnimations = false;
    final patches = (await tester.runAsync(loadPatches))!;
    // the desktop title bar talks to window_manager: answer like a normal window
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('window_manager'), (call) async {
      return switch (call.method) {
        'isMaximized' || 'isFullScreen' => false,
        _ => null,
      };
    });
    // desktop, a narrow window, and phones in landscape (how they are played)
    for (final (tag, size) in const [('wide', Size(1280, 720)), ('phone', Size(390, 844)), ('land', Size(844, 390)), ('land_small', Size(740, 360))]) {
      final kind = tag == 'wide' ? PointerDeviceKind.mouse : PointerDeviceKind.touch;
      await tester.binding.setSurfaceSize(size);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(RepaintBoundary(key: _key, child: NightfallApp(patches: patches, storage: storage, settings: Settings(storage.store), audio: false, windowFrame: tag == 'wide')));
      await frames(tester, 60);
      await shot(tester, '${tag}_menu');

      expect(find.text('New'), tag == 'wide' ? findsOneWidget : findsNothing);
      await tester.tap(find.text('Patch notes'), kind: kind);
      await frames(tester);
      expect(find.text('Winter Update'), findsOneWidget);
      await shot(tester, '${tag}_patch');
      await tester.scrollUntilVisible(find.text('Art & performance'), 180);
      await frames(tester);
      expect(find.text('Art & performance').hitTestable(), findsOneWidget);
      if (tag == 'wide') {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.text('Back'), kind: kind);
      }
      await frames(tester);
      expect(find.text('New'), findsNothing);
      expect(Settings(storage.store).winter, isFalse);
      await tester.tap(find.byIcon(Icons.ac_unit_rounded), kind: kind);
      await frames(tester, 2);
      expect(Settings(storage.store).winter, isTrue);
      await shot(tester, '${tag}_menu_winter');
      // settings: the volume and the animations
      await tester.tap(find.text('Settings'), kind: kind);
      await frames(tester);
      await shot(tester, '${tag}_settings');
      await tester.tap(find.text('Simple'), kind: kind);
      await frames(tester, 4);
      expect(Settings(storage.store).simpleAnimations, isTrue);
      await tester.tap(find.text('Full'), kind: kind);
      await frames(tester, 4);
      expect(Settings(storage.store).simpleAnimations, isFalse);
      await tester.tap(find.text('Back'), kind: kind);
      await frames(tester);
      expect(find.text('New run'), findsOneWidget);

      await tester.tap(find.text('New run'), kind: kind);
      await frames(tester);
      await shot(tester, '${tag}_chars');

      // choose a hero in the roster, then press Play
      // the longest text of all heroes
      await tester.ensureVisible(find.text('Priest').first);
      await tester.tap(find.text('Priest').first, kind: kind);
      await frames(tester, 50);
      await shot(tester, '${tag}_chars_priest');
      await tester.ensureVisible(find.text('Mage').first);
      await tester.tap(find.text('Mage').first, kind: kind);
      await frames(tester, 50);
      await shot(tester, '${tag}_chars_mage');
      await tester.ensureVisible(find.text('Play'));
      await frames(tester, 2);
      await tester.tap(find.text('Play'), kind: kind);
      await frames(tester, 240);
      await shot(tester, '${tag}_game');

      // force a level-up choice
      final shell = tester.state(find.byType(GameShell));
      final s = (shell as dynamic).debugState;
      expect(s, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      await shot(tester, '${tag}_pause');
      // settings from the pause screen return to it
      await tester.ensureVisible(find.text('Settings'));
      await tester.tap(find.text('Settings'), kind: kind);
      await frames(tester);
      await shot(tester, '${tag}_settings_pause');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      expect(find.text('Quit to menu'), findsOneWidget);
      final toggle = find.byIcon(Icons.ac_unit_rounded);
      await tester.ensureVisible(toggle);
      await tester.tap(toggle, kind: kind);
      await frames(tester, 2);
      expect(Settings(storage.store).winter, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      expect(find.text('Quit to menu'), findsNothing);

      // With a saved run, the primary action and its subtitle must still fit.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      await tester.ensureVisible(find.text('Quit to menu'));
      await tester.tap(find.text('Quit to menu'), kind: kind);
      await frames(tester);
      expect(find.text('Continue').hitTestable(), findsOneWidget);
      await shot(tester, '${tag}_menu_saved');
      await tester.tap(find.text('Continue'), kind: kind);
      await frames(tester);
      expect(find.text('Continue'), findsNothing);

      (shell as dynamic).debugLevelUp();
      // the cards burn in one after another
      await frames(tester, 70);
      await shot(tester, '${tag}_levelup');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await frames(tester, 10);

      // a chest: skipped to its result, then closed
      (shell as dynamic).debugChest(1);
      await frames(tester, 60);
      expect(find.text('Ironbound chest'), findsOneWidget);
      if (tag == 'wide') {
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
      } else {
        await tester.tapAt(const Offset(20, 200));
      }
      await frames(tester, 30);
      await shot(tester, '${tag}_chest');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await frames(tester, 20);
      expect(find.text('Ironbound chest'), findsNothing);

      (shell as dynamic).debugKill();
      await frames(tester, 140);
      await shot(tester, '${tag}_over');

      await tester.tap(find.text('Main menu'), kind: kind);
      await frames(tester, 20);
      final classic = await tester.runAsync(() => codexPortraitBytes('bat'));
      final snowy = await tester.runAsync(() => codexPortraitBytes('bat', winter: true));
      expect(classic, isNotNull);
      expect(snowy, isNotNull);
      expect(snowy, isNot(equals(classic)));
      await tester.tap(find.byIcon(Icons.ac_unit_rounded), kind: kind);
      await frames(tester, 2);
      await tester.tap(find.text('Codex'), kind: kind);

      await frames(tester, 36);
      expect(find.byIcon(Icons.ac_unit_rounded), findsWidgets);
      expect(find.byType(RawImage), findsWidgets);
      await shot(tester, '${tag}_codex_winter');
      // the hero and weapon chapters, then back to the first page for the next size
      for (final (tab, name) in [('Bosses', 'codex_boss'), ('Heroes', 'codex_hero'), ('Arsenal', 'codex_weapon'), ('Creatures', '')]) {
        await tester.tap(find.text(tab), kind: kind);
        await frames(tester, 20);
        if (name.isNotEmpty) await shot(tester, '${tag}_$name');
        final more = switch (tab) { 'Heroes' => 'Priest', 'Arsenal' => 'Soul Chain', _ => null };
        // a strip on narrow screens only builds what is in sight
        if (more == null || find.text(more).evaluate().isEmpty) continue;
        await tester.ensureVisible(find.text(more).first);
        await frames(tester, 2);
        await tester.tap(find.text(more).first, kind: kind);
        await frames(tester, 20);
        await shot(tester, '${tag}_${name}_new');
      }
      await tester.ensureVisible(find.text('Back'));
      await frames(tester, 2);
      await tester.tap(find.text('Back'), kind: kind);
      await frames(tester, 20);
      await tester.tap(find.byIcon(Icons.ac_unit_rounded), kind: kind);
      await frames(tester, 2);
      await tester.tap(find.text('Codex'), kind: kind);
      await frames(tester, 36);
      expect(find.byIcon(Icons.ac_unit_rounded), findsNothing);
      await shot(tester, '${tag}_codex');
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 5);
    }
  });
}
