// The figures of the codex: enemies, heroes and weapons, drawn to fit a box
// and stand on its lower edge. Each is recorded once as an image (no pixels
// are read back), so a still page costs one textured quad per figure.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../render/canvas2d.dart';
import '../render/entities/enemies.dart';
import '../render/glyphs.dart';
import '../render/heroes/index.dart';

enum CodexKind { enemy, hero, weapon }

/// What each enemy's artwork covers around its centre in game units (left,
/// top, right, bottom), winter hat included. codex_test.dart checks these
/// against the artwork and prints the right numbers when it changed.
const Map<String, (double, double, double, double)> enemyBounds = {
  'bat': (-20, -13, 20, 12),
  'zombie': (-15, -24, 17, 24),
  'swarm': (-9, -6, 9, 8),
  'archer': (-13, -21, 14, 26),
  'slime': (-18, -25, 20, 21),
  'slimelet': (-10, -14, 11, 12),
  'charger': (-14, -12, 14, 24),
  'exploder': (-14, -28, 14, 16),
  'ghost': (-14, -23, 15, 16),
  'shaman': (-13, -27, 21, 18),
  'egg': (-12, -14, 12, 15),
  'skeleton': (-13, -21, 14, 15),
  'phylactery': (-17, -31, 19, 20),
  'eyelet': (-30, -26, 30, 19),
  'golem': (-85, -64, 86, 63),
  'slimeking': (-66, -77, 66, 49),
  'necrolord': (-54, -62, 50, 50),
  'broodmother': (-72, -60, 72, 89),
  'voideye': (-79, -54, 63, 81),
  'wyrm': (-199, -41, 54, 47),
  'goldfang': (-49, -46, 27, 35),
};

/// An enemy posed for its portrait.
Enemy portraitEnemy(String id, [int phase = 0]) {
  final def = enemyDefs[id]!;
  final e = Enemy(id: 1, type: id, x: 0, y: 0)
    ..hp = def.hp
    ..maxHp = def.hp
    ..radius = def.radius
    ..boss = def.boss
    ..phase = phase;
  if (id == 'wyrm') e.trail = [for (var i = 0; i < 9; i++) ...[-i * 22.0, math.sin(i * 0.8) * 16]];
  return e;
}

/// Draws [id] into [size], standing at the bottom centre.
void drawCodexFigure(Canvas canvas, CodexKind kind, String id, Size size, {bool winter = false, int phase = 0}) {
  canvas.save();
  switch (kind) {
    case CodexKind.enemy:
      final (l, t, r, b) = enemyBounds[id] ?? (-40.0, -40.0, 40.0, 40.0);
      // small enemies stay smaller, so sizes still read against each other
      final k = math.min(math.min(size.width / (r - l), size.height / (b - t)), size.shortestSide / 44);
      final line = (size.shortestSide * 0.017).clamp(1.1, 4.0);
      final rec = ui.PictureRecorder();
      final g = Ctx2D(Canvas(rec));
      drawEnemy(g, portraitEnemy(id, phase), 0, 0, 0.4, 0, 1, winter: winter);
      g.dispose();
      final art = rec.endRecording();
      canvas.translate(size.width / 2, size.height - line);
      canvas.scale(k * 0.94);
      canvas.translate(-(l + r) / 2, -b);
      // The same heavy outline the heroes have: the silhouette in ink, set
      // down around the figure like a stamp. Cheaper than a dilate filter.
      canvas.saveLayer(null, Paint()..colorFilter = const ColorFilter.mode(Color(0xff0b0910), BlendMode.srcIn));
      const steps = 12;
      for (var i = 0; i < steps; i++) {
        final a = i * math.pi * 2 / steps, o = line / k;
        canvas.save();
        canvas.translate(math.cos(a) * o, math.sin(a) * o);
        canvas.drawPicture(art);
        canvas.restore();
      }
      canvas.restore();
      canvas.drawPicture(art);
      art.dispose();
    case CodexKind.hero:
      final r = math.min(size.width / 3.5, size.height / 3.5);
      final g = Ctx2D(canvas);
      drawCharacterBody(g, id, size.width / 2 - r * 0.25, size.height - r * 1.2, r, 0.95, 0.2, 0.4);
      g.dispose();
    case CodexKind.weapon:
      final w = weaponDefs[id]!;
      final s = size.shortestSide * 0.78;
      final c = Offset(size.width / 2, size.height / 2);
      for (final outline in [true, false]) {
        final style = glyphStyle(s, cssColor(w.color));
        final tp = TextPainter(
          text: TextSpan(
            text: w.icon,
            style: outline
                ? TextStyle(
                    fontFamily: style.fontFamily,
                    fontFamilyFallback: style.fontFamilyFallback,
                    fontSize: s,
                    height: 1,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeJoin = StrokeJoin.round
                      ..strokeWidth = s * 0.09
                      ..color = const Color(0xff0b0910),
                  )
                : style,
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2) + glyphInkOffset(w.icon) * s);
        tp.dispose();
      }
  }
  canvas.restore();
}

/// A figure as a widget; owns its image.
class CodexFigure extends StatefulWidget {
  final CodexKind kind;
  final String id;
  final Size size;
  final bool winter;

  /// Which phase of a boss to show.
  final int phase;
  const CodexFigure(this.kind, this.id, {super.key, required this.size, this.winter = false, this.phase = 0});

  @override
  State<CodexFigure> createState() => _CodexFigureState();
}

class _CodexFigureState extends State<CodexFigure> {
  ui.Image? _image;
  double _dpr = 0;

  void _draw() {
    final w = widget;
    _image?.dispose();
    final rec = ui.PictureRecorder();
    drawCodexFigure(Canvas(rec)..scale(_dpr), w.kind, w.id, w.size, winter: w.winter, phase: w.phase);
    final pic = rec.endRecording();
    _image = pic.toImageSync((w.size.width * _dpr).ceil(), (w.size.height * _dpr).ceil());
    pic.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.5);
    if (dpr == _dpr) return;
    _dpr = dpr;
    _draw();
  }

  @override
  void didUpdateWidget(CodexFigure old) {
    super.didUpdateWidget(old);
    final w = widget;
    // heroes and weapons look the same in every season
    if (old.kind != w.kind || old.id != w.id || old.size != w.size || old.phase != w.phase || (old.winter != w.winter && w.kind == CodexKind.enemy)) _draw();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RawImage(image: _image, width: widget.size.width, height: widget.size.height, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
}
