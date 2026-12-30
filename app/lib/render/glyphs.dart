// Weapon / perk symbols centred on their ink. The symbol fonts place glyphs
// at different heights inside the text line (♨ sits high, ◎ low), so centring
// the line box is not enough: each glyph is drawn once offscreen, its visible
// bounds measured, and the correction cached.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import 'canvas2d.dart' show iconFallback, uiFont;

const double _ref = 100; // measuring size
final Map<String, Offset> _offsets = {}; // ink centre correction, in font sizes

/// How far to move [glyph] (in font sizes) so its ink is centred on its line box.
Offset glyphInkOffset(String glyph) => _offsets[glyph] ?? Offset.zero;

TextStyle glyphStyle(double size, Color color) =>
    TextStyle(fontFamily: uiFont, fontFamilyFallback: iconFallback, fontSize: size, color: color, height: 1);

/// Measures every uncached glyph in one offscreen atlas so startup only does a
/// single GPU readback instead of one per symbol.
Future<void> _measureAll(List<String> glyphs) async {
  const cell = _ref ~/ 1 * 2;
  const cols = 8;
  final rows = (glyphs.length + cols - 1) ~/ cols;
  final atlasW = cols * cell, atlasH = rows * cell;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  final style = glyphStyle(_ref, const Color(0xffffffff));
  for (var i = 0; i < glyphs.length; i++) {
    final tp = TextPainter(text: TextSpan(text: glyphs[i], style: style), textDirection: TextDirection.ltr)..layout();
    final ox = (i % cols) * cell.toDouble(), oy = (i ~/ cols) * cell.toDouble();
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(ox, oy, cell.toDouble(), cell.toDouble()));
    tp.paint(canvas, Offset(ox + (cell - tp.width) / 2, oy + (cell - tp.height) / 2));
    canvas.restore();
    tp.dispose();
  }
  final img = await rec.endRecording().toImage(atlasW, atlasH);
  final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  if (byteData == null) {
    for (final g in glyphs) {
      _offsets[g] = Offset.zero;
    }
    return;
  }
  final data = byteData.buffer.asUint8List();
  for (var i = 0; i < glyphs.length; i++) {
    final bx = (i % cols) * cell, by = (i ~/ cols) * cell;
    var x0 = cell, y0 = cell, x1 = -1, y1 = -1;
    for (var y = 0; y < cell; y++) {
      final rowOff = (by + y) * atlasW + bx;
      for (var x = 0; x < cell; x++) {
        if (data[(rowOff + x) * 4 + 3] < 40) continue;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
    }
    if (x1 < 0) {
      _offsets[glyphs[i]] = Offset.zero;
    } else {
      final ink = Offset((x0 + x1 + 1) / 2, (y0 + y1 + 1) / 2);
      _offsets[glyphs[i]] = (const Offset(cell / 2, cell / 2) - ink) / _ref;
    }
  }
}

/// Measures every symbol the UI shows (call once at startup; safe to repeat).
Future<void> warmUpIconGlyphs() async {
  final todo = [
    for (final g in {
      for (final d in weaponDefs.values) d.icon,
      for (final d in perkDefs.values) d.icon,
      for (final d in bonusDefs.values) d.icon,
      '★', '✚', '🔒',
    })
      if (!_offsets.containsKey(g)) g,
  ];
  if (todo.isEmpty) return;
  try {
    await _measureAll(todo);
  } catch (_) {
    for (final g in todo) {
      _offsets[g] = Offset.zero;
    }
  }
}

final Map<(String, double, int), TextPainter> _painters = {};

/// Paints [glyph] with its ink centred on [center] (HUD slots).
void paintGlyph(Canvas canvas, String glyph, Offset center, double size, Color color) {
  final key = (glyph, size, color.toARGB32());
  if (_painters.length > 400) {
    for (final old in _painters.values) {
      old.dispose();
    }
    _painters.clear();
  }
  final tp = _painters[key] ??= TextPainter(
    text: TextSpan(text: glyph, style: glyphStyle(size, color)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2) + glyphInkOffset(glyph) * size);
}
