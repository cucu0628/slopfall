// The title screen's scene: the heroes keep a fire alive in a ruined chapel
// while the night watches them from between the trees. Inked like the hero
// figures: flat colour, hard shadows, heavy outlines.
//
// The scene stands behind every screen outside a run. The ruin and the wood
// are thousands of strokes, so they are drawn once into an image. Fire,
// heroes and eyes sit in their own layer, redrawn 15 times a second like
// drawn animation. Snow falls in a third one on every frame: slow, steady
// movement shows every skipped step. All of it holds still with simple or
// reduced motion, on phones, and while [Vigil.paused].

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../render/canvas2d.dart';
import '../render/heroes/index.dart';
import '../render/sprites.dart';
import 'theme.dart';

class Vigil extends StatefulWidget {
  final bool winter;

  /// Behind the reading screens the picture holds still.
  final bool paused;
  const Vigil({super.key, required this.winter, this.paused = false});

  @override
  State<Vigil> createState() => _VigilState();
}

class _VigilState extends State<Vigil> with SingleTickerProviderStateMixin {
  static const _fps = 15;

  /// Seconds, in steps for the drawn layer and smooth for the snow.
  final _drawn = ValueNotifier<double>(0.4), _smooth = ValueNotifier<double>(0.4);
  final _ruin = _RuinCache();
  double _base = 0.4; // where the clock stood when the ticker last started
  Timer? _step; // 15 fps timer when no smooth snow is falling
  late final Ticker _ticker = createTicker((d) {
    final t = _base + d.inMicroseconds / 1e6;
    _smooth.value = t;
    _drawn.value = (t * _fps).floorToDouble() / _fps;
  });

  void _sync() {
    final run = !widget.paused && !Nf.still(context) && !Nf.simple(context) && !Nf.lite;
    final smooth = run && widget.winter;
    if (smooth) {
      _step?.cancel();
      _step = null;
      if (!_ticker.isActive) _ticker.start();
    } else {
      if (_ticker.isActive) {
        _ticker.stop();
        _base = _drawn.value;
      }
      if (run) {
        _step ??= Timer.periodic(const Duration(microseconds: 1000000 ~/ _fps), (_) {
          _base += 1 / _fps;
          _drawn.value = _base;
        });
      } else {
        _step?.cancel();
        _step = null;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Vigil old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _step?.cancel();
    _ticker.dispose();
    _drawn.dispose();
    _smooth.dispose();
    _ruin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(painter: _Ruin(widget.winter, _ruin, MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0))),
      ),
      RepaintBoundary(child: CustomPaint(painter: _Watch(_drawn))),
      if (widget.winter) RepaintBoundary(child: CustomPaint(painter: _Snow(_smooth))),
    ],
  );
}

/// The ruin as an image, for one window size and season.
class _RuinCache {
  ui.Image? _image;
  (Size, bool, double)? _key;

  ui.Image of(Size size, bool winter, double dpr) {
    final key = (size, winter, dpr);
    if (_key == key) return _image!;
    _image?.dispose();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(dpr);
    final g = Ctx2D(canvas);
    final s = _Stage(size);
    g.scale(s.unit, s.unit);
    g.lineJoin = 'round';
    _RuinPainter(g, s, winter).draw();
    g.dispose();
    final pic = rec.endRecording();
    _key = key;
    _image = pic.toImageSync((size.width * dpr).ceil(), (size.height * dpr).ceil());
    pic.dispose();
    return _image!;
  }

  void dispose() => _image?.dispose();
}

const _ink = '#0b0910';

/// Where things stand. The canvas is always 720 units high and [w] wide; the
/// scene itself is drawn around the foot of the fire at ([x], [y]).
class _Stage {
  final double unit, w, x, y, k;
  const _Stage._(this.unit, this.w, this.x, this.y, this.k);

  factory _Stage(Size size) {
    final unit = size.height / 720, w = size.width / unit;
    // tall windows: the fire burns under the menu instead of beside it
    if (w < 780) return _Stage._(unit, w, w / 2, 592, (w / 780).clamp(0.5, 0.8));
    return _Stage._(unit, w, w * (w > 1400 ? 0.7 : 0.68), 566, (w * 0.62 / 880).clamp(0.55, 1.12));
  }

