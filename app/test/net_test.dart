// Co-op without a screen: the packets, the lobby, and several sessions kept in
// step over a fake network and over real sockets on this machine.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/game/input.dart';
import 'package:nightfall/game/session.dart';
import 'package:nightfall/game/touch.dart';
import 'package:nightfall/net/lan_native.dart';
import 'package:nightfall/net/lockstep.dart';
import 'package:nightfall/net/protocol.dart';
import 'package:nightfall/net/room.dart';
import 'package:nightfall/net/squeeze.dart';
import 'package:nightfall/net/transport.dart';
import 'package:nightfall/render/renderer.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'fake_network.dart';

const _frame = 1 / 60;

/// Lets everything sent so far arrive.
Future<void> settle() => Future<void>.delayed(Duration.zero);

Matcher refused(String part) => throwsA(isA<NetException>().having((e) => e.message, 'message', contains(part)));

Future<void> ready(HostRoom host, List<GuestRoom> guests, [Future<void> Function() wait = settle]) async {
  for (final g in guests) {
    g.setReady(true);
  }
  while (!host.canStart) {
    await wait();
  }
}

/// A lobby of [n], started; one bot-driven session per player.
Future<(HostRoom, List<GuestRoom>, List<Session>)> startTeam(CoopNetwork net, int n, {String? address, Future<void> Function() wait = settle}) async {
  final host = await HostRoom.open(net, name: 'Host', charId: 'mage');
  final sessions = <Session>[];
  void onStart(CoopRun run) => sessions.add(Session(run.team.firstWhere((m) => m.id == run.myId).charId, Renderer(), coop: run)..state.cfg.godMode = true);
  host.onStart = onStart;
  final guests = [
    for (var i = 1; i < n; i++) (await GuestRoom.join(net, address ?? host.code ?? host.addresses.first, name: 'Guest $i', charId: characterIds[i]))..onStart = onStart,
  ];
  await ready(host, guests, wait);
  host.start();
  while (sessions.length < n) {
    await wait();
  }
  return (host, guests, sessions);
}

/// Runs what has arrived, without new ticks from the host.
Future<void> catchUp(List<Session> sessions) async {
  for (var i = 0; i < 20; i++) {
    await settle();
    for (final s in sessions.skip(1)) {
      s.update(_frame);
    }
  }
}

