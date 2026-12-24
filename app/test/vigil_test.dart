import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/ui/theme.dart';
import 'package:nightfall/ui/vigil.dart';

void main() {
  testWidgets('the scene moves only where it is meant to', (tester) async {
    Nf.simpleMotion.value = false;
    addTearDown(() => Nf.simpleMotion.value = false);
    Future<bool> moving({bool paused = false, bool winter = true}) async {
      await tester.pumpWidget(MotionScope(child: MaterialApp(home: Vigil(winter: winter, paused: paused))));
      await tester.pump(const Duration(seconds: 1));
      return tester.binding.hasScheduledFrame;
    }

    expect(await moving(), isTrue);
    expect(await moving(winter: false), isTrue);
    expect(await moving(paused: true), isFalse);
    expect(await moving(), isTrue);
    Nf.simpleMotion.value = true;
    expect(await moving(), isFalse);
  });
}