  void enter(Ctx2D g) {
    g.translate(x, y);
    g.scale(k, k);
  }
}

double _hash(int n) {
  final v = math.sin(n * 12.9898) * 43758.5453;
  return v - v.floorToDouble();
}

// --------------------------------------------------------------- the ruin

class _Ruin extends CustomPainter {
  final bool winter;
  final _RuinCache cache;
  final double dpr;
  const _Ruin(this.winter, this.cache, this.dpr);

  @override
  bool shouldRepaint(_Ruin old) => old.winter != winter || old.dpr != dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final img = cache.of(size, winter, dpr);
    canvas.drawImageRect(
      img,
      Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
      Offset.zero & Size(img.width / dpr, img.height / dpr),
      Paint()..filterQuality = FilterQuality.low,
    );
  }
}

class _RuinPainter {
  final Ctx2D g;
  final _Stage s;
  final bool winter;
  final _rng = math.Random(41);
  _RuinPainter(this.g, this.s, this.winter);

  double rand(double a, double b) => a + _rng.nextDouble() * (b - a);

  void draw() {
    final w = s.w;
    g.fillStyle = g.createLinearGradient(0, 0, 0, s.y)
      ..addColorStop(0, winter ? '#0d1424' : '#0b0a16')
      ..addColorStop(0.55, winter ? '#1d2f49' : '#1b1a33')
      ..addColorStop(1, winter ? '#3b587a' : '#3a3557');
    g.fillRect(0, 0, w, 720);
    for (var i = 0; i < 130; i++) {
      final d = rand(0.8, 2.2);
      g.fillStyle = withAlpha('#e8dfd0', rand(0.08, 0.6));
      g.fillRect(rand(0, w), rand(0, 330), d, d);
    }
    _wood(winter ? '#243a56' : '#25223f', s.y - 6, 30, 0.7);
    _wood(winter ? '#15243a' : '#171529', s.y + 6, 44, 1);
    g.save();
    s.enter(g);
    _chapel();
    g.restore();
    _ground();
    g.save();
    s.enter(g);
    _yard();
    g.restore();
    _frame();
    // the foot of the page is left dark for the small print
    g.fillStyle = g.createLinearGradient(0, 600, 0, 720)
      ..addColorStop(0, withAlpha('#08070d', 0))
      ..addColorStop(0.75, withAlpha('#08070d', 0.92))
      ..addColorStop(1, '#08070d');
    g.fillRect(0, 600, w, 120);
  }

  /// A tapering, crooked limb that forks [depth] times.
  void _limb(double x, double y, double len, double a, double th, int depth) {
    final bend = rand(-0.22, 0.22);
    final mx = x + math.cos(a) * len * 0.55, my = y + math.sin(a) * len * 0.55;
    final ex = mx + math.cos(a + bend) * len * 0.5, ey = my + math.sin(a + bend) * len * 0.5;
    final nx = -math.sin(a) * th, ny = math.cos(a) * th;
    g.beginPath();
    g.moveTo(x + nx, y + ny);
    g.lineTo(mx + nx * 0.72, my + ny * 0.72);
    g.lineTo(ex + nx * 0.4, ey + ny * 0.4);
    g.lineTo(ex - nx * 0.4, ey - ny * 0.4);
    g.lineTo(mx - nx * 0.72, my - ny * 0.72);
    g.lineTo(x - nx, y - ny);
    g.closePath();
    g.fill();
    if (depth == 0) return;
    for (final side in [-1.0, 1.0]) {
      _limb(ex, ey, len * rand(0.55, 0.85), a + bend + side * rand(0.22, 0.75), th * 0.46, depth - 1);
    }
    if (depth > 1) _limb(mx, my, len * rand(0.35, 0.6), a + (bend > 0 ? -1 : 1) * rand(0.6, 1), th * 0.34, depth - 2);
  }

  void _wood(String color, double base, double gap, double k) {
    g.fillStyle = color;
    for (var x = rand(-20, 10); x < s.w + 20; x += rand(gap * 0.5, gap * 1.6)) {
      final th = rand(3, 9) * k, len = rand(120, 230) * k;
      _limb(x, base + 14, len, -math.pi / 2 + rand(-0.09, 0.09), th, 3);
      // roots
      g.beginPath();
      g.moveTo(x - th * 2.6, base + 16);
      g.quadraticCurveTo(x - th * 0.8, base + 4, x - th * 0.7, base - 26);
      g.lineTo(x + th * 0.7, base - 26);
      g.quadraticCurveTo(x + th * 0.8, base + 4, x + th * 2.6, base + 16);
      g.fill();
    }
  }

