import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

class RawSocket {
  final web.WebSocket _ws;
  final StreamController<Object> _in = StreamController();
  final Completer<void> _opened = Completer();

  RawSocket._(this._ws) {
    _ws.binaryType = 'arraybuffer';
    _ws.onopen = ((web.Event _) {
      if (!_opened.isCompleted) _opened.complete();
    }).toJS;
    _ws.onmessage = ((web.MessageEvent e) {
      final d = e.data;
      if (_in.isClosed || d == null) return;
      _in.add(d.isA<JSString>() ? (d as JSString).toDart : (d as JSArrayBuffer).toDart.asUint8List());
    }).toJS;
    // a failed connection closes as well
    _ws.onclose = ((web.Event _) {
      if (!_opened.isCompleted) _opened.completeError(StateError('no connection'));
      if (!_in.isClosed) unawaited(_in.close());
    }).toJS;
  }

  static Future<RawSocket> connect(Uri uri) async {
    final s = RawSocket._(web.WebSocket('$uri'));
    await s._opened.future;
    return s;
  }

  Stream<Object> get messages => _in.stream;

  void send(Object message) {
    if (_ws.readyState != web.WebSocket.OPEN) return;
    message is String ? _ws.send(message.toJS) : _ws.send((message as Uint8List).toJS);
  }

  void close() => _ws.close();
}
