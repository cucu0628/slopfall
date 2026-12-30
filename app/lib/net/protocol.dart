// What travels between the players. Lobby messages are small JSON objects
// with a type in `t`; the messages of a running game are packed bytes:
//
//   input   [1][number u16][command]                     guest -> host
//   tick    [2][n][n commands][n numbers u16][m][m slots that left]
//                                                        host -> guests
//   digest  [3][tick u32][digest u32]                    host -> guests
//   state   [4][tick u32][the state as JSON, squeezed]   host -> a guest that asked
//
// A slot is a player's index in the run. A guest numbers its commands; a tick
// tells for each slot the last one that has gone into the run.

import 'dart:convert';
import 'dart:typed_data';

import 'package:nightfall_sim/nightfall_sim.dart';

/// Bump when a message changes.
const int protocolVersion = 4;

/// Everyone must run the same rules: releases set it to the version of the
/// simulation (`--dart-define=BUILD=...`).
const String buildId = String.fromEnvironment('BUILD', defaultValue: 'dev');

const int kindInput = 1;
const int kindTick = 2;
const int kindDigest = 3;
const int kindState = 4;

const int _cmdBytes = 8;

/// Aim offsets travel in quarters of a unit.
const double _aimStep = 4;

int _pack(double v, double scale, int max) => v.isFinite ? (v * scale).round().clamp(-max, max) : 0;

void _writeCmd(ByteData b, int at, InputCmd c) {
  b
    ..setUint8(at, (c.ability ? 1 : 0) | (c.dash ? 2 : 0))
    ..setInt8(at + 1, _pack(c.mx, 127, 127))
    ..setInt8(at + 2, _pack(c.my, 127, 127))
    ..setInt16(at + 3, _pack(c.ax, _aimStep, 20000))
    ..setInt16(at + 5, _pack(c.ay, _aimStep, 20000))
    ..setInt8(at + 7, c.choose.clamp(-1, 127));
}

InputCmd _readCmd(ByteData b, int at) {
  final flags = b.getUint8(at);
  return InputCmd(
    mx: b.getInt8(at + 1) / 127,
    my: b.getInt8(at + 2) / 127,
    ax: b.getInt16(at + 3) / _aimStep,
    ay: b.getInt16(at + 5) / _aimStep,
    ability: flags & 1 != 0,
    dash: flags & 2 != 0,
    choose: b.getInt8(at + 7),
  );
}

/// What a command looks like after its trip. The host plays its own commands
/// in this form too: everyone must feed the simulation the same numbers.
InputCmd packed(InputCmd c) {
  final b = ByteData(_cmdBytes);
  _writeCmd(b, 0, c);
  return _readCmd(b, 0);
}

Uint8List encodeInput(int number, InputCmd c) {
  final b = ByteData(3 + _cmdBytes)
    ..setUint8(0, kindInput)
    ..setUint16(1, number);
  _writeCmd(b, 3, c);
  return b.buffer.asUint8List();
}

(int, InputCmd)? decodeInput(Uint8List m) {
  if (m.length != 3 + _cmdBytes || m[0] != kindInput) return null;
  final b = ByteData.sublistView(m);
  return (b.getUint16(1), _readCmd(b, 3));
}

Uint8List encodeTick(List<InputCmd> cmds, List<int> numbers, List<int> left) {
  final b = ByteData(3 + cmds.length * (_cmdBytes + 2) + left.length)
    ..setUint8(0, kindTick)
    ..setUint8(1, cmds.length);
  var at = 2;
  for (final c in cmds) {
    _writeCmd(b, at, c);
    at += _cmdBytes;
  }
  for (final n in numbers) {
    b.setUint16(at, n);
    at += 2;
  }
  b.setUint8(at++, left.length);
  for (final slot in left) {
    b.setUint8(at++, slot);
  }
  return b.buffer.asUint8List();
}

(List<InputCmd>, List<int>, List<int>)? decodeTick(Uint8List m) {
  if (m.length < 3 || m[0] != kindTick) return null;
  final n = m[1], numbers = 2 + n * _cmdBytes, end = numbers + n * 2;
  if (m.length <= end || m.length != end + 1 + m[end]) return null;
  final b = ByteData.sublistView(m);
  return ([for (var i = 0; i < n; i++) _readCmd(b, 2 + i * _cmdBytes)], [for (var i = 0; i < n; i++) b.getUint16(numbers + i * 2)], m.sublist(end + 1));
}

Uint8List encodeDigest(int tick, int digest) => (ByteData(9)
      ..setUint8(0, kindDigest)
      ..setUint32(1, tick)
      ..setUint32(5, digest))
    .buffer
    .asUint8List();

(int, int)? decodeDigest(Uint8List m) {
  if (m.length != 9 || m[0] != kindDigest) return null;
  final b = ByteData.sublistView(m);
  return (b.getUint32(1), b.getUint32(5));
}

Uint8List encodeState(int tick, Uint8List squeezed) {
  final m = Uint8List(5 + squeezed.length)..setRange(5, 5 + squeezed.length, squeezed);
  ByteData.sublistView(m)
    ..setUint8(0, kindState)
    ..setUint32(1, tick);
  return m;
}

(int, Uint8List)? decodeState(Uint8List m) {
  if (m.length < 6 || m[0] != kindState) return null;
  return (ByteData.sublistView(m).getUint32(1), Uint8List.sublistView(m, 5));
}

/// A lobby message, or null for anything else.
Map<String, Object?>? decodeJson(Object m) {
  if (m is! String) return null;
  try {
    final j = jsonDecode(m);
    return j is Map<String, Object?> && j['t'] is String ? j : null;
  } catch (_) {
    return null;
  }
}

const int maxNameLength = 14;

/// A name as others may see it: one short line, never empty.
String cleanName(Object? name) {
  final s = (name is String ? name : '').replaceAll(RegExp(r'[\x00-\x1f\x7f\u200b-\u200f\u2028-\u202e]'), ' ').trim();
  return s.isEmpty ? 'Player' : String.fromCharCodes(s.runes.take(maxNameLength)).trim();
}
