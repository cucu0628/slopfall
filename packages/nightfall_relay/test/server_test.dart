@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:nightfall_relay/client.dart';
import 'package:nightfall_relay/server.dart';
import 'package:test/test.dart';

const _times = RelayTimes(giveUp: Duration(milliseconds: 300), retry: Duration(milliseconds: 50));

void main() {
  late Relay relay;
  Future<Uri> start([RelayLimits limits = const RelayLimits(grace: Duration(milliseconds: 200))]) async {
    relay = await Relay.serve(port: 0, limits: limits);
    addTearDown(relay.close);
    return Uri.parse('ws://127.0.0.1:${relay.port}/ws');
  }

  Matcher refuses(String part) => throwsA(isA<RelayException>().having((e) => e.message, 'message', contains(part)));

  test('web pages only from the game\'s own site', () async {
    final uri = await start();
    await expectLater(WebSocket.connect('$uri', headers: {'Origin': 'https://example.com'}), throwsA(isA<WebSocketException>()));
    final ws = await WebSocket.connect('$uri', headers: {'Origin': 'https://asked.hu'});
    await ws.close();
  });

  test('answers a health check', () async {
    final uri = await start();
    final r = await (await HttpClient().getUrl(uri.replace(scheme: 'http', path: '/health'))).close();
    expect(r.statusCode, 200);
    expect(await utf8.decodeStream(r), startsWith('ok'));
  });

  test('a player who does not come back is out, and a host ends the lobby', () async {
    final uri = await start();
    final host = await RelayConnection.host(uri, times: _times);
    final out = Completer<void>();
    host.messages.listen((m) {
      if (m is String && m.contains('"out"')) out.complete();
    });
    // a guest that vanishes without a word
    final ws = await WebSocket.connect('$uri');
    ws.add(jsonEncode({'t': 'join', 'code': host.code}));
    await ws.close();
    await out.future.timeout(const Duration(seconds: 3));
    expect(relay.lobbies, 1);

    final guest = await RelayConnection.join(uri, host.code!, times: _times);
    host.close();
    await guest.messages.drain<void>().timeout(const Duration(seconds: 3));
    expect(relay.lobbies, 0);
  });

  test('guessing codes and piling up lobbies has limits', () async {
    final uri = await start(const RelayLimits(wrongCodes: 2, newLobbies: 2));
    for (var i = 0; i < 2; i++) {
      await expectLater(RelayConnection.join(uri, 'AAAAA', times: _times), refuses('no lobby'));
      await RelayConnection.host(uri, times: _times);
    }
    await expectLater(RelayConnection.join(uri, 'AAAAA', times: _times), refuses('Too many wrong'));
    await expectLater(RelayConnection.host(uri, times: _times), refuses('Too many new'));
  });

  test('floods, giants and garbage only end the one who sends them', () async {
    final uri = await start(const RelayLimits(messagesPerSecond: 5, messageBytes: 1000));
    final host = await RelayConnection.host(uri, times: _times);
    host.messages.listen((_) {});
    for (final attack in <void Function(RelayConnection)>[
      (c) => [for (var i = 0; i < 200; i++) c.send('x')],
      (c) => c.send(Uint8List(2000)),
    ]) {
      final bad = await RelayConnection.join(uri, host.code!, times: _times);
      attack(bad);
      await bad.messages.drain<void>().timeout(const Duration(seconds: 3));
    }
    final ws = await WebSocket.connect('$uri');
    ws.add([1, 2, 3]);
    expect(await ws.first, contains('not a Nightfall'));
    expect(relay.lobbies, 1);
    expect(host.up, isTrue);
  });
}
