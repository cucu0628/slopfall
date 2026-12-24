import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/ui/screens/settings.dart';

void main() {
  late List<double> volumes;
  late int mutes;
  late List<bool> animations;

  Future<void> pump(WidgetTester tester, {bool muted = false, bool simple = false}) async {
    volumes = [];
    mutes = 0;
    animations = [];
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SettingsScreen(
          volume: 0.5,
          muted: muted,
          onVolume: volumes.add,
          onToggleMute: () => mutes++,
          simpleAnimations: simple,
          onAnimations: animations.add,
          onBack: () {},
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the slider sets the volume and the speaker mutes', (tester) async {
    await pump(tester);
    expect(find.text('50%'), findsOneWidget);
    final slider = tester.getRect(find.byType(Slider));
    await tester.tapAt(Offset(slider.left + slider.width * 0.85, slider.center.dy));
    expect(volumes.last, greaterThan(0.7));
    await tester.tap(find.byIcon(Icons.volume_up_rounded));
    expect(mutes, 1);
  });

  testWidgets('muted shows as muted', (tester) async {
    await pump(tester, muted: true);
    expect(find.text('Muted'), findsOneWidget);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
  });

  testWidgets('the animation choices report the chosen one', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Simple'));
    expect(animations, [true]);
    await tester.tap(find.text('Full'));
    expect(animations, [true, false]);
  });
}
