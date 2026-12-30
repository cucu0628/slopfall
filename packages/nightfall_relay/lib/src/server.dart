// The relay: a meeting point for players who cannot reach each other directly.
// It hands out lobby codes and passes messages on, without looking into them.
// The game runs on the host player's device.
//
// Everything is one WebSocket endpoint, /ws. The first message says what the
// player wants: {t: host}, {t: join, code} or {t: resume, key, got}; the answer
// is {t: ok, ...} or {t: no, why}. From there on leg.dart takes over.
//
// A guest's messages go to the host as they are, and back. The host has one
// connection for all guests, so its messages carry a channel:
//   [channel][0 = bytes, 1 = text][message]
// and the relay adds {t: in, ch} / {t: out, ch} when a guest comes or goes; the
// host may send {t: kick, ch}.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'codes.dart';
import 'leg.dart';

class RelayLimits {
  final int lobbies, guests, connectionsPerIp;

  /// New lobbies and wrong codes per address and minute.
  final int newLobbies, wrongCodes;

  /// Largest single message, and how much may wait for a player who is slow or
  /// gone for a moment.
  final int messageBytes, pendingBytes;

  /// Messages and bytes a player may send per second, with some to spare for
  /// what piled up during a break.
  final int messagesPerSecond, bytesPerSecond;

  /// How long the place of a player who lost the connection is kept.
  final Duration grace;
  const RelayLimits({
    this.lobbies = 100,
    this.guests = 6, // more than fit in: the host says no to the rest itself
    this.connectionsPerIp = 24,
    this.newLobbies = 10,
    this.wrongCodes = 15,
    this.messageBytes = 2 << 20,
    this.pendingBytes = 6 << 20,
    this.messagesPerSecond = 500,
    this.bytesPerSecond = 512 << 10,
    this.grace = const Duration(seconds: 30),
  });
}

class Relay {
  final HttpServer _server;
  final Set<String> _origins;
  final RelayLimits limits;
  final void Function(String line) _log;
  final Map<String, _Lobby> _lobbies = {};
  final Map<String, _Peer> _peers = {}; // by key
  final Map<String, int> _connections = {}; // by address
  final Map<String, int> _created = {}, _missed = {}; // by address, this minute
  final Set<_Socket> _sockets = {};
  final Random _random = Random.secure();
  late final Timer _beat, _minute;

