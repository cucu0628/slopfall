import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/game/session.dart';
import 'package:nightfall/render/quality.dart';
import 'package:nightfall/render/renderer.dart';
import 'package:nightfall/ui/game_view.dart';

void main() {
  testWidgets('a frame rate limit draws every nth refresh, evenly', (tester) async {
    addTearDown(tester.view.display.reset);
    final r = Renderer();
    addTearDown(r.dispose);
    for (final (hz, cap, every) in [(60.0, FpsCap.auto, 1), (60.0, FpsCap.fps30, 2), (120.0, FpsCap.fps60, 2), (144.0, FpsCap.fps30, 4)]) {
      tester.view.display.refreshRate = hz;
      r.fpsCap = cap;
      final updates = <int>[];
      var refresh = 0;
      final s = Session('knight', r, onFrame: (_) => updates.add(refresh));
      await tester.pumpWidget(MaterialApp(home: GameView(key: ValueKey((hz, cap)), session: s)));
      for (; refresh < 600; refresh++) {
        await tester.pump(Duration(microseconds: (1e6 / hz).round()));
      }
      final last = updates.sublist(updates.length - 20);
      expect([for (var i = 1; i < last.length; i++) last[i] - last[i - 1]], everyElement(every), reason: '$hz Hz, ${cap.label}');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
