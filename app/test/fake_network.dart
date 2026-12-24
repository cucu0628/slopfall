// A co-op network inside one test: links are streams, lobbies a list.

import 'dart:async';

import 'package:nightfall/net/transport.dart';

class FakeNetwork implements CoopNetwork {
  /// The room code of its lobbies; joining takes it for the address.
  final String? code;
  FakeNetwork({this.code, this.available = true});

  final Map<String, FakeDoor> doors = {};

  @override
  final bool available;

  @override
  Future<LobbyDoor> open() async {
    final at = code ?? '10.0.0.${doors.length + 1}';
    return doors[at] = FakeDoor(at, code);
  }

  @override
  Stream<List<FoundLobby>> find() => Stream.value([
        for (final d in doors.values)
          if (d.info case final info?) FoundLobby(info, d.address),
      ]);

  @override
  Future<NetLink> join(String address) async {
    final door = doors[address];
    if (door == null || door.closed) throw NetException('Nobody answers at $address.');
    final (a, b) = FakeLink.pair();
    door._guests.add(a);
    return b;
  }
}

class FakeDoor implements LobbyDoor {
  final String address;
  final StreamController<NetLink> _guests = StreamController();
  LobbyInfo? info;
  bool closed = false;
  @override
  bool interrupted = false;
  final Completer<void> gone = Completer();
  FakeDoor(this.address, this.code);

  @override
  final String? code;

  @override
  Future<void> get lost => gone.future;

  @override
  List<String> get addresses => [address];

  @override
  Stream<NetLink> get guests => _guests.stream;

  @override
  void announce(LobbyInfo? info) => this.info = info;

  @override
  Future<void> close() async {
    closed = true;
    info = null;
  }
}

class FakeLink implements NetLink {
  final StreamController<Object> _in = StreamController();
  late final FakeLink _other;
  FakeLink._();

  @override
  bool interrupted = false;

  static (FakeLink, FakeLink) pair() {
    final a = FakeLink._(), b = FakeLink._();
    a._other = b;
    b._other = a;
    return (a, b);
  }

  @override
  Stream<Object> get messages => _in.stream;

  @override
  void send(Object message) {
    if (!_other._in.isClosed) _other._in.add(message);
  }

  @override
  Future<void> close() async {
    if (!_in.isClosed) unawaited(_in.close());
    if (!_other._in.isClosed) unawaited(_other._in.close());
  }
}