  Relay._(this._server, this._origins, this.limits, this._log) {
    _server.listen(_onRequest, onError: (_) {});
    _beat = Timer.periodic(const Duration(seconds: 1), (_) {
      for (final p in _peers.values) {
        p.leg.beat();
      }
    });
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      _created.clear();
      _missed.clear();
    });
  }

  /// Web pages may connect only from [origins]; the desktop and Android apps
  /// send none and are always welcome.
  static Future<Relay> serve({
    Object address = '127.0.0.1',
    int port = 8787,
    Set<String> origins = const {'https://asked.hu'},
    RelayLimits limits = const RelayLimits(),
    void Function(String line)? log,
  }) async => Relay._(await HttpServer.bind(address, port), origins, limits, log ?? (_) {});

  int get port => _server.port;
  int get lobbies => _lobbies.length;

  Future<void> close() async {
    _beat.cancel();
    _minute.cancel();
    for (final p in [..._peers.values]) {
      p.grace?.cancel();
    }
    dropConnections();
    await _server.close(force: true);
  }

  /// Breaks every connection, as a network failure would.
  void dropConnections() {
    for (final ws in [..._sockets]) {
      ws.close();
    }
  }

  Future<void> _onRequest(HttpRequest r) async {
    final response = r.response;
    void answer(int status, String text) {
      response
        ..statusCode = status
        ..headers.contentType = ContentType.text
        ..write(text);
      response.close().ignore();
    }

    if (r.uri.path == '/health') return answer(200, 'ok, ${_lobbies.length} lobbies, ${_peers.length} players\n');
    if (r.uri.path != '/ws') return answer(r.uri.path == '/' ? 200 : 404, 'Nightfall Survivors co-op relay\n');
    if (!WebSocketTransformer.isUpgradeRequest(r)) return answer(426, 'WebSocket only\n');
    final origin = r.headers.value('origin');
    if (origin != null && !_origins.contains(origin)) return answer(403, 'Not from here\n');
    // only the tunnel on this machine reaches us, so the header can be trusted
    final ip = r.headers.value('cf-connecting-ip') ?? r.connectionInfo?.remoteAddress.address ?? '';
    if ((_connections[ip] ?? 0) >= limits.connectionsPerIp) return answer(429, 'Too many connections\n');
    _connections[ip] = (_connections[ip] ?? 0) + 1;
    void leave() {
      final n = (_connections[ip] ?? 1) - 1;
      n > 0 ? _connections[ip] = n : _connections.remove(ip);
    }

    final _Socket ws;
    try {
      ws = _Socket(await WebSocketTransformer.upgrade(r, compression: CompressionOptions.compressionOff));
    } catch (_) {
      return leave();
    }
    _sockets.add(ws);
    _Peer? peer;
    var greeted = false;
    final patience = Timer(const Duration(seconds: 8), ws.close);
    ws.stream.listen(
      (m) {
        final p = peer;
        if (p != null) return _onMessage(p, ws, m as Object);
        if (greeted) return; // turned away, still closing
        greeted = true;
        patience.cancel();
        final result = m is String && m.length < 512 ? _greet(ws, ip, _json(m)) : null;
        if (result is _Peer) {
          peer = result;
        } else {
          ws.add(jsonEncode({'t': 'no', 'why': result ?? 'That is not a Nightfall game.'}));
          ws.close();
        }
      },
      onError: (_) {},
      onDone: () {
        patience.cancel();
        _sockets.remove(ws);
        leave();
        final p = peer;
        if (p != null && identical(p.ws, ws)) _onLost(p);
      },
    );
  }

  /// The player behind a new connection, or a [String] saying why not.
  Object _greet(_Socket ws, String ip, Map<String, Object?> m) {
    switch (m) {
      case {'t': 'host'}:
        if (_lobbies.length >= limits.lobbies) return 'All online lobbies are taken. Try again later.';
        final n = _created[ip] = (_created[ip] ?? 0) + 1;
        if (n > limits.newLobbies) return 'Too many new lobbies. Wait a minute.';
        String code;
        do {
          code = [for (var i = 0; i < codeLength; i++) codeAlphabet[_random.nextInt(codeAlphabet.length)]].join();
        } while (_lobbies.containsKey(code));
        final lobby = _Lobby(code);
        final host = lobby.host = _Peer(_newKey(), lobby, 0, limits);
        _lobbies[code] = lobby;
        _enter(host, ws, 0, {'key': host.key, 'code': code});
        _log('lobby opened, ${_lobbies.length} now');
        return host;
      case {'t': 'join', 'code': final String text}:
        if ((_missed[ip] ?? 0) >= limits.wrongCodes) return 'Too many wrong codes. Wait a minute.';
        final lobby = _lobbies[parseCode(text)];
        if (lobby == null) {
          _missed[ip] = (_missed[ip] ?? 0) + 1;
          return 'There is no lobby with that code.';
        }
        if (lobby.guests.length >= limits.guests) return 'The lobby is full.';
        final guest = _Peer(_newKey(), lobby, lobby.newChannel(), limits);
        lobby.guests[guest.channel] = guest;
        _enter(guest, ws, 0, {'key': guest.key});
        _deliver(lobby.host, jsonEncode({'t': 'in', 'ch': guest.channel}));
        return guest;
      case {'t': 'resume', 'key': final String key, 'got': final int got}:
        final p = _peers[key];
        if (p == null) return 'The connection is gone.';
        p.grace?.cancel();
        final old = p.ws;
        _enter(p, ws, got, const {});
        old?.close();
        return p;
    }
    return 'That is not a Nightfall game.';
  }

  String _newKey() => [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  void _enter(_Peer p, _Socket ws, int got, Map<String, Object?> more) {
    _peers[p.key] = p;
    p.ws = ws;
    ws.add(jsonEncode({'t': 'ok', 'got': p.leg.got, ...more}));
    p.leg.attach(ws.add, got);
  }

  void _onMessage(_Peer p, _Socket ws, Object m) {
    if (!identical(p.ws, ws)) return; // replaced by a newer connection
    if (m is String) {
      if (_json(m)['t'] == 'bye') _end(p);
      return;
    }
    final frame = m as Uint8List;
    if (frame.length > limits.messageBytes || !p.allowance.take(frame.length)) return _end(p);
    final message = p.leg.receive(frame);
    if (message == null) return;
    final lobby = p.lobby;
    if (!identical(p, lobby.host)) {
      _deliver(lobby.host, _wrap(p.channel, message));
    } else if (message is Uint8List) {
      if (message.length < 2) return;
      final guest = lobby.guests[message[0]];
      if (guest == null) return; // left a moment ago
      final body = Uint8List.sublistView(message, 2);
      _deliver(guest, message[1] == 1 ? utf8.decode(body, allowMalformed: true) : body);
    } else if (_json(message as String) case {'t': 'kick', 'ch': final int ch}) {
      final guest = lobby.guests[ch];
      if (guest != null) _end(guest);
    }
  }

  static Uint8List _wrap(int channel, Object message) {
    final body = message is String ? utf8.encode(message) : message as Uint8List;
    return Uint8List(body.length + 2)
      ..[0] = channel
      ..[1] = message is String ? 1 : 0
      ..setAll(2, body);
  }

  void _deliver(_Peer to, Object message) {
    to.leg.send(message);
    if (to.leg.pendingBytes > limits.pendingBytes) scheduleMicrotask(() => _end(to));
  }

  void _onLost(_Peer p) {
    p
      ..ws = null
      ..leg.detach()
      ..grace = Timer(limits.grace, () => _end(p));
  }

  /// Takes a player out for good; a host takes the lobby with them.
  void _end(_Peer p) {
    if (_peers.remove(p.key) == null) return;
    p.grace?.cancel();
    p.leg.detach();
    final ws = p.ws;
    p.ws = null;
    if (ws != null) {
      ws.add('{"t":"bye"}');
      ws.close();
    }
    final lobby = p.lobby;
    if (identical(p, lobby.host)) {
      _lobbies.remove(lobby.code);
      [...lobby.guests.values].forEach(_end);
      _log('lobby closed, ${_lobbies.length} left');
    } else if (lobby.guests.remove(p.channel) != null && _peers.containsKey(lobby.host.key)) {
      _deliver(lobby.host, jsonEncode({'t': 'out', 'ch': p.channel}));
    }
  }
}

