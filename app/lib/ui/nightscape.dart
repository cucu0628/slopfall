// The title screen is a static woodcut. Anchor the keep and the churchyard
// separately so a wider window reveals more valley between them.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../render/canvas2d.dart';
import '../render/sprites.dart';
import 'theme.dart';

class Nightscape extends CustomPainter {
  final bool winter;
  const Nightscape({required this.winter});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final g = Ctx2D(canvas);
    canvas.clipRect(Offset.zero & size);
    final scale = size.height / 720;
    g.scale(scale, scale);
    _Valley(g, size.width / scale, winter, Nf.splitMenu(size)).draw();
    g.dispose();
  }

  @override
  bool shouldRepaint(Nightscape old) => winter != old.winter;
}

class _Valley {
  final Ctx2D g;
  final double w;
  final bool winter, split;
  final _rng = math.Random(271);
  _Valley(this.g, this.w, this.winter, this.split);

  double rand(double n) => _rng.nextDouble() * n;
  static const ink = '#08070e';

  void draw() {
    final x = w * (split ? 0.095 : 0.165);
    final scale = (w / (split ? 1750 : 1250)).clamp(0.55, 1.15);
    g.fillStyle = g.createLinearGradient(0, 0, 0, 720)
      ..addColorStop(0, '#0b0914')
      ..addColorStop(0.32, winter ? '#283c58' : '#392335')
      ..addColorStop(0.59, winter ? '#94b0cb' : '#a96059')
      ..addColorStop(0.88, '#251c32');
    g.fillRect(0, 0, w, 720);
    _stars(280, 310);
    g.save();
    g.translate(x, 355);
    g.scale(scale, scale);
    _moon();
    g.restore();
    // Thin banks of cloud cross the moon at different depths.
    for (var i = 0; i < 50; i++) {
      _haze(rand(w), 84 + rand(250), 58 + rand(198), 4 + rand(18), '#110d20', 0.36);
    }
    _ridge(355, 88, winter ? '#42536f' : '#523043');
    _ridge(408, 76, winter ? '#26354f' : '#301f33');
    g.save();
    g.translate(x, 355);
    g.scale(scale, scale);
    _keep();
    g.restore();
    _ridge(485, 58, '#181524', pines: true);
    for (var i = 0; i < 36; i++) {
      _haze(rand(w), 420 + rand(138), 98 + rand(255), 12 + rand(56), winter ? '#bbdcff' : '#de9695', 0.26);
    }
    _ridge(570, 48, '#0f0d19', pines: true);
    g.save();
    g.translate(w, 0);
    final treeScale = (w / (split ? 1900 : 1250)).clamp(0.56, 1.15);
    g.scale(treeScale, 1);
    _churchyard();
    g.restore();
    // A black hollow behind the type, and dark ground under the corner links.
    g.fillStyle = g.createLinearGradient(0, 0, w, 0)
      ..addColorStop(0, '#08071144')
      ..addColorStop(split ? 0.12 : 0.2, '#08071100')
      ..addColorStop(split ? 0.29 : 0.4, '#080711ed')
      ..addColorStop(split ? 0.77 : 0.6, '#080711ed')
      ..addColorStop(split ? 0.93 : 0.84, '#08071100')
      ..addColorStop(1, '#08071155');
    g.fillRect(0, 0, w, 720);
    g.fillStyle = g.createLinearGradient(0, 0, 0, 720)
      ..addColorStop(0.63, '#07060e00')
      ..addColorStop(0.98, '#07060eff');
    g.fillRect(0, 0, w, 720);
    if (winter) _stars(360, 660);
  }

  void _stars(int count, double height) {
    for (var i = 0; i < count; i++) {
      final d = 0.5 + rand(winter ? 2.2 : 1.3);
      g.fillStyle = withAlpha('#fff3e0', rand(0.65));
      g.fillRect(rand(w), rand(height), d, d);
    }
  }

  void _haze(double x, double y, double rx, double ry, String color, double alpha) {
    g.save();
    g.translate(x, y);
    g.rotate(0.034 * math.sin(y));
    g.scale(rx, ry);
    g.fillStyle = g.createRadialGradient(0, 0, 0, 0, 0, 1)
      ..addColorStop(0, withAlpha(color, alpha))
      ..addColorStop(1, withAlpha(color, 0));
    g.fillRect(-1, -1, 2, 2);
    g.restore();
  }

