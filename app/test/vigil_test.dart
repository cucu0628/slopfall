import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/ui/theme.dart';
import 'package:nightfall/ui/vigil.dart';

void main() {
  testWidgets('the scene moves only where it is meant to', (tester) async {
    Nf.simpleMotion.value = false;
    addTearDown(() => Nf.simpleMotion.value = false);

    Future<int> framesInOneSecond(Widget child) async {
      await tester.pumpWidget(MotionScope(child: MaterialApp(home: child)));
      await tester.pump();
      var n = 0;
      // simulate 144 Hz refresh (144 steps of 6944 us = ~1 s)
      for (var i = 0; i < 144; i++) {
        await tester.binding.delayed(const Duration(microseconds: 6944));
        if (!tester.binding.hasScheduledFrame) continue;
        n++;
        await tester.pump();
      }
      return n;
    }

    // non-winter main menu draws at 15 fps, not display refresh rate
    expect(await framesInOneSecond(const Vigil(winter: false)), inInclusiveRange(14, 16));
    // winter snow animates smoothly every refresh
    expect(await framesInOneSecond(const Vigil(winter: true)), greaterThan(100));
    // paused or simple motion draws nothing
    expect(await framesInOneSecond(const Vigil(winter: true, paused: true)), 0);
    expect(await framesInOneSecond(const Vigil(winter: false, paused: true)), 0);
    // FlameMark (used in ScreenTitle / Settings) also paces at 15 fps
    expect(await framesInOneSecond(const FlameMark(ambient: true)), inInclusiveRange(14, 16));

    Nf.simpleMotion.value = true;
    expect(await framesInOneSecond(const Vigil(winter: true)), 0);
    expect(await framesInOneSecond(const FlameMark(ambient: true)), 0);
  });
}
