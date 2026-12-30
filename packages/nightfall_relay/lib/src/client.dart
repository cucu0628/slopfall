import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'leg.dart';
import 'socket.dart';

/// Why the relay cannot be used, in words for the player.
class RelayException implements Exception {
  final String message;
  const RelayException(this.message);

  @override
  String toString() => message;
}

/// How long to wait for what. Tests are in more of a hurry.
class RelayTimes {
  /// Until a new connection has to be ready.
  final Duration connect;

  /// The relay speaks every second: after this much silence the connection is
  /// dead.
  final Duration silence;

  /// Give up coming back after this long.
  final Duration giveUp;

  /// Between two attempts to come back.
  final Duration retry;
  const RelayTimes({
    this.connect = const Duration(seconds: 8),
    this.silence = const Duration(seconds: 4),
    this.giveUp = const Duration(seconds: 30),
    this.retry = const Duration(seconds: 1),
  });
}

/// A player's connection to the relay. It survives a broken socket: messages
/// wait in line until it is back, and [messages] ends only when it is over.
class RelayConnection {
  final Uri _uri;
  final RelayTimes _times;
  final Leg _leg = Leg();
  final StreamController<Object> _in = StreamController();
  final Stopwatch _heard = Stopwatch()..start(), _spoke = Stopwatch()..start();
  late final Timer _watch;
  late String _key;
  RawSocket? _socket;
  bool _over = false;

  /// The lobby's code, for its host.
  String? code;

  RelayConnection._(this._uri, this._times) {
    final checkEvery = _times.silence ~/ 8;
    _watch = Timer.periodic(checkEvery > const Duration(milliseconds: 50) ? checkEvery : const Duration(milliseconds: 50), (_) {
      if (_leg.up && _heard.elapsed > _times.silence) _lost(_socket);
    });
  }

  /// Opens a lobby.
  static Future<RelayConnection> host(Uri uri, {RelayTimes times = const RelayTimes()}) => _open(uri, times, {'t': 'host'});

  /// Joins the lobby with this [code].
  static Future<RelayConnection> join(Uri uri, String code, {RelayTimes times = const RelayTimes()}) =>
      _open(uri, times, {'t': 'join', 'code': code});

  static Future<RelayConnection> _open(Uri uri, RelayTimes times, Map<String, Object?> hello) async {
    final c = RelayConnection._(uri, times);
    try {
      await c._connect(hello);
      return c;
    } catch (e) {
      c._end();
      throw e is RelayException ? e : const RelayException('The online service cannot be reached.');
    }
  }

  /// Single subscription. A [String] or a [Uint8List] each.
  Stream<Object> get messages => _in.stream;

  /// Whether messages get through right now.
  bool get up => _leg.up;

  void send(Object message) {
    if (!_over) _leg.send(message);
  }

  /// Leaves for good.
  void close() {
    _socket?.send('{"t":"bye"}');
    _end();
  }

  Future<void> _connect(Map<String, Object?> hello) async {
    final connecting = RawSocket.connect(_uri);
    final RawSocket s;
    try {
      s = await connecting.timeout(_times.connect);
    } on TimeoutException {
      connecting.then((late) => late.close(), onError: (_) {}).ignore();
      rethrow;
    }
    if (_over) return s.close();
    final answer = Completer<Map<String, Object?>>();
    s.messages.listen(
      (m) {
        _heard.reset();
        if (m is Uint8List) {
          if (identical(s, _socket)) _onFrame(m);
          return;
        }
        final j = _json(m);
        if (j['t'] == 'ok' && !answer.isCompleted) {
          // at once: the frames behind this message count already
          _socket = s;
          _key = j['key'] is String ? j['key']! as String : _key;
          code ??= j['code'] as String?;
          _leg.attach(s.send, j['got'] is num ? (j['got']! as num).toInt() : 0);
          answer.complete(j);
        } else if (j['t'] == 'no' && !answer.isCompleted) {
          answer.completeError(RelayException('${j['why']}'));
        } else if (j['t'] == 'bye' && identical(s, _socket)) {
          _end();
        }
      },
      onError: (_) {},
      onDone: () {
        if (!answer.isCompleted) answer.completeError(StateError('closed'));
        _lost(s);
      },
    );
    s.send(jsonEncode(hello));
    try {
      await answer.future.timeout(_times.connect);
    } catch (_) {
      s.close();
      rethrow;
    }
  }

  void _onFrame(Uint8List frame) {
    // answering what comes in keeps the connection alive even in a browser
    // tab in the background, where timers hardly run
    if (_spoke.elapsedMilliseconds > 1000) {
      _spoke.reset();
      _leg.beat();
    }
    final m = _leg.receive(frame);
    if (m != null && !_in.isClosed) _in.add(m);
  }

  /// [s] is dead: come back with another one.
  Future<void> _lost(RawSocket? s) async {
    if (_over || s == null || !identical(s, _socket)) return;
    _socket = null;
    _leg.detach();
    s.close();
    final since = Stopwatch()..start();
    while (!_over && since.elapsed < _times.giveUp) {
      try {
        await _connect({'t': 'resume', 'key': _key, 'got': _leg.got});
        return;
      } on RelayException {
        break; // it no longer knows us
      } catch (_) {
        await Future<void>.delayed(_times.retry);
      }
    }
    _end();
  }

  void _end() {
    if (_over) return;
    _over = true;
    _watch.cancel();
    _leg.detach();
    _socket?.close();
    _socket = null;
    unawaited(_in.close());
  }
}

Map<String, Object?> _json(Object m) {
  try {
    final j = jsonDecode(m as String);
    return j is Map<String, Object?> ? j : const {};
  } catch (_) {
    return const {};
  }
}
