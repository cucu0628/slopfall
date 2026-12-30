import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

FutureOr<Uint8List> squeeze(String text) => Uint8List.fromList(ZLibEncoder(level: 1).convert(utf8.encode(text)));

FutureOr<String> unsqueeze(Uint8List bytes) => utf8.decode(ZLibDecoder().convert(bytes));
