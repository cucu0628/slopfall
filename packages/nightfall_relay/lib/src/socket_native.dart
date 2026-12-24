import 'dart:io';
import 'dart:typed_data';

class RawSocket {
  final WebSocket _ws;
  bool _closed = false;
  RawSocket._(this._ws);

  static Future<RawSocket> connect(Uri uri) async {
    final client = HttpClient()
      ..userAgent = 'Nightfall'
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      return RawSocket._(await WebSocket.connect('$uri', compression: CompressionOptions.compressionOff, customClient: client));
    } finally {
      client.close();
    }
  }

  /// Single subscription; done when the socket is closed.
  late final Stream<Object> messages = _ws.map<Object>((m) => m is List<int> && m is! Uint8List ? Uint8List.fromList(m) : m as Object);

  void send(Object message) {
    if (!_closed && _ws.readyState == WebSocket.open) _ws.add(message);
  }

  void close() {
    _closed = true;
    _ws.close().ignore();
  }
}