  /// A pointed arch [hw] to each side of [x], standing on [base].
  void _arch(double x, double hw, double base, double spring, double apex) {
    g.moveTo(x - hw, base);
    g.lineTo(x - hw, spring);
    g.quadraticCurveTo(x - hw * 0.94, (spring + apex) / 2 - hw * 0.18, x, apex);
    g.quadraticCurveTo(x + hw * 0.94, (spring + apex) / 2 - hw * 0.18, x + hw, spring);
    g.lineTo(x + hw, base);
    g.closePath();
  }

  static const _windows = [(0.0, 92.0, -300.0, -462.0), (-196.0, 40.0, -218.0, -296.0), (196.0, 40.0, -218.0, -296.0)];

  void _wallPath() {
    // the gable has fallen in on the right
    const top = [
      (-318, 0), (-312, -120), (-322, -128), (-314, -236), (-296, -250), (-300, -300), (-272, -306), (-266, -344), (-236, -340), //
      (-226, -384), (-190, -392), (-180, -440), (-146, -446), (-140, -492), (-104, -500), (-96, -538), (-54, -548), (-40, -574), (-8, -566), //
      (6, -540), (36, -544), (48, -508), (92, -512), (104, -470), (132, -474), (136, -420), (122, -398), (150, -380), (158, -342), (196, -350), //
      (212, -318), (246, -322), (254, -262), (282, -254), (278, -196), (304, -184), (300, -110), (322, -98), (318, 0),
    ];
    g.beginPath();
    for (final (i, (x, y)) in top.indexed) {
      i == 0 ? g.moveTo(x, y) : g.lineTo(x, y);
    }
    g.closePath();
  }

  void _chapel() {
    final stone = winter ? '#3a4a66' : '#38334f';
    final edge = winter ? '#5d7598' : '#575070';
    // buttresses
    for (final side in [-1.0, 1.0]) {
      g.beginPath();
      for (final (i, (x, y)) in [(300, 0), (300, -210), (322, -232), (344, -196), (344, -116), (372, -86), (372, 0)].indexed) {
        i == 0 ? g.moveTo(x * side, y) : g.lineTo(x * side, y);
      }
      g.closePath();
      g.fillStyle = winter ? '#2c3a54' : '#2a263f';
      g.fill();
      g.strokeStyle = _ink;
      g.lineWidth = 5;
      g.stroke();
    }
    _wallPath();
    g.fillStyle = stone;
    g.fill();
    g.save();
    g.clip();
    // courses of stone: some joints, a few blocks lighter or darker
    for (var row = 0; row < 25; row++) {
      final y = -row * 24.0;
      for (var x = -330 + (row.isOdd ? 26.0 : 0.0); x < 330; x += 52) {
        final r = _rng.nextDouble();
        if (r > 0.45) {
          g.fillStyle = r > 0.76 ? withAlpha(edge, 0.3) : withAlpha(_ink, 0.2);
          g.fillRect(x + 1, y - 23, 50, 22);
        }
        g.strokeStyle = withAlpha(_ink, 0.62);
        g.lineWidth = 2;
        g.beginPath();
        if (_rng.nextDouble() > 0.3) {
          g.moveTo(x + rand(0, 8), y);
          g.lineTo(x + rand(40, 52), y + rand(-1, 1));
        }
        if (_rng.nextDouble() > 0.35) {
          g.moveTo(x, y - rand(0, 5));
          g.lineTo(x + rand(-1, 1), y - rand(17, 24));
        }
        g.stroke();
      }
    }
    // the fire's light climbs the wall in hard steps, like everything here
    for (final (r, a) in [(520.0, 0.1), (390.0, 0.13), (270.0, 0.17)]) {
      g.fillStyle = withAlpha('#ff7a2e', a);
      g.beginPath();
      g.ellipse(0, -10, r * 0.86, r, 0, 0, math.pi * 2);
      g.fill();
    }
    g.restore();
    _wallPath();
    g.strokeStyle = _ink;
    g.lineWidth = 6;
    g.stroke();
    for (final (x, hw, spring, apex) in _windows) {
      _window(x, hw, spring, apex, edge);
    }
    if (winter) {
      g.fillStyle = '#dcebf8';
      for (final (x, y, sw) in [(-24.0, -572.0, 20.0), (-76.0, -545.0, 24.0), (-124.0, -497.0, 20.0), (20.0, -543.0, 18.0), (72.0, -511.0, 24.0), (-206.0, -389.0, 20.0), (-252.0, -343.0, 18.0), (230.0, -321.0, 20.0), (176.0, -347.0, 20.0)]) {
        g.beginPath();
        g.ellipse(x, y, sw, 8, 0, 0, math.pi * 2);
        g.strokeStyle = _ink;
        g.lineWidth = 7;
        g.stroke();
        g.fill();
      }
    }
  }

