// Co-op through the real app: two shells on one fake network, from the menu
// into a run and back to the lobby. Writes PNGs to $SNAPSHOT_DIR.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/app.dart';
import 'package:nightfall/net/room.dart';
import 'package:nightfall/storage/run_storage.dart';
import 'package:nightfall/storage/settings.dart';
import 'package:nightfall/ui/icon_glyph.dart';
import 'package:nightfall_sim/nightfall_sim.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_network.dart';
import 'render_snapshot_test.dart' show loadFonts;
import 'ui_snapshot_test.dart' show frames;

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

void main() {
  for (final (tag, size) in const [('wide', Size(1280, 720)), ('land', Size(844, 390)), ('land_small', Size(740, 360)), ('phone', Size(390, 844))]) {
    testWidgets('co-op from the menu to the lobby and back ($tag)', (tester) async {
      await tester.runAsync(loadFonts);
      await tester.runAsync(warmUpIconGlyphs);
      SharedPreferences.setMockInitialValues({});
      final storage = (await tester.runAsync(RunStorage.open))!;
      final net = FakeNetwork(), online = FakeNetwork(code: 'K7MPX');
      await tester.binding.setSurfaceSize(size);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(RepaintBoundary(
        key: _key,
        child: NightfallApp(patches: const [], storage: storage, settings: Settings(storage.store), audio: false, network: net, online: online),
      ));
      await frames(tester);
      await shot(tester, 'coop_${tag}_menu');
      final other = await HostRoom.open(net, name: 'Bence', charId: 'knight');
      await tester.tap(find.text('Co-op'));
      await frames(tester);
      expect(find.text('Bence'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Anna');
      // typing must not reach the game (M mutes)
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      expect(Settings(storage.store).muted, isFalse);
      await shot(tester, 'coop_${tag}_entrance');

      // join someone who then leaves
      await tester.ensureVisible(find.text('Join').last);
      await tester.tap(find.text('Join').last);
      await frames(tester);
      expect(find.textContaining('press Ready'), findsOneWidget);
      await tester.ensureVisible(find.text('Ready'));
      await tester.tap(find.text('Ready'));
      await frames(tester);
      expect(find.textContaining('Waiting for Bence'), findsOneWidget);
      expect(other.canStart, isTrue);
      expect([for (final m in other.members) m.name], ['Bence', 'Anna']);
      await shot(tester, 'coop_${tag}_guest');
      // the host calls the run off: back to the lobby
      other.start();
      await frames(tester, 30);
      expect(find.text('Not ready'), findsNothing);
      other.endRun();
      await frames(tester);
      expect(find.textContaining('The host has ended the run'), findsOneWidget);
      await other.leave();
      await frames(tester);
      expect(find.text('The host is gone.'), findsOneWidget);

      // host; two others join
      await tester.ensureVisible(find.text('Create online'));
      await tester.tap(find.text('Create online'));
      await frames(tester);
      expect(find.textContaining('Waiting for others'), findsOneWidget);
      expect(find.text('K7MPX'), findsOneWidget);
      await shot(tester, 'coop_${tag}_alone');
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      await tester.ensureVisible(find.text('Copy'));
      await tester.tap(find.text('Copy'));
      await frames(tester, 5);
      expect(copied, 'K7MPX');
      expect(find.text('Copied'), findsOneWidget);
      await frames(tester, 140);
      expect(find.text('Copy'), findsOneWidget);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
      CoopRun? theirs;
      final guests = [
        for (final (name, hero) in const [('Bence', 'knight'), ('Csilla', 'ranger')]) await GuestRoom.join(online, 'K7MPX', name: name, charId: hero),
      ];
      guests[0].onStart = (r) => theirs = r;
      await frames(tester);
      expect(find.text('Csilla'), findsOneWidget);
      guests[0].setReady(true);
      await frames(tester);
      expect(find.textContaining('Waiting for Csilla to be ready'), findsOneWidget);
      await tester.ensureVisible(find.text('Start'));
      await tester.tap(find.text('Start'));
      await frames(tester);
      expect(theirs, isNull);
      await shot(tester, 'coop_${tag}_lobby');
      guests[1].setReady(true);
      await frames(tester);
      await tester.ensureVisible(find.text('Start'));
      await tester.tap(find.text('Start'));
      await frames(tester, 220); // the run starts behind a veil
      expect(theirs!.team.length, 3);

      final shell = tester.state(find.byType(GameShell)) as dynamic;
      GameState state() => shell.debugState as GameState;
      expect(state().cfg.coop, isTrue);
      expect(state().tick, greaterThan(100));
      state().players[1].hp = 40;
      hurtPlayer(state(), state().players[2], 1e6);
      await frames(tester, 20);
      await shot(tester, 'coop_${tag}_game');

      // neither a level-up nor the menu stops the run
      shell.debugLevelUp();
      state().players[1].pendingLevels = 1;
      await frames(tester, 70);
      expect(find.textContaining('fight on'), findsOneWidget);
      await shot(tester, 'coop_${tag}_levelup');
      final before = state().tick;
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await frames(tester, 30);
      expect(find.textContaining('fight on'), findsNothing);
      expect(state().tick, greaterThan(before + 20));
      await shot(tester, 'coop_${tag}_choosing');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      final paused = state().tick;
      await frames(tester, 30);
      expect(find.text('End the run for everyone'), findsOneWidget);
      expect(state().tick, greaterThan(paused + 20));
      await shot(tester, 'coop_${tag}_pause');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester, 30);
      expect(find.text('End the run for everyone'), findsNothing);

      // down: the camera goes to a teammate; everyone down: the summary
      state().players[0].invuln = 0;
      hurtPlayer(state(), state().players[0], 1e6);
      await frames(tester, 20);
      expect(state().gameOver, isFalse);
      await shot(tester, 'coop_${tag}_fallen');
      state().players[1]
        ..choices = null
        ..pendingLevels = 0
        ..invuln = 0;
      hurtPlayer(state(), state().players[1], 1e6);
      await frames(tester, 140);
      expect(find.text('Your team has fallen'), findsOneWidget);
      await shot(tester, 'coop_${tag}_over');
      expect(storage.loadRun(), isNull);
      await tester.ensureVisible(find.text('Back to the lobby'));
      await tester.tap(find.text('Back to the lobby'));
      await frames(tester);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Csilla'), findsOneWidget);

      // once more, and called off from the pause menu: everyone is in the lobby
      for (final g in guests) {
        g.setReady(true);
      }
      var calledOff = false;
      guests[0].onEnd = () => calledOff = true;
      await frames(tester);
      await tester.ensureVisible(find.text('Start'));
      await tester.tap(find.text('Start'));
      await frames(tester, 60);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frames(tester, 30);
      await tester.ensureVisible(find.text('End the run for everyone'));
      await tester.tap(find.text('End the run for everyone'));
      await frames(tester);
      expect(calledOff, isTrue);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Csilla'), findsOneWidget);

      // out again; in by a typed code, written carelessly
      await tester.ensureVisible(find.text('Leave'));
      await tester.tap(find.text('Leave'));
      await frames(tester);
      // a wrong code is told on the spot, and the screen stays usable
      await tester.enterText(find.byType(TextField).last, 'K7MP');
      await frames(tester, 5);
      await tester.ensureVisible(find.text('Join').first);
      await tester.tap(find.text('Join').first);
      await frames(tester);
      expect(find.text('Nobody answers at K7MP.'), findsOneWidget);
      await shot(tester, 'coop_${tag}_wrong');
      final friend = await HostRoom.open(online, name: 'Dani', charId: 'mage');
      await tester.enterText(find.byType(TextField).last, ' k7m-px');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await frames(tester);
      expect(find.textContaining('press Ready'), findsOneWidget);
      await friend.leave();
      await tester.pumpWidget(const SizedBox());
      await frames(tester, 5);
    });
  }

  testWidgets('without the relay: the lobby shows the address to pass on', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(warmUpIconGlyphs);
    SharedPreferences.setMockInitialValues({});
    final storage = (await tester.runAsync(RunStorage.open))!;
    await tester.binding.setSurfaceSize(const Size(740, 360));
    tester.view.physicalSize = const Size(740, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: _key,
      child: NightfallApp(patches: const [], storage: storage, settings: Settings(storage.store), audio: false, network: FakeNetwork(), online: FakeNetwork(available: false)),
    ));
    await frames(tester);
    await tester.tap(find.text('Co-op'));
    await frames(tester);
    expect(find.text('Create online'), findsNothing);
    expect(find.textContaining('room code'), findsNothing);
    await shot(tester, 'coop_lan_entrance');
    await tester.tap(find.text('Create on this network'));
    await frames(tester);
    expect(find.text('10.0.0.1'), findsOneWidget);
    await shot(tester, 'coop_lan_alone');
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 5);
  });

  testWidgets('in a browser: online only, and what the player sees when the connection goes', (tester) async {
    await tester.runAsync(loadFonts);
    await tester.runAsync(warmUpIconGlyphs);
    SharedPreferences.setMockInitialValues({});
    final storage = (await tester.runAsync(RunStorage.open))!;
    final online = FakeNetwork(code: 'K7MPX');
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: _key,
      child: NightfallApp(patches: const [], storage: storage, settings: Settings(storage.store), audio: false, network: FakeNetwork(available: false), online: online),
    ));
    await frames(tester);
    await tester.tap(find.text('Co-op'));
    await frames(tester);
    expect(find.text('Create on this network'), findsNothing);
    expect(find.textContaining('address'), findsNothing);
    await shot(tester, 'coop_web_entrance');
    expect(find.textContaining('Games on your network'), findsNothing);
    await tester.tap(find.text('Create online'));
    await frames(tester);
    final guest = await GuestRoom.join(online, 'K7MPX', name: 'Bence', charId: 'knight')..setReady(true);
    await frames(tester);
    await tester.tap(find.text('Start'));
    await frames(tester, 60);
    final shell = tester.state(find.byType(GameShell)) as dynamic;
    final door = online.doors['K7MPX']!..interrupted = true;
    await frames(tester, 10);
    final stood = (shell.debugState as GameState).tick;
    await frames(tester, 20);
    expect((shell.debugState as GameState).tick, stood);
    expect(find.textContaining('Reconnecting'), findsOneWidget);
    await shot(tester, 'coop_web_trouble');
    // gone for good: the run ends alone, and then there is no lobby to go back to
    door.interrupted = false;
    await guest.leave();
    door.gone.complete();
    await frames(tester, 20);
    expect(find.textContaining('Reconnecting'), findsNothing);
    final s = shell.debugState as GameState;
    s.players[0].invuln = 0;
    hurtPlayer(s, s.players[0], 1e6);
    await frames(tester, 140);
    await tester.ensureVisible(find.text('Back to the lobby'));
    await tester.tap(find.text('Back to the lobby'));
    await frames(tester);
    expect(find.text('The connection was lost.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await frames(tester, 5);
  });
}
