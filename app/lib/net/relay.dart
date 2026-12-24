// Co-op over the internet: everyone connects to a small relay that passes the
// messages on (packages/nightfall_relay). The game still runs on the host's
// device. Works in browsers too. A short break in the connection only holds
// the messages up; the relay's client comes back by itself.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:nightfall_relay/client.dart';

import 'transport.dart';

const CoopNetwork relayNetwork = RelayNetwork(String.fromEnvironment('RELAY', defaultValue: 'wss://play.asked.hu/ws'));

class RelayNetwork implements CoopNetwork {
  final String url;
  final RelayTimes times;
  const RelayNetwork(this.url, {this.times = const RelayTimes()});

  @override
  bool get available => url.isNotEmpty;

  @override
  Future<LobbyDoor> open() async => _RelayDoor(await _reach(RelayConnection.host(Uri.parse(url), times: times)));

  /// Online lobbies are not listed: the host passes the code on.
  @override
  Stream<List<FoundLobby>> find() => const Stream.empty();

  @override
  Future<NetLink> join(String address) async {
    final code = parseCode(address);
    if (code == null) throw const NetException('That is not a room code. It has $codeLength letters and digits.');
    return _RelayLink(await _reach(RelayConnection.join(Uri.parse(url), code, times: times)));
  }

  static Future<RelayConnection> _reach(Future<RelayConnection> connecting) async {
    try {
      return await connecting;
    } on RelayException catch (e) {
      throw NetException(e.message);
    }
  }
}

/// A guest's way to the host.
class _RelayLink implements NetLink {
  final RelayConnection _relay;
  _RelayLink(this._relay);

  @override
  Stream<Object> get messages => _relay.messages;

  @override
  bool get interrupted => !_relay.up;

  @override
  void send(Object message) => _relay.send(message);

  @override
  Future<void> close() async => _relay.close();
}

/// The host's side: one connection to the relay that carries every guest on a
/// channel of its own (see the relay's server.dart for the format).
class _RelayDoor implements LobbyDoor {
  final RelayConnection _relay;
  final StreamController<NetLink> _guests = StreamController();
  final Map<int, _Channel> _channels = {};
  final Completer<void> _lost = Completer();
  bool _closed = false;

  _RelayDoor(this._relay) {
    _relay.messages.listen(_onMessage, onDone: () {
      for (final c in [..._channels.values]) {
        c._end();
      }
      if (!_closed) _lost.complete();
      _closed = true;
    });
  }

  @override
  String get code => _relay.code ?? '';

  @override
  List<String> get addresses => const [];

  @override
  Stream<NetLink> get guests => _guests.stream;

  @override
  bool get interrupted => !_closed && !_relay.up;

  @override
  Future<void> get lost => _lost.future;

  @override
  void announce(LobbyInfo? info) {}

  /// Everything goes through the one connection: this ends the links as well.
  @override
  Future<void> close() async {
    _closed = true;
    _relay.close();
  }

  void _onMessage(Object m) {
    if (m is Uint8List) {
      if (m.length < 2) return;
      final body = Uint8List.sublistView(m, 2);
      _channels[m[0]]?._in.add(m[1] == 1 ? utf8.decode(body, allowMalformed: true) : body);
      return;
    }
    switch (jsonDecode(m as String)) {
      case {'t': 'in', 'ch': final int ch}:
        _guests.add(_channels[ch] = _Channel(this, ch));
      case {'t': 'out', 'ch': final int ch}:
        _channels[ch]?._end();
    }
  }
}

class _Channel implements NetLink {
  final _RelayDoor _door;
  final int _number;
  final StreamController<Object> _in = StreamController();
  _Channel(this._door, this._number);

  @override
  Stream<Object> get messages => _in.stream;

  @override
  bool get interrupted => _door.interrupted;

  @override
  void send(Object message) {
    if (_in.isClosed) return;
    final body = message is String ? utf8.encode(message) : message as Uint8List;
    _door._relay.send(Uint8List(body.length + 2)
      ..[0] = _number
      ..[1] = message is String ? 1 : 0
      ..setAll(2, body));
  }

  @override
  Future<void> close() async {
    if (_in.isClosed) return;
    _door._relay.send(jsonEncode({'t': 'kick', 'ch': _number}));
    _end();
  }

  void _end() {
    if (identical(_door._channels[_number], this)) _door._channels.remove(_number);
    if (!_in.isClosed) unawaited(_in.close());
  }
}