  void _window(double x, double hw, double spring, double apex, String edge) {
    const sill = -96.0;
    final big = hw > 60;
    // dressed stone around the opening
    g.beginPath();
    _arch(x, hw + (big ? 17 : 10), sill + 8, spring, apex - (big ? 24 : 15));
    g.fillStyle = edge;
    g.fill();
    g.strokeStyle = _ink;
    g.lineWidth = 4;
    g.stroke();
    g.beginPath();
    _arch(x, hw, sill, spring, apex);
    g.save();
    g.clip();
    g.fillStyle = g.createLinearGradient(0, apex, 0, sill)
      ..addColorStop(0, winter ? '#4d7299' : '#46497a')
      ..addColorStop(1, winter ? '#a9c9e2' : '#8b7fa6');
    g.fillRect(x - hw, apex, hw * 2, sill - apex);
    if (big) {
      // a thin, old moon
      g.fillStyle = withAlpha('#f4ead0', 0.12);
      g.beginPath();
      g.arc(18, -352, 62, 0, math.pi * 2);
      g.fill();
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: const Offset(18, -352), radius: 36)),
        Path()..addOval(Rect.fromCircle(center: const Offset(3, -361), radius: 32)),
      );
      g.canvas.drawPath(moon, Paint()..color = const Color(0xfff6ecd2));
    }
    // the wood goes on behind the chapel
    g.fillStyle = winter ? '#2b4462' : '#332d52';
    for (var i = 0; i < (big ? 6 : 3); i++) {
      _limb(x + rand(-hw, hw), sill + 8, rand(40, big ? 90 : 60), -math.pi / 2 + rand(-0.15, 0.15), rand(2, 4), 3);
    }
    g.restore();
    // tracery, half of it knocked out
    g.strokeStyle = _ink;
    g.lineWidth = big ? 8 : 5;
    g.beginPath();
    if (big) {
      g.moveTo(x - 31, sill);
      g.lineTo(x - 31, spring + 16);
      g.quadraticCurveTo(x - 29, spring - 34, x, spring - 66);
      g.moveTo(x - 31, spring + 16);
      g.quadraticCurveTo(x - 34, spring - 22, x - hw * 0.68, spring - 52);
      g.moveTo(x + 31, sill);
      g.lineTo(x + 31, sill - 74);
      g.lineTo(x + 25, sill - 86);
      g.moveTo(x - hw, -222);
      g.lineTo(x - 6, -222);
      g.moveTo(x + hw, -222);
      g.lineTo(x + hw - 22, -226);
    } else {
      g.moveTo(x, sill);
      g.lineTo(x, x < 0 ? apex + 20 : sill - 60);
      g.moveTo(x - hw, spring + 40);
      g.lineTo(x < 0 ? x + hw : x - 12, spring + 40);
    }
    g.stroke();
    g.beginPath();
    _arch(x, hw, sill, spring, apex);
    g.lineWidth = big ? 6 : 4;
    g.stroke();
    // sill
    g.beginPath();
    g.rect(x - hw - 20, sill, hw * 2 + 40, 14);
    g.fillStyle = winter ? '#dcebf8' : edge;
    g.fill();
    g.lineWidth = 4;
    g.stroke();
  }

  double _groundY(double x) => s.y - 14 + 7 * math.sin(x * 0.013 + 1) + 3 * math.sin(x * 0.047);

  void _ground() {
    g.beginPath();
    g.moveTo(-10, 730);
    for (var x = -10.0; x <= s.w + 12; x += 9) {
      g.lineTo(x, _groundY(x) - rand(0, 4));
    }
    g.lineTo(s.w + 10, 730);
    g.closePath();
    g.fillStyle = winter ? '#51698a' : '#1d1a2b';
    g.fill();
    g.strokeStyle = _ink;
    g.lineWidth = 5;
    g.stroke();
    g.save();
    g.clip();
    s.enter(g);
    // pools of firelight, stepped like the wall
    for (final (r, c) in [
      (500.0, winter ? '#5a5f7c' : '#2a2033'),
      (400.0, winter ? '#7a6470' : '#3d2834'),
      (285.0, winter ? '#a97357' : '#5a3430'),
      (165.0, winter ? '#dd9456' : '#8a4a2c'),
    ]) {
      g.fillStyle = c;
      g.beginPath();
      g.ellipse(0, 20, r, r * 0.21, 0, 0, math.pi * 2);
      g.fill();
    }
    // what is left of the floor
    g.strokeStyle = withAlpha(_ink, 0.55);
    g.lineWidth = 2.5;
    for (var i = 0; i < 26; i++) {
      final x = rand(-430, 430), y = rand(4, 84), l = rand(16, 40), sk = x * 0.12;
      g.beginPath();
      g.moveTo(x, y);
      g.lineTo(x + l, y + rand(-1, 1));
      g.lineTo(x + l + sk * 0.12, y + rand(6, 10));
      g.stroke();
    }
    g.restore();
  }

  void _yard() {
    void stone(double x, double y, double h, double tilt, bool cross) {
      g.save();
      g.translate(x, y);
      g.rotate(tilt);
      final k = h / 100;
      g.scale(k * (x > 0 ? -1 : 1), k);
      g.beginPath();
      if (cross) {
        for (final (i, (px, py)) in [(-9, 0), (-10, -58), (-34, -60), (-33, -78), (-9, -77), (-8, -104), (9, -103), (9, -76), (30, -74), (31, -57), (10, -57), (11, 0)].indexed) {
          i == 0 ? g.moveTo(px, py) : g.lineTo(px, py);
        }
      } else {
        g.moveTo(-32, 0);
        g.lineTo(-33, -62);
        g.quadraticCurveTo(-30, -100, 2, -102);
        g.quadraticCurveTo(22, -100, 26, -80);
        g.lineTo(17, -70);
        g.lineTo(32, -60);
        g.lineTo(33, 0);
      }
      g.closePath();
      g.fillStyle = winter ? '#43536f' : '#3b3550';
      g.fill();
      g.save();
      g.clip();
      // the side towards the fire
      g.fillStyle = withAlpha('#ff8a42', 0.42);
      g.fillRect(cross ? 3 : 18, -110, 40, 112);
      if (winter) {
        g.fillStyle = '#dcebf8';
        g.fillRect(-40, cross ? -80 : -108, 80, cross ? 7 : 18);
      }
      g.restore();
      g.strokeStyle = _ink;
      g.lineWidth = 5 / k;
      g.stroke();
      if (!cross) {
        g.lineWidth = 3 / k;
        g.beginPath();
        g.moveTo(-16, -66);
        g.lineTo(8, -67);
        g.moveTo(-15, -50);
        g.lineTo(2, -50);
        g.stroke();
      }
      g.restore();
    }

    stone(-392, 4, 78, -0.12, true);
    stone(-452, 26, 66, 0.09, false);
    stone(420, -2, 92, 0.1, true);
    stone(492, 24, 62, -0.1, false);
    stone(372, -8, 50, 0.16, false);
    // rubble fallen from the gable
    for (final (x, y, r) in [(-330.0, 2.0, 17.0), (-298.0, 10.0, 10.0), (322.0, 0.0, 19.0), (290.0, 6.0, 11.0), (346.0, 10.0, 9.0)]) {
      g.beginPath();
      g.moveTo(x - r, y);
      g.lineTo(x - r * 0.8, y - r * 0.9);
      g.lineTo(x + r * 0.2, y - r * 1.2);
      g.lineTo(x + r, y - r * 0.5);
      g.lineTo(x + r * 0.9, y + 2);
      g.closePath();
      g.fillStyle = winter ? '#8ea6c4' : '#4c4260';
      g.fill();
      g.strokeStyle = _ink;
      g.lineWidth = 4;
      g.stroke();
    }
  }

  /// The nearest trees, black against everything, close the picture in.
  void _frame() {
    g.fillStyle = _ink;
    final k = s.w < 780 ? 0.5 : 1.0;
    void trunk(double x, double dir) {
      g.beginPath();
      g.moveTo(x - dir * 60 * k, 730);
      g.lineTo(x + dir * 74 * k, 730);
      g.quadraticCurveTo(x + dir * 30 * k, 640, x + dir * 24 * k, 480);
      g.quadraticCurveTo(x + dir * 40 * k, 260, x + dir * 8 * k, -10);
      g.lineTo(x - dir * 60 * k, -10);
      g.closePath();
      g.fill();
    }

    trunk(s.w + 6, -1);
    _limb(s.w - 16 * k, 250, 118 * k, math.pi + 0.5, 12 * k, 4);
    _limb(s.w - 20 * k, 120, 150 * k, math.pi - 0.1, 14 * k, 4);
    _limb(s.w - 26 * k, 420, 62 * k, math.pi + 0.7, 7 * k, 3);
    if (s.w >= 780) {
      _limb(-10, -6, 170, 0.32, 13, 4);
      _limb(s.w * 0.4, -14, 90, 0.75, 7, 3);
    }
  }
}