  void _moon() {
    g.save();
    g.translate(16, -154);
    final light = winter ? '#87cfff' : '#ff4029';
    _haze(0, 0, 355, 355, light, 0.68);
    _haze(0, 0, 156, 156, light, 0.9);
    g.beginPath();
    g.arc(0, 0, 106, 0, math.pi * 2);
    g.fillStyle = g.createLinearGradient(0, -106, 0, 106)
      ..addColorStop(0, winter ? '#fffcf3' : '#ffd19a')
      ..addColorStop(0.5, winter ? '#bfdcfa' : '#ff5747')
      ..addColorStop(1, winter ? '#769ed3' : '#a41d35');
    g.fill();
    g.save();
    g.clip();
    for (var i = 0; i < 180; i++) {
      final r = 1 + rand(15);
      g.fillStyle = withAlpha('#481939', rand(0.066));
      g.beginPath();
      g.arc(rand(210) - 105, rand(210) - 105, r, 0, 2 * math.pi);
      g.fill();
    }
    g.restore();
    // Bats wheel away from the tallest spire.
    for (final (x, y, size, angle) in [
      (66, -28, 1.1, -0.3),
      (102, -46, 0.7, 0.18),
      (132, -50, 0.5, 0.3),
      (83, -5, 0.55, -0.5),
      (42, -40, 0.44, 0.1),
    ]) {
      g.save();
      g.translate(x, y);
      g.rotate(angle);
      g.scale(size, size);
      g.fillStyle = ink;
      for (var j = 0; j < 2; j++) {
        g.beginPath();
        g.moveTo(0, 0);
        g.quadraticCurveTo(6, -8, 15, -6);
        g.quadraticCurveTo(9, -4, 10, 0);
        g.quadraticCurveTo(6, -2, 5, 2);
        g.quadraticCurveTo(2, 1, 0, 6);
        g.fill();
        g.scale(-1, 1);
      }
      g.restore();
    }
    g.restore();
  }

  void _ridge(double base, double height, String color, {bool pines = false}) {
    double y(double x) => base + height * (0.46 * math.sin(x * 0.016 + base) + 0.22 * math.sin(x * 0.039) + 0.08 * math.sin(x * 0.16));
    g.fillStyle = color;
    g.beginPath();
    g.moveTo(0, 720);
    for (var x = 0.0; x < w + 6; x += 5) {
      g.lineTo(x, y(x) - rand(10));
    }
    g.lineTo(w, 720);
    g.fill();
    if (!pines) return;
    for (var x = 0.0; x < w; x += 6 + rand(14)) {
      final h = (16 + rand(79)) * (base > 500 ? 1.5 : 0.68);
      final top = y(x) - h * 0.8;
      g.beginPath();
      g.moveTo(x, top);
      for (final side in [-1, 1]) {
        for (var i = 1; i <= 7; i++) {
          final d = side * h * (i + 1) * 0.017;
          g.lineTo(x + d, top + h * i / 7);
          g.lineTo(x + d * 0.45, top + h * (i - 0.48) / 7);
        }
        g.lineTo(x, top + h);
        g.moveTo(x, top);
      }
      g.fill();
    }
  }

  void _keep() {
    g.fillStyle = '#14101f';
    g.beginPath();
    g.moveTo(-145, 0);
    g.lineTo(95, 0);
    g.lineTo(103, 53);
    g.lineTo(128, 83);
    g.lineTo(116, 95);
    g.lineTo(200, 195);
    g.lineTo(-620, 320);
    g.lineTo(-170, 45);
    g.fill();
    void tower(double x, double h, double r, double roof) {
      g.fillStyle = '#110d19';
      g.fillRect(x - r, -h, r * 2, h + 18);
      g.fillRect(x - r - 2, -h, r * 2 + 4, 6);
      g.fillRect(x - 0.8, -h - roof - 11, 1.6, 18);
      g.beginPath();
      g.moveTo(x - r - 5, -h);
      g.quadraticCurveTo(x - r * 0.48, -h - roof * 0.21, x, -h - roof);
      g.quadraticCurveTo(x + r * 0.48, -h - roof * 0.21, x + r + 5, -h);
      g.fill();
      g.fillStyle = '#592939';
      g.fillRect(x + r - 2, -h + 6, 2, h - 6);
      for (var y = -h + 12; y < -4; y += 21) {
        for (final dx in [-0.4, 0.4]) {
          g.fillStyle = rand(1) > 0.54 ? '#ffa05b' : '#382333';
          g.fillRect(x + r * dx - 1.3, y, 2.6, 7);
        }
      }
    }

    tower(-63, 107, 12, 57);
    tower(-24, 164, 23, 94);
    tower(13, 118, 9, 58);
    tower(-48, 119, 8, 46);
    tower(50, 82, 17, 61);
    tower(-95, 59, 15, 60);
    g.fillStyle = ink;
    g.fillRect(-112, -46, 198, 71);
    for (var i = -112; i < 86; i += 9) {
      g.fillRect(i, -51, 5, 6);
    }
    tower(-5, 80, 14, 54);
    tower(84, 48, 12, 39);
    tower(-124, 68, 11, 40);
    for (var i = 0; i < 44; i++) {
      final x = rand(242) - 139;
      g.fillStyle = i.isEven ? '#0e0c18' : '#221728';
      g.beginPath();
      g.moveTo(x, rand(24));
      g.lineTo(x + 5 + rand(18), rand(28));
      g.lineTo(x + rand(36), 46 + rand(98));
      g.fill();
    }
  }

