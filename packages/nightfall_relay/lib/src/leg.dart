// One leg of the way between two players: a player's connection to the relay.
//
// Sockets break (Cloudflare restarts a server, a phone changes from Wi-Fi to
// mobile), and a lockstep game cannot lose a single message. So both ends count
// the messages they got and keep those they sent until the other end confirms
// them. After a break the player comes back with a new socket, both say how far
// they got, and what is missing is sent again.
//
// Frames: [0][u32 messages received so far] | [1][bytes] | [2][utf-8 text]

import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

const int _ack = 0, _bytes = 1, _text = 2;

/// Confirm at least after this many messages.
const int _ackEvery = 32;

class Leg {
  final Queue<Uint8List> _pending = Queue(); // sent, not confirmed
  int _pendingBytes = 0;
  int _confirmed = 0; // messages the other end has for sure
  int _unackedIn = 0;
  void Function(Uint8List frame)? _out;

  /// Messages received so far.
  int got = 0;

  /// Bytes waiting for confirmation. Whoever lets this grow without end is
  /// gone or too slow to play.
  int get pendingBytes => _pendingBytes;

  bool get up => _out != null;

  void send(Object message) {
    final body = message is String ? utf8.encode(message) : message as Uint8List;
    final frame = Uint8List(body.length + 1)
      ..[0] = message is String ? _text : _bytes
      ..setAll(1, body);
    _pending.add(frame);
    _pendingBytes += frame.length;
    _out?.call(frame);
  }

  /// A socket is there, and the other end has [peerGot] messages.
  void attach(void Function(Uint8List frame) out, int peerGot) {
    _confirm(peerGot);
    _out = out;
    _pending.forEach(out);
  }

  void detach() => _out = null;

  /// Tells the other end how far we got: it may forget those messages, and it
  /// sees that we are alive.
  void beat() {
    _unackedIn = 0;
    _out?.call(
      (ByteData(5)
            ..setUint8(0, _ack)
            ..setUint32(1, got))
          .buffer
          .asUint8List(),
    );
  }

  /// The message in [frame]; null if it only confirms ours (or is garbage).
  Object? receive(Uint8List frame) {
    if (frame.isEmpty) return null;
    switch (frame[0]) {
      case _ack:
        if (frame.length == 5) _confirm(ByteData.sublistView(frame).getUint32(1));
        return null;
      case _bytes || _text:
        got++;
        if (++_unackedIn >= _ackEvery) beat();
        final body = Uint8List.sublistView(frame, 1);
        return frame[0] == _text ? utf8.decode(body, allowMalformed: true) : body;
    }
    return null;
  }

  void _confirm(int peerGot) {
    while (_confirmed < peerGot && _pending.isNotEmpty) {
      _pendingBytes -= _pending.removeFirst().length;
      _confirmed++;
    }
  }
}