// -------------------------------------------------------------- the watch

/// One hero's place: x and y from the fire, who faces it from which side.
typedef _Post = ({String id, double x, double y, double r});

class _Watch extends CustomPainter {
  final ValueNotifier<double> t;
  _Watch(this.t) : super(repaint: t);

  @override
  bool shouldRepaint(_Watch old) => old.t != t;

  static const List<_Post> _behind = [
    (id: 'necro', x: -226, y: -38, r: 38),
    (id: 'mage', x: -112, y: -48, r: 39),
    (id: 'berserker', x: 116, y: -48, r: 41),
    (id: 'engineer', x: 232, y: -36, r: 38),
  ];
  // the snowman keeps well away from the fire
  static const List<_Post> _front = [
    (id: 'priest', x: -330, y: 14, r: 40),
    (id: 'knight', x: -196, y: 24, r: 43),
    (id: 'ranger', x: 176, y: 26, r: 41),
    (id: 'snowman', x: 346, y: 26, r: 39),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final time = t.value;
    final g = Ctx2D(canvas);
    final s = _Stage(size);
    canvas.clipRect(Offset.zero & size);
    g.scale(s.unit, s.unit);
    _eyes(g, s, time);
    g.save();
    s.enter(g);
    final flick = 1 + 0.05 * math.sin(time * 9.1) + 0.04 * math.sin(time * 14.3 + 1);
    g.save();
    g.globalCompositeOperation = 'lighter';
    glow(g, '#ff7a2c', 0, -50, 400 * flick, 0.34);
    g.restore();
    _group(g, _behind, time);
    _fire(g, time);
    _group(g, _front, time);
    g.save();
    g.globalCompositeOperation = 'lighter';
    glow(g, '#ff8a3a', 0, -54, 150 * flick, 0.5);
    g.restore();
    _sparks(g, time);
    g.restore();
    g.dispose();
  }

