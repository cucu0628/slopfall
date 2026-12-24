import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'transport.dart';

const CoopNetwork lanNetwork = LanNetwork();

/// TCP port of a lobby (the next ones are tried when it is taken) and the UDP
/// port where lobbies listen for finders.
const int lanPort = 47630;
const int _portTries = 10;

/// UDP port where finders listen for lobbies.
const int _finderPort = 47631;
const String _path = '/nightfall';
const Duration _announceEvery = Duration(milliseconds: 1500);
const Duration _forgetAfter = Duration(seconds: 5);

/// A link that stays silent this long is dead (a phone out of reach).
const Duration _ping = Duration(seconds: 3);

class LanNetwork implements CoopNetwork {
  const LanNetwork();

  @override
  bool get available => true;

  @override
  Future<LobbyDoor> open() async {
    HttpServer? server;
    for (var i = 0; i < _portTries && server == null; i++) {
      try {
        server = await HttpServer.bind(InternetAddress.anyIPv4, lanPort + i);
      } on SocketException {
        // taken: another game on this machine, most likely
      }
    }
    if (server == null) throw const NetException('Could not open a port for the game.');
    final port = server.port;
    final addresses = [for (final a in await _ownAddresses()) port == lanPort ? a : '$a:$port'];
    final door = _LanDoor(server, addresses);
    await door._listenForFinders();
    return door;
  }

  @override
  Stream<List<FoundLobby>> find() {
    late final StreamController<List<FoundLobby>> out;
    final seen = <String, (FoundLobby, DateTime)>{};
    RawDatagramSocket? socket;
    Timer? timer;
    var cancelled = false;
    void publish() => out.add([for (final (lobby, _) in seen.values) lobby]);
    out = StreamController(
      onListen: () async {
        final s = await _bindUdp(_finderPort) ?? await _bindUdp(0);
        if (s == null) return;
        if (cancelled) return s.close();
        socket = s;
        s.listen((e) {
          if (e != RawSocketEvent.read) return;
          for (Datagram? d = s.receive(); d != null; d = s.receive()) {
            final found = _readAnnouncement(d);
            if (found == null) continue;
            final (id, lobby) = found;
            if (lobby == null) {
              if (seen.remove(id) != null) publish();
              continue;
            }
            // one machine may answer on several addresses: stay with the first
            final keep = seen[id]?.$1.address ?? lobby.address;
            seen[id] = (FoundLobby(lobby.info, keep), DateTime.now());
            publish();
          }
        }, onError: (_) {});
        Future<void> ask() async {
          final before = seen.length;
          seen.removeWhere((_, v) => DateTime.now().difference(v.$2) > _forgetAfter);
          if (seen.length != before) publish();
          final targets = await _broadcastAddresses();
          if (!cancelled) _shout(s, {'nightfall': 1, 'find': true}, targets, lanPort);
        }

        unawaited(ask());
        timer = Timer.periodic(_announceEvery, (_) => ask());
      },
      onCancel: () {
        cancelled = true;
        timer?.cancel();
        socket?.close();
      },
    );
    return out.stream;
  }

  @override
  Future<NetLink> join(String address) async {
    final (host, port) = parseAddress(address) ?? (throw const NetException('That is not an address. It looks like 192.168.1.20.'));
    // straight to the other machine, whatever proxy the system is set up with
    final client = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final ws = await WebSocket.connect('ws://$host:$port$_path', compression: CompressionOptions.compressionOff, customClient: client)
          .timeout(const Duration(seconds: 6));
      return _WsLink(ws);
    } catch (_) {
      throw NetException('Nobody answers at $address. Are you on the same network?');
    } finally {
      client.close();
    }
  }
}

/// `host` or `host:port`; null if it is neither.
(String, int)? parseAddress(String text) {
  final m = RegExp(r'^\s*([A-Za-z0-9._-]+)(?::(\d{1,5}))?\s*$').firstMatch(text);
  if (m == null) return null;
  final port = m[2] == null ? lanPort : int.parse(m[2]!);
  return port > 0 && port < 65536 ? (m[1]!, port) : null;
}

class _WsLink implements NetLink {
  final WebSocket _ws;
  _WsLink(this._ws) {
    _ws.pingInterval = _ping;
  }

  @override
  late final Stream<Object> messages = _ws.map<Object>((m) => m is String ? m : (m is Uint8List ? m : Uint8List.fromList(m as List<int>)));

  @override
  bool get interrupted => false; // it holds or it is gone

  @override
  void send(Object message) {
    if (_ws.readyState == WebSocket.open) _ws.add(message);
  }

  @override
  Future<void> close() async {
    try {
      await _ws.close();
    } catch (_) {}
  }
}

class _LanDoor implements LobbyDoor {
  final HttpServer _server;
  final String _id = '${math.Random().nextInt(1 << 31)}';
  final StreamController<NetLink> _guests = StreamController();
  RawDatagramSocket? _udp;
  Timer? _timer;
  LobbyInfo? _info;
  bool _closed = false;

  @override
  final List<String> addresses;

  _LanDoor(this._server, this.addresses) {
    _server.listen(_onRequest, onError: (_) {});
  }

  @override
  String? get code => null;

