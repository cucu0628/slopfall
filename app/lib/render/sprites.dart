// Pre-rendered sprites and batches of them. Every draw call costs time on the
// page's only thread in a browser, so whatever comes in crowds (enemies, gems,
// glows, particles) goes to the canvas as one call per image.

import 'dart:typed_data';
import 'dart:ui';

import 'canvas2d.dart';

final _cache = <String, Image2D>{};

/// `rgba(r,g,b,a)` from a hex colour.
Color rgba(String hex, num a) => withAlpha(hex, a.toDouble());

Image2D _glowSprite(String color) {
  return _cache.putIfAbsent(color, () {
    // 128 px so large glows (torches, bosses) stay smooth when scaled up
    return offscreen(128, 128, (g) {
      final grad = g.createRadialGradient(64, 64, 0, 64, 64, 64);
      grad.addColorStop(0, rgba(color, 0.85));
      grad.addColorStop(0.3, rgba(color, 0.35));
      grad.addColorStop(1, rgba(color, 0));
      g.fillStyle = grad;
      g.fillRect(0, 0, 128, 128);
    });
  });
}

/// Draws an additive glow. Caller is expected to have set globalCompositeOperation = 'lighter'.
void glow(Ctx2D ctx, String color, num x, num y, num r, [num alpha = 1]) {
  ctx.globalAlpha = alpha;
  ctx.drawImage(_glowSprite(color), x - r, y - r, r * 2, r * 2);
}

/// Pieces of one image, collected and then drawn with a single call.
class SpriteBatch {
  final Image2D image;

  /// Every piece gets its own colour, multiplied onto a white image.
  final bool tinted;

  /// Whether [dispose] should release [image] (false when multiple batches share one atlas).
  final bool ownsImage;
  SpriteBatch(this.image, {this.tinted = false, this.ownsImage = true});

  int _n = 0;
  Float32List _at = Float32List(64 * 4), _from = Float32List(64 * 4);
  Int32List _colors = Int32List(64);
  final Paint _paint = Paint();

  bool get isEmpty => _n == 0;

  /// The [w]×[h] piece at [sx], [sy] of the image, centred on [x], [y] at
  /// [scale], turned to the direction ([cos], [sin]).
  void add(double sx, double sy, double w, double h, double x, double y, double scale, {int color = 0xffffffff, double cos = 1, double sin = 0}) {
    final i = _n * 4;
    if (i == _at.length) {
      _at = Float32List(i * 2)..setAll(0, _at);
      _from = Float32List(i * 2)..setAll(0, _from);
      _colors = Int32List(_n * 2)..setAll(0, _colors);
    }
    final c = _at[i] = scale * cos, s = _at[i + 1] = scale * sin;
    _at[i + 2] = x - (w * c - h * s) / 2;
    _at[i + 3] = y - (w * s + h * c) / 2;
    _from[i] = sx;
    _from[i + 1] = sy;
    _from[i + 2] = sx + w;
    _from[i + 3] = sy + h;
    if (tinted) _colors[_n] = color;
    _n++;
  }

  void flush(Canvas canvas, {BlendMode blend = BlendMode.srcOver, FilterQuality quality = FilterQuality.low}) {
    if (_n == 0) return;
    canvas.drawRawAtlas(
      image.image,
      Float32List.sublistView(_at, 0, _n * 4),
      Float32List.sublistView(_from, 0, _n * 4),
      tinted ? Int32List.sublistView(_colors, 0, _n) : null,
      tinted ? BlendMode.modulate : null,
      null,
      _paint
        ..blendMode = blend
        ..filterQuality = quality,
    );
    _n = 0;
  }

  void dispose() {
    if (ownsImage) image.dispose();
  }
}

/// Things that rarely change (frames, sockets, captions), kept as images. An
/// image is made again when its key changes, so the key has to name everything
/// that shows in it.
class Baked {
  final Map<String, (String, Image2D)> _images = {};

  /// Draws what [paint] draws within the given rectangle. [slot] is the place
  /// it is kept in; [dpr] device pixels per unit.
  void draw(Ctx2D ctx, String slot, String key, double x, double y, double w, double h, double dpr, void Function(Ctx2D g) paint) {
    // on whole pixels, or it would come out soft
    final left = (x * dpr).floorToDouble() / dpr, top = (y * dpr).floorToDouble() / dpr;
    final pw = (w * dpr).ceil() + 1, ph = (h * dpr).ceil() + 1;
    final full = '$key/$left/$top/$pw/$ph/$dpr';
    var kept = _images[slot];
    if (kept == null || kept.$1 != full) {
      kept?.$2.dispose();
      kept = _images[slot] = (full, offscreen(pw, ph, (g) {
        g.scale(dpr, dpr);
        g.translate(-left, -top);
        paint(g);
      }));
    }
    ctx.drawImage(kept.$2, left, top, pw / dpr, ph / dpr);
  }