  void _group(Ctx2D g, List<_Post> posts, double time) {
    for (final p in posts) {
      // shadows run away from the fire
      g.fillStyle = withAlpha(_ink, 0.55);
      g.beginPath();
      g.ellipse(p.x + p.x.sign * p.r * 0.7, p.y + p.r * 1.02, p.r * 1.55, p.r * 0.26, 0, 0, math.pi * 2);
      g.fill();
    }
    g.canvas.saveLayer(const Rect.fromLTRB(-420, -230, 480, 110), Paint());
    for (final (i, p) in posts.indexed) {
      drawCharacterBody(g, p.id, p.x, p.y, p.r, -p.x.sign * 0.95, 0.12, time * 0.6 + i * 1.7);
    }
    // warm where the fire reaches, night-blue where it doesn't
    g.canvas.drawRect(
      const Rect.fromLTRB(-420, -230, 480, 110),
      Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = ui.Gradient.radial(
          const Offset(0, -30),
          440,
          const [Color(0x55ff8a35), Color(0x1fff7a2c), Color(0x2e140f28), Color(0x700f0c22)],
          const [0.12, 0.42, 0.62, 1],
        ),
    );
    g.canvas.restore();
  }

  void _fire(Ctx2D g, double time) {
    // hearth stones, logs
    g.lineJoin = 'round';
    g.strokeStyle = _ink;
    for (var i = 0; i < 9; i++) {
      final a = math.pi + i * math.pi / 8;
      _stone(g, math.cos(a) * 62, 14 + math.sin(a) * 15, 12 + _hash(i) * 4);
    }
    for (final (a, c) in [(0.36, '#5b3a26'), (-0.4, '#6d472d'), (0.04, '#4a2e20')]) {
      g.save();
      g.translate(0, 8);
      g.rotate(a);
      g.beginPath();
      g.roundRect(-50, -8, 100, 16, 5);
      g.fillStyle = c;
      g.fill();
      g.lineWidth = 5;
      g.strokeStyle = _ink;
      g.stroke();
      g.restore();
    }
    // three sheets of flame, cut like paper
    _flames(g, time, 50, 124, 0, '#d8401a', outline: '#3a0d0a');
    _flames(g, time * 1.1 + 4, 36, 88, 3, '#ff8a2a');
    _flames(g, time * 1.2 + 9, 21, 52, 6, '#ffe2a0');
    for (var i = 0; i < 7; i++) {
      final a = 0.1 + i * (math.pi - 0.2) / 6;
      _stone(g, math.cos(a) * 64, 17 + math.sin(a) * 15, 12 + _hash(i + 20) * 5);
    }
  }