void main() {
  group('packets', () {
    test('a command survives its trip', () {
      final (number, c) = decodeInput(encodeInput(65535, InputCmd(mx: -1, my: 0.5, ax: 123.25, ay: -4999.75, ability: true, choose: 3)))!;
      expect(number, 65535);
      expect((c.mx, c.ax, c.ay, c.ability, c.dash, c.choose), (-1, 123.25, -4999.75, true, false, 3));
      expect(c.my, closeTo(0.5, 0.005));
      final wild = packed(InputCmd(mx: double.nan, my: 1e9, ax: double.infinity, ay: -1e9, choose: 9999));
      expect((wild.mx, wild.my, wild.ax, wild.ay, wild.choose), (0, 1, 0, -5000, 127));
    });

    test('a tick survives its trip', () {
      final (cmds, numbers, left) = decodeTick(encodeTick([InputCmd(mx: 1), InputCmd(dash: true)], [0, 65535], [1]))!;
      expect(numbers, [0, 65535]);
      expect((cmds.length, cmds[0].mx, cmds[1].dash), (2, 1, true));
      expect(left, [1]);
    });

    test('garbage is ignored', () {
      for (final m in [Uint8List(0), Uint8List.fromList([2]), Uint8List.fromList([2, 200, 1]), Uint8List.fromList([2, 0, 5]), Uint8List.fromList([1, 2])]) {
        expect(decodeInput(m), isNull);
        expect(decodeTick(m), isNull);
        expect(decodeDigest(m), isNull);
      }
      expect(decodeJson('{'), isNull);
      expect(decodeJson('[1]'), isNull);
    });

    test('names stay short and visible', () {
      expect(cleanName('  Árvíztűrő\n tükörfúrógép '), 'Árvíztűrő  tük');
      expect(cleanName('\u202e '), 'Player');
      expect(cleanName(null), 'Player');
    });
  });

  group('lobby', () {
    test('guests see each other, change heroes and leave', () async {
      final net = FakeNetwork();
      final host = await HostRoom.open(net, name: 'Anna', charId: 'mage');
      final a = await GuestRoom.join(net, '10.0.0.1', name: 'Bence', charId: 'knight');
      final b = await GuestRoom.join(net, '10.0.0.1', name: 'Csilla', charId: 'ranger');
      await settle();
      List<String> seen(Room r) => [for (final m in r.members) '${m.name}:${m.charId}'];
      expect(seen(a), ['Anna:mage', 'Bence:knight', 'Csilla:ranger']);
      a.pickHero('necro');
      host.pickHero('snowman');
      await settle();
      for (final r in [host, a, b]) {
        expect(seen(r), ['Anna:snowman', 'Bence:necro', 'Csilla:ranger']);
      }
      expect(net.doors.values.single.info!.players, 3);
      await a.leave();
      await settle();
      expect(seen(b), ['Anna:snowman', 'Csilla:ranger']);
      String? why;
      b.onClosed = (r) => why = r;
      await host.leave();
      await settle();
      expect(why, isNotNull);
    });

    test('the start waits for every guest', () async {
      final net = FakeNetwork();
      final host = await HostRoom.open(net, name: 'Anna', charId: 'mage');
      expect(host.canStart, isFalse);
      final a = await GuestRoom.join(net, '10.0.0.1', name: 'Bence', charId: 'knight');
      final b = await GuestRoom.join(net, '10.0.0.1', name: 'Csilla', charId: 'ranger');
      a.setReady(true);
      await settle();
      expect([for (final m in host.notReady) m.name], ['Csilla']);
      expect([for (final m in b.members) m.ready], [false, true, false]);
      host.start();
      expect(host.running, isFalse);
      b.setReady(true);
      await settle();
      expect(host.canStart, isTrue);
      // changing heroes changes nothing about it, changing one's mind does
      a.pickHero('necro');
      await settle();
      expect(host.canStart, isTrue);
      a.setReady(false);
      await settle();
      expect(host.canStart, isFalse);
      await a.leave();
      await settle();
      expect(host.canStart, isTrue);
    });

    test('says why someone cannot join', () async {
      final net = FakeNetwork();
      final host = await HostRoom.open(net, name: 'Host', charId: 'mage');
      final guests = [for (var i = 1; i < maxTeam; i++) await GuestRoom.join(net, '10.0.0.1', name: '', charId: 'mage')];
      await expectLater(GuestRoom.join(net, '10.0.0.1', name: '', charId: 'mage'), refused('full'));
      await ready(host, guests);
      host.start();
      await expectLater(GuestRoom.join(net, '10.0.0.1', name: '', charId: 'mage'), refused('already begun'));
      await expectLater(GuestRoom.join(net, '10.0.0.9', name: '', charId: 'mage'), refused('Nobody'));
      final old = await net.join('10.0.0.1');
      old.send('{"t":"hello","v":$protocolVersion,"build":"other"}');
      expect(await old.messages.first, contains('another version'));
    });
  });

  group('lockstep', () {
    test('four sessions play the same run at uneven frame rates', () async {
      final (_, _, sessions) = await startTeam(FakeNetwork(), 4);
      for (var i = 0; i < 3600; i++) {
        for (final (k, s) in sessions.indexed) {
          if (i % (k + 1) == 0) s.update(_frame * (k + 1));
        }
        await settle();
      }
      await catchUp(sessions);
      expect(sessions[0].state.tick, greaterThan(3500));
      expect({for (final s in sessions) s.state.tick}, hasLength(1));
      expect({for (final s in sessions) stateDigest(s.state)}, hasLength(1));
      expect(sessions[0].state.players.every((p) => p.level > 1), isTrue);
      for (final s in sessions.skip(1)) {
        expect((s.coop!.link as GuestLockstep).corrections, 0);
      }
    });

    test('a guest that strays is put right', () async {
      final (_, _, sessions) = await startTeam(FakeNetwork(), 2);
      Future<void> play(int n) async {
        for (var i = 0; i < n; i++) {
          for (final s in sessions) {
            s.update(_frame);
          }
          await settle();
        }
        await catchUp(sessions);
      }

      await play(300);
      sessions[1].state.rng ^= 1;
      sessions[1].state.players[0].x += 50;
      await play(200);
      expect((sessions[1].coop!.link as GuestLockstep).corrections, 1);
      expect(stateDigest(sessions[1].state), stateDigest(sessions[0].state));
    });

    test('a guest that gets no answer asks again', () {
      final asked = <Object>[];
      final link = GuestLockstep(const ['a', 'b'], 'b', asked.add);
      final s = createGame(1, const [PlayerSetup('a', 'mage'), PlayerSetup('b', 'mage')]);
      void play(int ticks) {
        for (var i = 0; i < ticks; i++) {
          link.onBytes(encodeTick(List.filled(2, InputCmd()), const [0, 0], const []));
          expect(link.next(s), isA<TickStep>());
        }
        link.onBytes(encodeDigest(0, 1)); // never right
        expect(link.next(s), isNull);
      }

      play(1);
      expect(asked, hasLength(1));
      play(60);
      expect(asked, hasLength(1));
      play(60);
      expect(asked, hasLength(2));
    });

    test('a guest that froze catches up without holding up the others', () async {
      final (_, _, sessions) = await startTeam(FakeNetwork(), 3);
      for (var i = 0; i < 900; i++) {
        sessions[0].update(_frame);
        sessions[1].update(_frame);
        await settle();
      }
      expect(sessions[0].state.tick, greaterThan(890));
      expect(sessions[2].state.tick, 0);
      for (var i = 0; i < 60; i++) {
        for (final s in sessions) {
          s.update(_frame);
        }
        await settle();
      }
      expect(sessions[0].state.tick - sessions[2].state.tick, lessThan(35));
    });

    /// A guest whose computer only manages [perFrame] ticks a frame, [behind]
    /// ticks late; the state takes [travel] frames. Returns the frames until it
    /// is back in step, and how often it asked for the state.
    Future<(int, int)> comeBack({required int behind, required int perFrame, int travel = 5}) async {
      final host = createGame(1, const [PlayerSetup('a', 'mage'), PlayerSetup('b', 'mage')], godMode: true);
      var guest = createGame(1, const [PlayerSetup('a', 'mage'), PlayerSetup('b', 'mage')], godMode: true);
      late final HostLockstep lead;
      late final GuestLockstep link;
      final wire = <(int, Object)>[]; // in order, like a socket
      var frame = 0, asked = 0, arrives = 0;
      lead = HostLockstep(const ['a', 'b'], {
        1: (m) {
          arrives = max(arrives, frame + ((m as Uint8List)[0] == kindState ? travel : 0));
          wire.add((arrives, m));
        },
      });
      link = GuestLockstep(const ['a', 'b'], 'b', (_) {
        asked++;
        lead.onLost(1);
      });
      void hostTick() {
        final t = lead.next(host)! as TickStep;
        step(host, t.inputs);
        lead.ran(host);
      }

      for (var i = 0; i < behind; i++) {
        hostTick();
      }
      for (; frame < 6000; frame++) {
        hostTick();
        while (wire.isNotEmpty && wire.first.$1 <= frame) {
          link.onBytes(wire.removeAt(0).$2 as Uint8List);
        }
        link.elapsed(_frame);
        for (var n = 0; n < perFrame; n++) {
          switch (link.next(guest)) {
            case StateStep(:final state):
              guest = state;
            case TickStep(:final inputs):
              step(guest, inputs);
              link.ran(guest);
            case null:
          }
        }
        if (host.tick == guest.tick) {
          expect(stateDigest(guest), stateDigest(host));
          return (frame, asked);
        }
      }
      return (frame, asked);
    }

    test('a slow guest that is far behind goes on from the host\'s state', () async {
      final (frames, asked) = await comeBack(behind: 600, perFrame: 2);
      expect(asked, 1);
      expect(frames, lessThan(90)); // running it all takes 600
    });

    test('a fast guest runs what it has missed', () async {
      final (frames, asked) = await comeBack(behind: 600, perFrame: 12);
      expect(asked, 0);
      expect(frames, lessThan(70));
    });

    test('a slow connection is not asked for the state over and over', () async {
      final (frames, asked) = await comeBack(behind: 1200, perFrame: 2, travel: 240);
      expect(asked, 1);
      expect(frames, lessThan(700)); // running it all takes 1200
    });

    test('the state survives its trip', () async {
      final s = createGame(3, const [PlayerSetup('a', 'mage')]);
      final m = encodeState(77, await squeeze(jsonEncode(s.toJson())));
      final (tick, small) = decodeState(m)!;
      expect(tick, 77);
      expect(jsonDecode(await unsqueeze(small)), jsonDecode(jsonEncode(s.toJson())));
      expect(decodeState(Uint8List.fromList([kindState, 0, 0])), isNull);
    });

    test('the others go on when someone leaves', () async {
      final (_, guests, sessions) = await startTeam(FakeNetwork(), 3);
      for (var i = 0; i < 400; i++) {
        if (i == 200) await guests[0].leave();
        for (final (k, s) in sessions.indexed) {
          if (k != 1 || i < 200) s.update(_frame);
        }
        await settle();
      }
      await catchUp([sessions[0], sessions[2]]);
      expect(sessions[2].state.players[1].gone, isTrue);
      expect(stateDigest(sessions[2].state), stateDigest(sessions[0].state));
    });

    test('a guest sees their own hero react at once, without jumps, however late the host answers', () async {
      const team = [Member('p1', 'Host', 'mage'), Member('p2', 'Guest', 'knight')];
      final up = <(int, Object)>[], down = <(int, Object)>[]; // with the time of arrival, in ms
      final random = Random(1);
      var now = 0;
      // 60 to 100 ms each way, and the odd hiccup; nothing overtakes
      void put(List<(int, Object)> pipe, Object m) =>
          pipe.add((max(pipe.lastOrNull?.$1 ?? 0, now + 60 + random.nextInt(40) + (random.nextInt(100) == 0 ? 100 : 0)), m));
      Iterable<Uint8List> take(List<(int, Object)> pipe) sync* {
        while (pipe.isNotEmpty && pipe.first.$1 <= now) {
          yield pipe.removeAt(0).$2 as Uint8List;
        }
      }

      final hostLink = HostLockstep(['p1', 'p2'], {1: (m) => put(down, m)});
      final guestLink = GuestLockstep(['p1', 'p2'], 'p2', (m) => put(up, m));
      final input = Input(TouchState());
      final host = Session('mage', Renderer(), coop: CoopRun(seed: 5, team: team, myId: 'p1', link: hostLink));
      final guest = Session('knight', Renderer(), input: input, coop: CoopRun(seed: 5, team: team, myId: 'p2', link: guestLink));
      host.state.cfg.godMode = guest.state.cfg.godMode = true;
      var right = true, frames = 0;
      for (var frame = 0; frame < 900; frame++) {
        now = frame * 1000 ~/ 60;
        for (final m in take(up)) {
          final (number, c) = decodeInput(m)!;
          hostLink.onInput(1, number, c);
        }
        take(down).forEach(guestLink.onBytes);
        host.update(_frame);
        if (frame % 50 == 0) right = !right;
        input.keys
          ..clear()
          ..add(right ? PhysicalKeyboardKey.keyD : PhysicalKeyboardKey.keyA);
        final x = guest.here.$1;
        guest.update(_frame);
        if (frame < 60 || frame % 50 < 3 || guest.me.deciding) continue;
        final step = (guest.here.$1 - x) * (right ? 1 : -1) / (guest.me.stats.speed * _frame);
        // a hiccup while turning slows the hero down or hurries them for a moment
        expect(step, inExclusiveRange(0, 2.5), reason: 'frame $frame');
        frames++;
      }
      expect(frames, greaterThan(400));
      expect(guestLink.corrections, 0);
    });

    test('a second run can follow the first', () async {
      final (host, guests, sessions) = await startTeam(FakeNetwork(), 2);
      var calledOff = 0;
      guests[0].onEnd = () => calledOff++;
      host.endRun();
      await settle();
      expect(calledOff, 1);
      expect(host.members.length, 2);
      // everyone has to say so again
      host.start();
      expect(host.running, isFalse);
      await ready(host, guests);
      host.start();
      await settle();
      expect(sessions, hasLength(4));
      expect(sessions[2].state.mapSeed, sessions[3].state.mapSeed);
    });
  });

  group('local network', () {
    test('addresses', () {
      expect(parseAddress(' 192.168.1.20 '), ('192.168.1.20', lanPort));
      expect(parseAddress('host.local:4000'), ('host.local', 4000));
      for (final bad in ['', 'a b', '1.2.3.4:99999', 'http://x', '1.2.3.4/x']) {
        expect(parseAddress(bad), isNull);
      }
    });

    test('a lobby is found, joined and played over real sockets', () async {
      const net = LanNetwork();
      final tick = Duration(milliseconds: 5);
      final (host, guests, sessions) = await startTeam(net, 2, address: '127.0.0.1:${await _portOf(net)}', wait: () => Future.delayed(tick));
      for (var i = 0; i < 300; i++) {
        for (final s in sessions) {
          s.update(_frame);
        }
        if (i % 10 == 0) await Future<void>.delayed(tick);
      }
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(tick);
        sessions[1].update(_frame);
      }
      expect(sessions[0].state.tick, greaterThan(290));
      expect(stateDigest(sessions[1].state), stateDigest(sessions[0].state));

      final gone = Completer<void>();
      guests[0].onClosed = (_) => gone.complete();
      await host.leave();
      await gone.future.timeout(const Duration(seconds: 5));
    });

    test('finders see an open lobby until it closes', () async {
      const net = LanNetwork();
      final host = await HostRoom.open(net, name: 'Finder test', charId: 'mage');
      final lists = StreamIterator(net.find());
      Future<bool> until(bool Function(bool there) done) async {
        while (await lists.moveNext().timeout(const Duration(seconds: 8))) {
          if (done(lists.current.any((f) => f.info.host == 'Finder test'))) return true;
        }
        return false;
      }

      expect(await until((there) => there), isTrue);
      await host.leave();
      expect(await until((there) => !there), isTrue);
      await lists.cancel();
    });

    test('web pages are turned away', () async {
      const net = LanNetwork();
      final door = await net.open();
      final port = _port(door);
      await expectLater(
        WebSocket.connect('ws://127.0.0.1:$port/nightfall', headers: {'Origin': 'https://example.com'}),
        throwsA(isA<WebSocketException>()),
      );
      await door.close();
    });
  });
}

int _port(LobbyDoor door) => parseAddress(door.addresses.firstOrNull ?? '')?.$2 ?? lanPort;

/// The port the next lobby will get.
Future<int> _portOf(CoopNetwork net) async {
  final door = await net.open();
  final port = _port(door);
  await door.close();
  return port;
}