  void clear() {
    for (final (_, image) in _images.values) {
      image.dispose();
    }
    _images.clear();
  }
}

/// [hex] with [alpha] as the number [SpriteBatch.add] takes.
int tinted(String hex, num alpha) => (cssColor(hex).toARGB32() & 0xffffff) | ((alpha * 255).round().clamp(0, 255) << 24);

/// The glows of one pass, together. Shines when flushed.
class GlowBatch {
  SpriteBatch? _batch;

  void add(String color, double x, double y, double r, double alpha) =>
      (_batch ??= SpriteBatch(_whiteGlow(), tinted: true)).add(0, 0, 128, 128, x, y, r / 64, color: tinted(color, alpha));

  static Image2D _whiteGlow() => offscreen(128, 128, (g) {
        final grad = g.createRadialGradient(64, 64, 0, 64, 64, 64)
          ..addColorStop(0, rgba('#ffffff', 0.85))
          ..addColorStop(0.3, rgba('#ffffff', 0.35))
          ..addColorStop(1, rgba('#ffffff', 0));
        g.fillStyle = grad;
        g.fillRect(0, 0, 128, 128);
      });

  void flush(Canvas canvas) => _batch?.flush(canvas, blend: BlendMode.plus, quality: FilterQuality.low);

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}

/// Plain coloured squares, together. Shine when flushed.
class SquareBatch {
  SpriteBatch? _batch;

  void add(int color, double x, double y, double size) {
    final b = _batch ??= SpriteBatch(
      offscreen(8, 8, (g) {
        g.fillStyle = '#ffffff';
        g.fillRect(0, 0, 8, 8);
      }),
      tinted: true,
    );
    b.add(2, 2, 4, 4, x, y, size / 4, color: color);
  }

  void flush(Canvas canvas, {BlendMode blend = BlendMode.plus}) => _batch?.flush(canvas, blend: blend, quality: FilterQuality.none);

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}

/// Outlined numbers (damage, healing, HUD counters), together: a busy fight
/// shows dozens of them, and as text they cost more than everything else in
/// the picture.
class NumberBatch {
  static const _plain = '0123456789+-';
  static const _chars = '0123456789+-/:. ';
  static const double _size = 14, _w = 18, _h = 24, _base = 18, _res = 3; // of a cell, in units at font size 14
  SpriteBatch? _batch;
  final List<double> _advance = [];

  /// Whether [text] is a plain floating number (damage, healing) that [add] can draw.
  static bool has(String text) {
    for (var i = 0; i < text.length; i++) {
      if (!_plain.contains(text[i])) return false;
    }
    return text.isNotEmpty;
  }

  // outlines in the upper row, the white inside in the lower one
  SpriteBatch _build() => SpriteBatch(
        offscreen((_chars.length * _w * _res).ceil(), (_h * 2 * _res).ceil(), (g) {
          g.scale(_res, _res);
          g.font = 'bold ${_size.round()}px system-ui, sans-serif';
          g.textAlign = 'center';
          g.lineJoin = 'round';
          g.lineWidth = 3;
          g.strokeStyle = g.fillStyle = '#ffffff';
          _advance.clear();
          for (var i = 0; i < _chars.length; i++) {
            final ch = _chars[i];
            _advance.add(ch == ' ' ? 5.0 : g.measureText(ch));
            if (ch == ' ') continue;
            g.strokeText(ch, (i + 0.5) * _w, _base);
            g.fillText(ch, (i + 0.5) * _w, _h + _base);
          }
        }),
        tinted: true,
      );

  void prepare() => _batch ??= _build();

  /// Draws [text] standing on baseline [y], aligned by [align] (`center`, `left`, `right`).
  void add(String text, double x, double y, double size, String color, double alpha, {String align = 'center'}) {
    final b = _batch ??= _build();
    final k = size / _size;
    var width = 0.0;
    for (var i = 0; i < text.length; i++) {
      final idx = _chars.indexOf(text[i]);
      if (idx >= 0) width += _advance[idx];
    }
    final startX = switch (align) {
      'left' => x,
      'right' => x - width * k,
      _ => x - width / 2 * k,
    };
    for (final (row, tint) in [(0, tinted('#000000', alpha * 0.7)), (1, tinted(color, alpha))]) {
      var at = startX;
      for (var i = 0; i < text.length; i++) {
        final c = _chars.indexOf(text[i]);
        if (c < 0) continue;
        if (_chars[c] != ' ') {
          b.add(c * _w * _res, row * _h * _res, _w * _res, _h * _res, at + _advance[c] / 2 * k, y - (_base - _h / 2) * k, k / _res, color: tint);
        }
        at += _advance[c] * k;
      }
    }
  }

  void flush(Canvas canvas) => _batch?.flush(canvas, quality: FilterQuality.low);

  void clear() {
    _batch?.dispose();
    _batch = null;
  }
}
