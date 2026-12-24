// Internet co-op against a real relay on this machine.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/game/session.dart';
import 'package:nightfall/net/lockstep.dart';
import 'package:nightfall/net/relay.dart';
import 'package:nightfall/net/room.dart';
import 'package:nightfall_relay/client.dart';
import 'package:nightfall_relay/server.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'net_test.dart' show refused, startTeam;

const _frame = 1 / 60;
const _hurry = RelayTimes(
  connect: Duration(seconds: 1),
  silence: Duration(seconds: 3),
  giveUp: Duration(milliseconds: 600),
  retry: Duration(milliseconds: 50),
);

Future<void> pause([int ms = 5]) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> until(bool Function() done) async {
  for (var i = 0; i < 1000 && !done(); i++) {
    await pause();
  }
  expect(done(), isTrue);
}

void main() {
  late Relay relay;
  late RelayNetwork net;
  setUp(() async {
    relay = await Relay.serve(port: 0);
    net = RelayNetwork('ws://127.0.0.1:${relay.port}/ws', times: _hurry);
  });
  tearDown(() => relay.close());

  test('a lobby by its code', () async {
    final host = await HostRoom.open(net, name: 'Anna', charId: 'mage');
    expect(parseCode(host.code!), host.code);
    final a = await GuestRoom.join(net, host.code!.toLowerCase(), name: 'Bence', charId: 'knight');
    final b = await GuestRoom.join(net, host.code!, name: 'Csilla', charId: 'ranger');
    a.pickHero('necro');
    await until(() => b.members.length == 3 && b.members[1].charId == 'necro');
    await a.leave();
    await until(() => host.members.length == 2 && b.members.length == 2);
    final gone = Completer<String>();
    b.onClosed = gone.complete;
    await host.leave();
    await gone.future.timeout(const Duration(seconds: 3));
    await until(() => relay.lobbies == 0);
  });

  test('says why someone cannot join', () async {
    await expectLater(GuestRoom.join(net, 'nope', name: '', charId: 'mage'), refused('not a room code'));
    await expectLater(GuestRoom.join(net, 'ABCDE', name: '', charId: 'mage'), refused('no lobby'));
    final host = await HostRoom.open(net, name: 'Host', charId: 'mage');
    for (var i = 1; i < maxTeam; i++) {
      await GuestRoom.join(net, host.code!, name: '', charId: 'mage');
    }
    await expectLater(GuestRoom.join(net, host.code!, name: '', charId: 'mage'), refused('full'));
    await host.leave();
    await expectLater(HostRoom.open(const RelayNetwork('ws://127.0.0.1:9/ws', times: _hurry), name: '', charId: 'mage'), refused('cannot be reached'));
  });

  test('a run survives broken connections', () async {
    final (host, _, sessions) = await startTeam(net, 3, wait: pause);
    for (var i = 0; i < 600; i++) {
      if (i == 200 || i == 400) relay.dropConnections();
      for (final s in sessions) {
        s.update(_frame);
      }
      if (i % 4 == 0) await pause(1);
    }
    final front = sessions[0].state.tick;
    expect(front, greaterThan(300));
    for (var i = 0; i < 400 && sessions.any((s) => s.state.tick < front); i++) {
      await pause();
      for (final s in sessions.skip(1)) {
        s.update(_frame);
      }
    }
    expect({for (final s in sessions) s.state.tick}, {front});
    expect({for (final s in sessions) stateDigest(s.state)}, hasLength(1));
    expect([for (final s in sessions.skip(1)) (s.coop!.link as GuestLockstep).corrections], [0, 0]);
    expect(sessions[0].state.players.any((p) => p.gone), isFalse);
    await host.leave();
  });

  test('without the relay the host waits, then plays on alone', () async {
    final (host, guests, sessions) = await startTeam(net, 2, wait: pause);
    final Session s = sessions[0];
    String? closed, guestClosed;
    host.onClosed = (why) => closed = why;
    guests[0].onClosed = (why) => guestClosed = why;
    s.update(_frame);
    await relay.close();
    await until(() => s.coop!.link.trouble != null);
    expect(s.coop!.link.trouble, contains('Reconnecting'));
    final stood = s.state.tick;
    s.update(_frame);
    expect(s.state.tick, stood);
    await until(() => s.coop!.link.trouble == null && guestClosed != null);
    s.update(_frame);
    s.update(_frame);
    expect(s.state.tick, greaterThan(stood));
    expect(s.state.players[1].gone, isTrue);
    expect(closed, isNull);
    host.endRun();
    expect(closed, contains('lost'));
  });
}
