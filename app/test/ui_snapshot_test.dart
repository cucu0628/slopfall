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

Future<void> frames(WidgetTester tester, [int n = 30]) async {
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
      await tester.pumpWidget(RepaintBoundary(key: _key, child: NightfallApp(patches: patches, storage: storage!, settings: Settings(storage.store), audio: false, windowFrame: tag == 'wide')));
      await frames(tester, 60);
      await shot(tester, '${tag}_menu');

      expect(find.text('NEW'), tag == 'wide' ? findsOneWidget : findsNothing);
      await tester.tap(find.text('PATCH NOTES'), kind: kind);
      await frames(tester);
      expect(find.text('Winter Update'), findsOneWidget);
      await shot(tester, '${tag}_patch');
      await tester.scrollUntilVisible(find.text('Art & performance'), 180);
      await frames(tester);
      expect(find.text('Art & performance').hitTestable(), findsOneWidget);
      if (tag == 'wide') {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.tap(find.text('BACK'), kind: kind);
      }
      await frames(tester);
      expect(find.text('NEW'), findsNothing);
      expect(Settings(storage.store).winter, isFalse);
      await tester.tap(find.byIcon(Icons.ac_unit_rounded), kind: kind);
      await frames(tester, 2);
      expect(Settings(storage.store).winter, isTrue);
      await tester.tap(find.text('NEW RUN'), kind: kind);
      await frames(tester);
      await shot(tester, '${tag}_chars');

      await tester.tap(find.text('Mage').first, kind: kind);
      // landscape phones pick a hero first, then press Play
      final play = find.text('PLAY');
      if (play.evaluate().isNotEmpty) {
        await frames(tester, 10);
        await shot(tester, '${tag}_chars');
        await tester.tap(play, kind: kind);
      }
      await frames(tester, 240);
      await shot(tester, '${tag}_game');

      // force a level-up choice
      final shell = tester.state(find.byType(GameShell));
      final s = (shell as dynamic).debugState;
      expect(s, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester);
      await shot(tester, '${tag}_pause');
      final toggle = find.byIcon(Icons.ac_unit_rounded);
      await tester.ensureVisible(toggle);
      await tester.tap(toggle, kind: kind);
      await frames(tester, 2);
      expect(Settings(storage.store).winter, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester, 10);

      (shell as dynamic).debugLevelUp();
      await frames(tester, 30);
      await shot(tester, '${tag}_levelup');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await frames(tester, 10);

      (shell as dynamic).debugKill();
      await frames(tester, 140);
      await shot(tester, '${tag}_over');

      await tester.tap(find.text('MAIN MENU'), kind: kind);
      await frames(tester, 20);
      final classic = await tester.runAsync(() => codexPortraitBytes('bat'));
      final snowy = await tester.runAsync(() => codexPortraitBytes('bat', winter: true));
      expect(classic, isNotNull);
      expect(snowy, isNotNull);
      expect(snowy, isNot(equals(classic)));
      await tester.tap(find.byIcon(Icons.ac_unit_rounded), kind: kind);
      await frames(tester, 2);
      await tester.tap(find.text('CODEX'), kind: kind);

      await frames(tester, 20);
      expect(find.byIcon(Icons.ac_unit_rounded), findsWidgets);
      expect(find.byType(RawImage), findsWidgets);
      await shot(tester, '${tag}_codex_winter');
      // the hero and weapon chapters, then back to the first page for the next size
      for (final (tab, name) in [('HEROES', 'codex_hero'), ('ARSENAL', 'codex_weapon'), ('CREATURES', '')]) {
        await tester.tap(find.text(tab), kind: kind);
        await frames(tester, 20);
        if (name.isNotEmpty) await shot(tester, '${tag}_$name');
      }
      await tester.ensureVisible(find.text('BACK'));
      await frames(tester, 2);
      await tester.tap(find.text('BACK'), kind: kind);
      await frames(tester, 20);
      await tester.tap(find.byIcon(Icons.ac_unit_rounded), kind: kind);
      await frames(tester, 2);
      await tester.tap(find.text('CODEX'), kind: kind);
      await frames(tester, 20);
      expect(find.byIcon(Icons.ac_unit_rounded), findsNothing);
      await shot(tester, '${tag}_codex');
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 5);
    }
  });
}
