// The codex fits its figures by a table of their extents instead of measuring
// pixels at run time: the table has to follow the artwork.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/render/canvas2d.dart';
import 'package:nightfall/render/entities/enemies.dart';
import 'package:nightfall/ui/codex_figure.dart';
import 'package:nightfall/ui/screens/codex.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

void main() {
  testWidgets('enemy extents match the artwork', (tester) async {
    await tester.runAsync(() async {
      const w = 640, c = w / 2;
      final wrong = <String>[];
      for (final id in enemyDefs.keys) {
        // both seasons on one sheet: the box has to hold either
        final sheet = offscreen(w, w, (g) {
          for (final winter in [false, true]) {
            g.save();
            g.translate(c, c);
            drawEnemy(g, portraitEnemy(id), 0, 0, 0.4, 0, 1, winter: winter);
            g.restore();
          }
        });
        final px = (await sheet.image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint32List();
        sheet.dispose();
        var x0 = w, y0 = w, x1 = 0, y1 = 0;
        for (var y = 0; y < w; y++) {
          for (var x = 0; x < w; x++) {
            if (px[y * w + x] >>> 24 < 8) continue;
            x0 = math.min(x0, x);
            x1 = math.max(x1, x + 1);
            y0 = math.min(y0, y);
            y1 = math.max(y1, y + 1);
          }
        }
        final now = (x0 - c, y0 - c, x1 - c, y1 - c);
        final (l, t, r, b) = enemyBounds[id] ?? (0.0, 0.0, 0.0, 0.0);
        final off = [(now.$1 - l).abs(), (now.$2 - t).abs(), (now.$3 - r).abs(), (now.$4 - b).abs()].reduce(math.max);
        if (off > 1.5) wrong.add("  '$id': $now,");
      }
      expect(wrong, isEmpty, reason: 'update enemyBounds in codex_figure.dart:\n${wrong.join('\n')}');
    });
  });

  testWidgets('arrow keys walk the book and Escape leaves it', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    var left = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CodexScreen(onBack: () => left++))));
    await tester.pump(const Duration(seconds: 1));
    final first = codexCurrent;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 1));
    final second = codexCurrent;
    expect(second, isNot(first));
    // a row down and up again
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump(const Duration(seconds: 1));
    expect(codexCurrent, isNot(second));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(seconds: 1));
    expect(codexCurrent, first);
    await tester.pump(const Duration(seconds: 1));
    // nothing moves on a page that is only being read
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(left, 1);
  });
}
