import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/audio/mixer.dart';

void main() {
  test('every take of every sound is there, and nothing else', () {
    final files = {for (final f in Directory('assets/sounds').listSync().whereType<File>()) f.uri.pathSegments.last: f};
    expect(files.remove('CREDITS.txt'), isNotNull);
    expect(files.keys.toSet(), {
      for (final MapEntry(key: name, value: takes) in soundTakes.entries)
        for (var i = 0; i < takes; i++) '${name}_$i.ogg',
    });
    for (final f in files.values) {
      expect(String.fromCharCodes(f.readAsBytesSync().take(4)), 'OggS', reason: f.path);
    }
  });

  test('every sound the game asks for exists', () {
    final asked = RegExp(r"(?:SfxEvent|play|_playAt|onSound)\('(\w+)'");
    final names = {
      for (final dir in ['lib', '../packages/nightfall_sim/lib'])
        for (final f in Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
          for (final m in asked.allMatches(f.readAsStringSync())) m[1]!,
    };
    expect(names, contains('hit'));
    expect(names.difference(soundTakes.keys.toSet()), isEmpty);
    expect(soundRules.keys.toSet().difference(soundTakes.keys.toSet()), isEmpty);
  });

  test('a crowd of hits thins out and steps back', () {
    final mix = SoundMixer(math.Random(1));
    final voices = [for (var i = 0; i < 600; i++) ?mix.next('hit', i / 60, takes: 5)];
    expect(voices.length, lessThan(90)); // ten seconds, one asked for every tick
    expect(voices.length, greaterThan(40));
    expect(voices.last.volume, lessThan(0.6));
    for (var i = 1; i < voices.length; i++) {
      expect(voices[i].take, isNot(voices[i - 1].take));
    }
    // a pause, and it is fresh again
    expect(mix.next('hit', 30)!.volume, greaterThan(0.8));
  });

  test('weapon volleys leave room for impacts and deaths', () {
    final mix = SoundMixer(math.Random(4));
    final heard = <String, int>{};
    for (var frame = 0; frame < 1800; frame++) {
      for (final name in ['bolt', 'arrow', 'nova', 'frost', 'deploy', 'explode', 'hit', 'kill', 'gem', 'coin']) {
        if (mix.next(name, frame / 60) != null) heard[name] = (heard[name] ?? 0) + 1;
      }
    }
    expect(heard['hit'], greaterThan(45));
    expect(heard['kill'], greaterThan(45));
    expect(heard['explode'], greaterThan(30));
    expect(heard.values.reduce((a, b) => a + b), lessThanOrEqualTo(30 * 9));
  });

  test('one boss voice at a time, spaced out and silent during big moments', () {
    final mix = SoundMixer(math.Random(1));
    expect(mix.next('growl', 0), isNotNull);
    expect(mix.next('growl', 0), isNull);
    expect(mix.next('growl', 6.99), isNull);
    mix.next('phase', 7);
    expect(mix.next('growl', 8), isNull);
    expect(mix.next('growl', 9), isNotNull);
  });

  test('a big moment holds the others down, never itself', () {
    final mix = SoundMixer(math.Random(1));
    expect(mix.next('boss', 1)!.volume, 1);
    expect(mix.next('swing', 1.2)!.volume, lessThan(0.4));
    expect(mix.next('warn', 1.3)!.volume, 1);
    expect(mix.next('swing', 6)!.volume, greaterThan(0.8));
  });

  test('gems in a row never climb a scale', () {
    final mix = SoundMixer(math.Random(1));
    final speeds = [for (var i = 0; i < 40; i++) mix.next('gem', i * 0.2)!.speed];
    expect(speeds, everyElement(inInclusiveRange(0.88, 1.12)));
    expect(speeds.skip(20).reduce((a, b) => a + b) / 20, closeTo(1, 0.05));
  });
}
