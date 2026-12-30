import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

FutureOr<Uint8List> squeeze(String text) => _through(utf8.encode(text), web.CompressionStream('deflate') as web.ReadableWritablePair);

FutureOr<String> unsqueeze(Uint8List bytes) async => utf8.decode(await _through(bytes, web.DecompressionStream('deflate') as web.ReadableWritablePair));

Future<Uint8List> _through(Uint8List bytes, web.ReadableWritablePair by) async {
  final out = web.Blob([bytes.toJS].toJS).stream().pipeThrough(by);
  return (await web.Response(out).arrayBuffer().toDart).toDart.asUint8List();
}