/// A WebSocket that may be written to at any time: on one that is closing, what
/// is written goes nowhere instead of throwing.
class _Socket {
  final WebSocket _ws;
  bool _closed = false;
  _Socket(this._ws) {
    _ws.pingInterval = const Duration(seconds: 10);
  }

  Stream<Object?> get stream => _ws;

  void add(Object message) {
    if (!_closed && _ws.readyState == WebSocket.open) _ws.add(message);
  }

  void close() {
    _closed = true;
    _ws.close().ignore();
  }
}

class _Lobby {
  final String code;
  late final _Peer host;
  final Map<int, _Peer> guests = {}; // by channel
  int _last = 0;
  _Lobby(this.code);

  /// Channels go round, so a late message never reaches the next guest.
  int newChannel() {
    do {
      _last = _last % 255 + 1;
    } while (guests.containsKey(_last));
    return _last;
  }
}

class _Peer {
  final String key;
  final _Lobby lobby;
  final int channel;
  final Leg leg = Leg();
  final _Allowance allowance;
  _Socket? ws;
  Timer? grace;
  _Peer(this.key, this.lobby, this.channel, RelayLimits limits) : allowance = _Allowance(limits);
}

/// What a player may still send: refills with time, up to 20 seconds' worth.
class _Allowance {
  static const _spare = 20;
  final RelayLimits _limits;
  final Stopwatch _clock = Stopwatch()..start();
  late double _messages = 1.0 * _limits.messagesPerSecond * _spare, _bytes = 1.0 * _limits.bytesPerSecond * _spare;
  _Allowance(this._limits);

  bool take(int bytes) {
    final t = _clock.elapsedMicroseconds / 1e6;
    _clock.reset();
    _messages = min(_messages + t * _limits.messagesPerSecond, 1.0 * _limits.messagesPerSecond * _spare) - 1;
    _bytes = min(_bytes + t * _limits.bytesPerSecond, 1.0 * _limits.bytesPerSecond * _spare) - bytes;
    return _messages >= 0 && _bytes >= 0;
  }
}

Map<String, Object?> _json(String m) {
  try {
    final j = jsonDecode(m);
    return j is Map<String, Object?> ? j : const {};
  } catch (_) {
    return const {};
  }
}