  void _churchyard() {
    g.fillStyle = ink;
    g.beginPath();
    g.moveTo(0, 433);
    g.quadraticCurveTo(-210, 462, -476, 674);
    g.lineTo(0, 720);
    g.fill();
    for (final (x, y, h, tilt) in [(-310, 589, 90, -0.18), (-246, 553, 62, 0.1), (-190, 514, 115, 0.13), (-121, 500, 73, -0.11)]) {
      g.save();
      g.translate(x, y);
      g.rotate(tilt);
      g.scale(h / 100, h / 100);
      g.fillRect(-7, -100, 14, 102);
      g.fillRect(-30, -78, 60, 13);
      g.fillRect(-18, -27, 36, 34);
      g.fillStyle = winter ? '#97abc3' : '#74414b';
      g.fillRect(-30, -78, 60, 2);
      g.fillRect(-7, -100, 14, 2);
      g.restore();
    }
    // A lightning-split tree, with a lantern hung from the low bough.
    void branch(double x, double y, double length, double angle, double thickness, int depth) {
      final dx = math.cos(angle) * length, dy = math.sin(angle) * length;
      final nx = math.sin(angle) * thickness, ny = -math.cos(angle) * thickness;
      g.beginPath();
      g.moveTo(x + nx, y + ny);
      g.lineTo(x + dx + nx * 0.53, y + dy + ny * 0.53);
      g.lineTo(x + dx - nx * 0.53, y + dy - ny * 0.53);
      g.lineTo(x - nx, y - ny);
      g.fill();
      if (depth == 0) return;
      for (final turn in [-1, 1]) {
        branch(x + dx, y + dy, length * (0.57 + rand(0.33)), angle + turn * (0.15 + rand(0.66)), thickness * 0.59, depth - 1);
      }
    }

    g.beginPath();
    g.moveTo(0, 510);
    g.lineTo(-107, 497);
    g.lineTo(-54, 390);
    g.lineTo(-90, 233);
    g.lineTo(-59, 135);
    g.lineTo(-12, 71);
    g.lineTo(-53, 226);
    g.lineTo(0, 352);
    g.fill();
    branch(-69, 203, 121, -2.72, 13, 5);
    branch(-65, 165, 121, -1.23, 20, 4);
    branch(-57, 310, 84, -0.87, 11, 4);
    branch(-69, 161, 98, -2.26, 10, 4);
    for (var i = 0; i < 17; i++) {
      g.strokeStyle = ink;
      g.lineWidth = 1.8;
      g.beginPath();
      g.ellipse(-181, 155 + i * 6.6, i.isOdd ? 0.7 : 2.2, 4.1, 0, 0, math.pi * 2);
      g.stroke();
    }
    _haze(-181, 294, 105, 105, '#ff631f', 0.45);
    g.fillStyle = ink;
    g.fillRect(-194, 275, 26, 38);
    g.beginPath();
    g.moveTo(-199, 278);
    g.lineTo(-181, 260);
    g.lineTo(-163, 278);
    g.fill();
    g.fillStyle = '#ffae4f';
    g.fillRect(-190, 280, 18, 27);
    g.fillStyle = ink;
    g.fillRect(-182, 278, 2, 31);
    g.save();
    g.globalCompositeOperation = 'lighter';
    glow(g, '#ff7524', -181, 294, 52, 0.8);
    g.restore();
  }
}