  @override
  Stream<NetLink> get guests => _guests.stream;

  @override
  bool get interrupted => false;

  @override
  Future<void> get lost => Completer<void>().future; // never

  Future<void> _onRequest(HttpRequest r) async {
    // the game sends no Origin: this is some web page poking around
    if (r.uri.path != _path || r.headers.value('origin') != null || !WebSocketTransformer.isUpgradeRequest(r)) {
      r.response.statusCode = HttpStatus.notFound;
      unawaited(r.response.close().catchError((Object _) => null));
      return;
    }
    try {
      final ws = await WebSocketTransformer.upgrade(r, compression: CompressionOptions.compressionOff);
      final link = _WsLink(ws);
      _closed ? unawaited(link.close()) : _guests.add(link);
    } catch (_) {
      // it went away while shaking hands
    }
  }

  /// Answers finders directly and announces the lobby on its own as well: some
  /// phones and routers let only one of the two through.
  Future<void> _listenForFinders() async {
    final s = _udp = await _bindUdp(lanPort);
    if (s == null) return; // no discovery; the address still works
    s.listen((e) {
      if (e != RawSocketEvent.read) return;
      for (Datagram? d = s.receive(); d != null; d = s.receive()) {
        if (_info != null && _decode(d)?['find'] == true) _tell(s, [d.address], d.port);
      }
    }, onError: (_) {});
    _timer = Timer.periodic(_announceEvery, (_) => _announceAll());
  }

  Future<void> _announceAll() async {
    if (_info == null) return;
    final targets = await _broadcastAddresses();
    final s = _udp;
    if (s != null && !_closed) _tell(s, targets, _finderPort);
  }

  void _tell(RawDatagramSocket s, List<InternetAddress> to, int port) {
    final i = _info;
    _shout(s, {
      'nightfall': 1,
      'id': _id,
      'port': _server.port,
      'open': i != null,
      if (i != null) ...{'host': i.host, 'players': i.players, 'max': i.max, 'build': i.build},
    }, to, port);
  }

  @override
  void announce(LobbyInfo? info) {
    _info = info;
    final s = _udp;
    if (s == null || _closed) return;
    unawaited(_broadcastAddresses().then((to) {
      if (!_closed) _tell(s, to, _finderPort);
    }));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _info = null;
    _closed = true;
    _timer?.cancel();
    final s = _udp;
    if (s != null) {
      _tell(s, await _broadcastAddresses(), _finderPort);
      s.close();
    }
    await _server.close();
    unawaited(_guests.close()); // completes only for someone who listens
  }
}

// ------------------------------------------------------------------ helpers

Future<RawDatagramSocket?> _bindUdp(int port) async {
  try {
    return await RawDatagramSocket.bind(InternetAddress.anyIPv4, port)
      ..broadcastEnabled = true;
  } catch (_) {
    return null;
  }
}

void _shout(RawDatagramSocket s, Map<String, Object?> message, List<InternetAddress> to, int port) {
  final bytes = utf8.encode(jsonEncode(message));
  for (final a in to) {
    try {
      s.send(bytes, a, port);
    } catch (_) {
      // this interface has no way out; another one may
    }
  }
}

Map<String, Object?>? _decode(Datagram d) {
  if (d.data.length > 1024) return null;
  try {
    final m = jsonDecode(utf8.decode(d.data));
    return m is Map<String, Object?> && m['nightfall'] == 1 ? m : null;
  } catch (_) {
    return null;
  }
}

/// The lobby's id and what it says, or no lobby when it has closed.
(String, FoundLobby?)? _readAnnouncement(Datagram d) {
  if (_decode(d) case {'id': final String id, 'port': final int port, 'open': final bool open}) {
    if (!open) return (id, null);
    if (_decode(d) case {'host': final String host, 'players': final int players, 'max': final int max, 'build': final String build}) {
      final ip = d.address.address;
      final info = LobbyInfo(host: host, players: players, max: max, build: build);
      return (id, FoundLobby(info, port == lanPort ? ip : '$ip:$port'));
    }
  }
  return null;
}

/// Bridges of containers and virtual machines: nobody to play with there.
final RegExp _virtual = RegExp(r'^(docker|br-|veth|virbr|vboxnet|vmnet|vEthernet|podman|cni)', caseSensitive: false);

Future<List<String>> _ownAddresses() async {
  try {
    final all = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final found = [
      for (final i in all)
        if (!_virtual.hasMatch(i.name))
          for (final a in i.addresses)
            if (!a.isLoopback && !a.isLinkLocal) a.address,
    ];
    // home networks first, a VPN after them
    int rank(String a) => a.startsWith('192.168.') ? 0 : (a.startsWith('10.') ? 1 : 2);
    return found..sort((a, b) => rank(a).compareTo(rank(b)));
  } catch (_) {
    return const [];
  }
}

/// Everyone on every network this machine is on, and this machine itself. Dart
/// doesn't tell the netmask: home networks are /24.
Future<List<InternetAddress>> _broadcastAddresses() async => [
      InternetAddress('255.255.255.255'),
      for (final a in await _ownAddresses()) InternetAddress('${a.substring(0, a.lastIndexOf('.'))}.255'),
      InternetAddress.loopbackIPv4,
    ];
