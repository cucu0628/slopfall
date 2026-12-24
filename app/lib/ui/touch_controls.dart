// On-screen controls for phones/tablets: a floating joystick on the left 60%
// of the screen, ability / dash buttons bottom right and a pause button next
// to the minimap.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/touch.dart';
import '../render/canvas2d.dart';
import '../render/heroes/shared.dart' show ellipse;
import '../render/hud_ink.dart';

class TouchControls extends StatefulWidget {
  final TouchState state;
  final String abilityColor;
  final double abilityCd; // 0 = ready, 1 = just used
  final double dashCd;
  final VoidCallback onPause;

  const TouchControls({super.key, required this.state, required this.abilityColor, required this.abilityCd, required this.dashCd, required this.onPause});

  @override
  State<TouchControls> createState() => _TouchControlsState();
}

class _TouchControlsState extends State<TouchControls> {
  TouchState get t => widget.state;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final mm = math.min(160.0, size.width * 0.18);
    return Stack(
      children: [
        // joystick area
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (t.stickPointer != -1 || e.localPosition.dx > size.width * 0.6) return;
              setState(() => t.stickStart(e.pointer, e.localPosition.dx, e.localPosition.dy));
            },
            onPointerMove: (e) => setState(() => t.stickMove(e.pointer, e.localPosition.dx, e.localPosition.dy)),
            onPointerUp: (e) => setState(() => t.stickEnd(e.pointer)),
            onPointerCancel: (e) => setState(() => t.stickEnd(e.pointer)),
            child: const SizedBox.expand(),
          ),
        ),
        if (t.stickPointer != -1)
          Positioned(
            left: t.ox - 62,
            top: t.oy - 62,
            child: IgnorePointer(child: CustomPaint(size: const Size(124, 124), painter: _Stick(t.knobX, t.knobY))),
          ),
        // ability: tap, or drag to aim (Mage) and release to cast
        Positioned(
          right: 22 + pad.right,
          bottom: 26 + pad.bottom,
          child: Listener(
            onPointerDown: (_) => setState(t.abilityDown),
            onPointerMove: (e) => setState(() => t.abilityDrag(e.localPosition.dx - 44, e.localPosition.dy - 44)),
            onPointerUp: (_) => setState(() => t.abilityUp(fire: true)),
            onPointerCancel: (_) => setState(() => t.abilityUp(fire: false)),
            child: _RoundButton(
              size: 88,
              label: '★',
              cd: widget.abilityCd,
              color: t.aiming ? '#ffb46b' : widget.abilityColor,
              pressed: t.ability || t.aiming,
            ),
          ),
        ),
        Positioned(
          right: 124 + pad.right,
          bottom: 30 + pad.bottom,
          child: Listener(
            onPointerDown: (_) => setState(() => t.dash = true),
            onPointerUp: (_) => setState(() => t.dash = false),
            onPointerCancel: (_) => setState(() => t.dash = false),
            child: _RoundButton(size: 66, label: '»', cd: widget.dashCd, color: '#e9853c', pressed: t.dash),
          ),
        ),
        Positioned(
          right: mm + 28 + pad.right,
          top: 84 + pad.top,
          child: Listener(
            onPointerDown: (_) => widget.onPause(),
            child: const _RoundButton(size: 44, label: '❚❚', cd: 0, color: iron, pressed: false, fontSize: 14, lit: false),
          ),
        ),
      ],
    );
  }
}

class _Stick extends CustomPainter {
  final double kx, ky;
  _Stick(this.kx, this.ky);

  @override
  void paint(Canvas c, Size s) {
    final g = Ctx2D(c);
    ellipse(g, 62, 62, 58, 58);
    g.fillStyle = 'rgba(11,9,16,0.3)';
    g.fill();
    for (final (color, width) in const [('rgba(11,9,16,0.7)', 7.0), ('rgba(133,116,127,0.55)', 2.6)]) {
      g.strokeStyle = color;
      g.lineWidth = width;
      g.stroke();
    }
    inkSocket(g, 62 + kx, 62 + ky, 26, 0, '#e9853c');
    g.dispose();
  }

  @override
  bool shouldRepaint(_Stick old) => old.kx != kx || old.ky != ky;
}

class _RoundButton extends StatelessWidget {
  final double size, cd;
  final String label;
  final String color;
  final bool pressed;
  final double fontSize;
  final bool lit;

  const _RoundButton({required this.size, required this.label, required this.cd, required this.color, required this.pressed, this.fontSize = 30, this.lit = true});

  @override
  Widget build(BuildContext context) {
    final ready = cd <= 0;
    return AnimatedScale(
      scale: pressed ? 0.94 : 1,
      duration: const Duration(milliseconds: 80),
      child: CustomPaint(
        size: Size.square(size),
        painter: _Cooldown(cd, color, lit),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: Text(label, style: TextStyle(color: ready ? const Color(0xfff6ecdc) : const Color(0xffa39587), fontSize: fontSize, fontWeight: FontWeight.w700, shadows: const [Shadow(color: Color(0xff0b0910), offset: Offset(0, 2))]))),
        ),
      ),
    );
  }
}

/// The button's iron socket, filling up as it recovers.
class _Cooldown extends CustomPainter {
  final double cd;
  final String color;
  final bool lit;
  _Cooldown(this.cd, this.color, this.lit);

  @override
  void paint(Canvas c, Size s) {
    final g = Ctx2D(c);
    inkSocket(g, s.width / 2, s.height / 2, s.width / 2 - 2, cd, color, lit: lit);
    g.dispose();
  }

  @override
  bool shouldRepaint(_Cooldown old) => old.cd != cd || old.color != color || old.lit != lit;
}
