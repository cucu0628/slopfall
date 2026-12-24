import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/render/effects.dart';
import 'package:nightfall/render/renderer.dart';
import 'package:nightfall/render/sprites.dart';

void main() {
  test('sustained slow frames trim effects and stable recovery restores them', () {
    final r = Renderer();
    addTearDown(r.dispose);
    r.observeFrame(0.5);
    expect(r.reducedEffects, isFalse);
    for (var i = 0; i < 100; i++) {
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

  test('the resolution drops only while that helps', () {
    List<double> run(double Function(double scale) fps) {
      final set = <double>[];
      final r = Resolution((s) {
        set.add(s);
        return true;
      });
      for (var i = 0; i < 40; i++) {
        r.observe(fps(r.scale));
      }
      return set;
    }

    expect(run((_) => 60), isEmpty);
    expect(run((s) => 20 / s), [0.75, 0.55]); // the graphics card is the limit
    expect(run((s) => s == 1 ? 20 : 50), [0.75]); // enough already
    expect(run((_) => 20), [0.75, 1.0]); // the processor is: back to sharp
    // a slow stretch is over: sharp again after half a minute
    var second = 0;
    expect(run((_) => second++ < 3 ? 20 : 60), [0.75, 1.0]);
    expect((Resolution((_) => false)..observe(1)..observe(1)..observe(1)..observe(1)).scale, 1); // not on the web
  });

  test('only plain numbers are drawn from the shared image', () {
    expect(['128', '-25', '+11'].every(NumberBatch.has), isTrue);
    expect(['', 'DODGE!', '1 000', '2x'].any(NumberBatch.has), isFalse);
  });

  test('overlapping announcements wait their turn and keep their entrance animation', () {
    final fx = Effects()
      ..banner('Boss defeated')
      ..banner('Wave 21');
    fx.update(1);
    expect(fx.activeBanner?.text, 'Boss defeated');
    fx.update(0.65);
    expect(fx.activeBanner?.text, 'Wave 21');
    expect(fx.activeBanner?.life, fx.activeBanner?.max);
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
