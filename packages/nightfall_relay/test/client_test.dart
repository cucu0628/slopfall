// The connection as players see it. Runs natively and as in a browser:
//   dart test                                   dart test -p node test/client_test.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nightfall_relay/client.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:test/test.dart';

const _times = RelayTimes(giveUp: Duration(seconds: 3), retry: Duration(milliseconds: 50));

void main() {
  late StreamChannel<Object?> server;
  late Uri uri;

  setUp(() async {
    server = spawnHybridUri('relay_server.dart');
    final first = Completer<int>();
    server.stream.listen((m) => first.complete((m! as num).toInt()));
    uri = Uri.parse('ws://127.0.0.1:${await first.future}/ws');
  });
  tearDown(() => server.sink.close());

  test('messages go both ways, text and bytes', () async {
    final host = await RelayConnection.host(uri, times: _times);
    expect(parseCode(host.code!), host.code);
    final guest = await RelayConnection.join(uri, host.code!.toLowerCase(), times: _times);
    final atHost = StreamIterator(host.messages), atGuest = StreamIterator(guest.messages);
    expect(await atHost.moveNext(), isTrue);
    final ch = (jsonDecode(atHost.current as String) as Map)['ch'] as int;

    guest
      ..send('szia ő')
      ..send(Uint8List.fromList([7, 8]));
    await atHost.moveNext();
    expect(atHost.current, [ch, 1, ...utf8.encode('szia ő')]);
    await atHost.moveNext();
    expect(atHost.current, [ch, 0, 7, 8]);

    host
      ..send(Uint8List.fromList([ch, 1, ...utf8.encode('hello')]))
      ..send(Uint8List.fromList([ch, 0, 1, 2, 3]));
    await atGuest.moveNext();
    expect(atGuest.current, 'hello');
    await atGuest.moveNext();
    expect(atGuest.current, [1, 2, 3]);

    // the host leaves: it is over for the guest too
    host.close();
    expect(await atGuest.moveNext(), isFalse);
  });

  test('nothing is lost or doubled when the connections break', () async {
    final host = await RelayConnection.host(uri, times: _times);
    final guest = await RelayConnection.join(uri, host.code!, times: _times);
    final atHost = <int>[], atGuest = <int>[];
    host.messages.listen((m) {
      if (m is Uint8List) atHost.add(m[2] << 8 | m[3]);
    });
    guest.messages.listen((m) => atGuest.add((m as Uint8List)[0] << 8 | m[1]));
    const n = 600;
    for (var i = 0; i < n; i++) {
      host.send(Uint8List.fromList([1, 0, i >> 8, i & 255]));
      guest.send(Uint8List.fromList([i >> 8, i & 255]));
      if (i % 150 == 75) server.sink.add('drop');
      if (i % 10 == 0) await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final patience = Stopwatch()..start();
    while ((atHost.length < n || atGuest.length < n) && patience.elapsedMilliseconds < 5000) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    final all = [for (var i = 0; i < n; i++) i];
    expect(atHost, all);
    expect(atGuest, all);
    host.close();
  });

  test('says why it cannot join', () async {
    Matcher fails(String part) => throwsA(isA<RelayException>().having((e) => e.message, 'message', contains(part)));
    await expectLater(RelayConnection.join(uri, 'AAAAA', times: _times), fails('no lobby'));
    await expectLater(RelayConnection.host(Uri.parse('ws://127.0.0.1:9/ws'), times: _times), fails('cannot be reached'));
  });

  test('codes forgive how they are typed', () {
    expect(parseCode(' ab-c 23 '), 'ABC23');
    for (final bad in ['ABC2', 'ABC234', 'ABC10', '192.168.1.20', 'pc']) {
      expect(parseCode(bad), isNull);
    }
  });
}