  void _stone(Ctx2D g, double x, double y, double r) {
    g.beginPath();
    g.moveTo(x - r, y + r * 0.5);
    g.lineTo(x - r * 0.8, y - r * 0.4);
    g.lineTo(x - r * 0.1, y - r * 0.75);
    g.lineTo(x + r * 0.8, y - r * 0.4);
    g.lineTo(x + r, y + r * 0.5);
    g.closePath();
    g.fillStyle = '#5a4a56';
    g.fill();
    g.strokeStyle = _ink;
    g.lineWidth = 4;
    g.stroke();
  }

  void _flames(Ctx2D g, double time, double hw, double h, int seed, String color, {String? outline}) {
    const n = 5;
    g.beginPath();
    g.moveTo(-hw * 0.72, 8);
    var px = -hw, py = -h * 0.16;
    g.quadraticCurveTo(-hw * 1.06, 0, px, py);
    for (var i = 0; i < n; i++) {
      final u = (i + 0.5) / n * 2 - 1; // -1..1 across the fire
      final peak = (1 - u.abs() * 0.62) * (0.8 + 0.26 * math.sin(time * (7 + i) + i * 2.1 + seed));
      final tx = u * hw * 0.82 + 7 * math.sin(time * 5.3 + i * 1.3 + seed), ty = -h * peak;
      final ex = -hw + (i + 1) * 2 * hw / n;
      final ey = i == n - 1 ? -h * 0.16 : -h * (0.3 + 0.12 * math.sin(time * 6 + i * 2 + seed)) * (1 - ((i + 1) / n * 2 - 1).abs() * 0.5);
      g.quadraticCurveTo(px + (tx - px) * 0.1, ty * 0.62, tx, ty);
      g.quadraticCurveTo(ex + (tx - ex) * 0.1, ty * 0.6, ex, ey);
      px = ex;
      py = ey;
    }
    g.quadraticCurveTo(hw * 1.06, 0, hw * 0.72, 8);
    g.closePath();
    if (outline != null) {
      g.strokeStyle = outline;
      g.lineWidth = 9;
      g.stroke();
    }
    g.fillStyle = color;
    g.fill();
  }

