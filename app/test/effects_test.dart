import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/render/effects.dart';
import 'package:nightfall/render/renderer.dart';

void main() {
  test('sustained slow frames trim effects and stable recovery restores them', () {
    final r = Renderer();
    addTearDown(r.dispose);
    r.observeFrame(0.5);
    expect(r.reducedEffects, isFalse);
    for (var i = 0; i < 30; i++) {
      r.observeFrame(1 / 25);
    }
    expect(r.reducedEffects, isTrue);
    for (var i = 0; i < 120; i++) {
      r.observeFrame(1 / 60);
    }
    expect(r.reducedEffects, isTrue);
    for (var i = 0; i < 240; i++) {
      r.observeFrame(1 / 60);
    }
    expect(r.reducedEffects, isFalse);
  });

  test('bursts retain the newest particles within the current budget', () {
    final fx = Effects()..burst(0, 0, '#fff', 1800);
    expect(fx.particles, hasLength(1500));
    fx.reducedEffects = true;
    fx.burst(1, 0, '#fff', 100);
    expect(fx.particles, hasLength(400));
    expect(fx.particles.where((p) => p.x == 1), hasLength(40));
  });
}