  void _sparks(Ctx2D g, double time) {
    for (var i = 0; i < 16; i++) {
      final h1 = _hash(i * 3 + 1), h2 = _hash(i * 3 + 2), h3 = _hash(i * 3 + 3);
      final period = 2.6 + h1 * 3;
      final k = ((time + h2 * period) / period) % 1;
      final x = (h3 - 0.5) * 70 + math.sin(time * (1 + h1) + i) * 34 * k, y = -70 - k * 330;
      g.fillStyle = withAlpha(k < 0.4 ? '#ffd48a' : '#ff7a34', math.min(1, (1 - k) * 1.5));
      final d = 2.2 + h3 * 2.6 * (1 - k * 0.5);
      g.save();
      g.translate(x, y);
      g.rotate(0.785);
      g.fillRect(-d / 2, -d / 2, d, d);
      g.restore();
    }
  }

  /// Pairs of eyes between the trees, blinking out of step.
  void _eyes(Ctx2D g, _Stage s, double time) {
    const colors = ['#ff4b3a', '#ffb347', '#ff4b3a', '#b7f26a', '#c98aff'];
    void pair(int i, double x, double y, double size) {
      final period = 3.5 + _hash(i + 90) * 5;
      final k = (time + _hash(i + 50) * period) % period;
      if (k < 0.2) return; // a blink
      final c = colors[i % colors.length];
      for (final side in [-1.0, 1.0]) {
        g.save();
        g.translate(x + side * size * 1.5, y);
        g.scale(side, 1);
        g.fillStyle = withAlpha(c, 0.2);
        g.beginPath();
        g.ellipse(0, 0, size * 1.9, size * 1.5, 0, 0, math.pi * 2);
        g.fill();
        g.fillStyle = c;
        g.beginPath();
        g.moveTo(-size, size * 0.3);
        g.quadraticCurveTo(size * 0.1, -size * 0.5, size * 1.05, -size * 0.7);
        g.quadraticCurveTo(size * 0.7, size * 0.85, -size, size * 0.3);
        g.fill();
        g.restore();
      }
    }

    if (s.w < 780) {
      for (var i = 0; i < 6; i++) {
        pair(i, (i.isEven ? 0.03 + _hash(i) * 0.1 : 0.87 + _hash(i) * 0.1) * s.w, s.y - 30 - _hash(i + 7) * 90, 2.6);
      }
      return;
    }
    // on both sides of the chapel, clear of the menu's words
    final left = s.x - 385 * s.k, right = s.x + 385 * s.k;
    for (var i = 0; i < 6; i++) {
      pair(i, left - 8 - _hash(i + 3) * 84 * s.k, s.y - 34 - i * 30 * s.k - _hash(i + 11) * 16, 3 + _hash(i + 30) * 2.6);
    }
    for (var i = 0; i < 5; i++) {
      pair(i + 10, right + _hash(i + 40) * math.max(20, s.w - right - 60), s.y - 40 - i * 40 * s.k - _hash(i + 60) * 18, 3 + _hash(i + 70) * 2.6);
    }
  }
}

// --------------------------------------------------------------- the snow

/// Three depths of snow, each one draw call. Nearer flakes are larger, fall
/// faster and swing wider.
class _Snow extends CustomPainter {
  final ValueNotifier<double> t;
  _Snow(this.t) : super(repaint: t);

  @override
  bool shouldRepaint(_Snow old) => old.t != t;

  static const _depths = [(70, 2.0, 24.0, 7.0, 0.45), (46, 3.4, 40.0, 13.0, 0.65), (22, 5.4, 62.0, 22.0, 0.85)];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final time = t.value, unit = size.height / 720, w = size.width / unit;
    canvas.save();
    canvas.scale(unit);
    var seed = 0;
    for (final (n, d, fall, sway, alpha) in _depths) {
      // as dense on a wide window as on a narrow one
      final count = (n * w / 1280).ceil();
      final pts = Float32List(count * 2);
      for (var i = 0; i < count; i++, seed++) {
        final h = _hash(seed + 200), h2 = _hash(seed + 700);
        // a margin above, below and beside, so no flake pops in or out of view
        pts[2 * i] = (h * (w + 60) + time * fall * 0.22 + math.sin(time * (0.5 + h2 * 0.5) + h * 40) * sway) % (w + 60) - 30;
        pts[2 * i + 1] = (h2 * 740 + time * fall * (0.8 + 0.4 * h)) % 740 - 10;
      }
      canvas.drawRawPoints(
        ui.PointMode.points,
        pts,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = d
          ..color = Color.fromRGBO(238, 246, 255, alpha),
      );
    }
    canvas.restore();
  }
}
