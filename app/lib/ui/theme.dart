// Design tokens and the shared UI primitives: iron plates, buttons, menu
// entries, section heads, keys, screen titles and the flame ornament.
// Screens build on these; avoid raw sizes or colours elsewhere.
//
// The look is a vigil through the night: the night is cold and violet-black
// and presses in from the edges, every surface is blackened, forged iron with
// cut corners, and ember light marks what the player can act on (buttons,
// focus, the chosen card). Gold is for treasure only (evolutions, epic
// rolls, max levels), blood for danger, soul blue for experience.
//
// Motion is fire and iron. Light kindles quickly and cools slowly, the way a
// coal does when someone breathes on it. Iron is heavy: nothing floats up on
// hover, a pressed plate seats a pixel or two, and a control that fires
// flares once. Screens are not slid in but lit out of the dark, and put out
// when they leave. Flames are the only thing that moves on its own.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../render/canvas2d.dart' show displayFont, textFallback, textFont;

abstract final class Nf {
  // ---- colour
  static const bg = Color(0xff0c0a10); // the night
  static const scrim = Color(0x940b0910); // between the title scene and the screens over it
  static const veil = RadialGradient(radius: 0.95, colors: [Color.fromRGBO(12, 10, 16, 0.72), Color.fromRGBO(6, 4, 8, 0.94)]); // over a run
  static const surfaceTop = Color(0xfa22202a); // forged plate, lit from above
  static const surfaceBottom = Color(0xfc0e0c13);
  static const well = Color.fromRGBO(0, 0, 0, 0.32); // engraved into the plate
  static const line = Color(0xff594439); // iron rim
  static const lineStrong = Color(0xff94705a); // rim catching the light
  static const lineFaint = Color.fromRGBO(236, 226, 208, 0.08); // hairline rules
  static const text = Color(0xffece2d0); // bone
  static const muted = Color(0xffc1b3a5); // ash
  static const faint = Color(0xff98897e); // soot
  static const ember = Color(0xffff9752);
  static const emberHot = Color(0xffffb36b);
  static const emberDeep = Color(0xff7a2c10);
  static const accent = ember;
  static const gold = Color(0xffdcae58);
  static const goldLine = Color.fromRGBO(220, 174, 88, 0.36);
  static const red = Color(0xffd9414f); // blood, readable as text
  static const blood = Color(0xff9e1b2a);
  static const green = Color(0xff8bbf72); // healing, success messages
  static const soul = Color(0xff8cbcf0); // experience, level-ups

  // ---- type: Grenze Gotisch for display, Grenze for text (both condensed,
  // so the scale runs a little larger than a usual sans would)
  static const fsXs = 12.0;
  static const fsSm = 14.0;
  static const fsMd = 16.0;
  static const fsLg = 19.0;
  static const fsXl = 26.0;
  static double fsTitle(double width) => (width * 0.045).clamp(32.0, 48.0);
  static const fsTitleCompact = 27.0;

  // ---- space and shape (r* are the corner cuts of the chamfered plates)
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 24.0;
  static const s6 = 32.0;
  static const rSm = 3.0;
  static const rMd = 6.0;
  static const rLg = 11.0;

  static const shadow1 = [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.6), blurRadius: 26, offset: Offset(0, 12))];
  static const shadow2 = [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.75), blurRadius: 60, offset: Offset(0, 24))];
  static const fast = Duration(milliseconds: 120);
  static const ease = Cubic(0.2, 0.7, 0.3, 1);

  // ---- motion (see the header): light rises fast and dies slowly
  static const kindle = Duration(milliseconds: 110); // hover or focus catching
  static const cool = Duration(milliseconds: 420); // and dying down
  static const seat = Duration(milliseconds: 50); // a plate pressed down
  static const unseat = Duration(milliseconds: 170);
  static const flare = Duration(milliseconds: 480); // a control firing
  static const emerge = Duration(milliseconds: 480); // a screen lit from dark
  static const douse = Duration(milliseconds: 180); // and put out

  /// Reduced motion: light changes at once, flames hold still.
  static bool still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// The player's "Simple" animations (Settings), for weaker devices: quick
  /// fades instead of burning and relighting, no blurred glows and
  /// still flames. The app sets it; [MotionScope] rebuilds whatever reads it.
  static final simpleMotion = ValueNotifier<bool>(false);

  static bool simple(BuildContext context) => (context.dependOnInheritedWidgetOfExactType<MotionScope>()?.notifier ?? simpleMotion).value;

  static TextStyle ui({double size = fsMd, FontWeight weight = FontWeight.w400, Color color = text, double? spacing, double? height}) =>
      TextStyle(
        fontFamily: textFont,
        fontFamilyFallback: textFallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: height,
      );

  /// Grenze Gotisch: titles, names, buttons and section heads. Always set in
  /// sentence case: blackletter capitals are not meant to stand in a row.
  static TextStyle display({double size = fsLg, FontWeight weight = FontWeight.w700, Color color = text, double? spacing}) => TextStyle(
    fontFamily: displayFont,
    fontFamilyFallback: textFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: spacing,
  );

  /// Figures that change in place (timers, stats) keep their width.
  static const tabular = [FontFeature.tabularFigures(), FontFeature.liningFigures()];

  /// The plate outline: corners cut at 45° instead of rounded.
  static ShapeBorder chamfer(double r, {Color color = line, double width = 1}) => BeveledRectangleBorder(
    borderRadius: BorderRadius.circular(r),
    side: BorderSide(color: color, width: width),
  );

  /// Ember light thrown by a lit element.
  static List<BoxShadow> emberGlow([double k = 1]) => [BoxShadow(color: Color.fromRGBO(255, 120, 40, 0.38 * k), blurRadius: 22 * k)];

  /// Phones and tablets: no soft drop shadows behind panels (blurs are
  /// expensive to redraw while cards animate). Set once at start-up.
  static bool lite = false;

  /// Short screens (phones in landscape): tighter spacing and smaller titles,
  /// so screens fit without scrolling.
  static bool compact(BuildContext context) => MediaQuery.sizeOf(context).height < 520;

  /// Phones in landscape: the title screen's lesser entries share one row.
  static bool splitMenu(Size size) => size.height < 520 && size.width > size.height;

  /// `color-mix(in srgb, c p%, transparent)`.
  static Color mix(Color c, double p) => c.withValues(alpha: c.a * p);
}

/// Rebuilds the widgets that read [Nf.simple] when the setting changes.
/// Sits above the navigator (see `NightfallApp`).
class MotionScope extends InheritedNotifier<ValueNotifier<bool>> {
  MotionScope({super.key, required super.child}) : super(notifier: Nf.simpleMotion);
}

/// Places a control in a screen's top-right corner (see [ScreenLayer.corners]).
Widget screenCorner(Widget child) => Positioned(top: Nf.s3, right: Nf.s4, child: child);

ThemeData nightfallTheme() => ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: Nf.bg,
  fontFamily: textFont,
  fontFamilyFallback: textFallback,
  colorScheme: const ColorScheme.dark(primary: Nf.ember, secondary: Nf.gold, surface: Nf.bg, error: Nf.red),
  focusColor: Nf.ember.withValues(alpha: 0.3),
  scrollbarTheme: const ScrollbarThemeData(
    thumbColor: WidgetStatePropertyAll(Color.fromRGBO(171, 156, 140, 0.28)),
    thickness: WidgetStatePropertyAll(6),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: Nf.surfaceTop,
    shape: Nf.chamfer(Nf.rLg, color: Nf.lineStrong),
    titleTextStyle: Nf.display(size: Nf.fsXl),
    contentTextStyle: Nf.ui(),
  ),
  tooltipTheme: TooltipThemeData(
    waitDuration: const Duration(milliseconds: 500),
    textStyle: Nf.ui(size: Nf.fsSm),
    decoration: ShapeDecoration(color: const Color(0xf0151113), shape: Nf.chamfer(Nf.rSm)),
  ),
  textSelectionTheme: const TextSelectionThemeData(cursorColor: Nf.ember, selectionColor: Color(0x55e9853c)),
);

// ------------------------------------------------------------------ panel

/// A forged iron plate with cut corners and an engraved inner rim. [accent]
/// lights it from the top edge in that colour; [rivets] studs the corners
/// (for the big plates that hold a whole screen).
class Panel extends StatelessWidget {
  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final List<BoxShadow>? glow;
  final double? width;
  final bool rivets;

  const Panel({
    super.key,
    required this.child,
    this.accent,
    this.padding = EdgeInsets.zero,
    this.borderColor,
    this.glow,
    this.width,
    this.rivets = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: ShapeDecoration(
        shape: Nf.chamfer(Nf.rLg, color: borderColor ?? Nf.line),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Nf.surfaceTop, Nf.surfaceBottom]),
        shadows: [if (!Nf.lite) ...Nf.shadow1, ...?glow],
      ),
      child: CustomPaint(
        painter: accent == null ? null : _Wash(accent!),
        foregroundPainter: _Rim(Nf.rLg, accent: accent, rivets: rivets),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The light an accent colour throws down from the plate's top edge.
class _Wash extends CustomPainter {
  final Color c;
  const _Wash(this.c);

  @override
  void paint(Canvas canvas, Size s) {
    final r = Nf.rLg;
    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(s.width - r, 0)
      ..lineTo(s.width, r)
      ..lineTo(s.width, s.height * 0.55)
      ..lineTo(0, s.height * 0.55)
      ..lineTo(0, r)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Nf.mix(c, 0.11), c.withValues(alpha: 0)],
        ).createShader(Offset.zero & Size(s.width, s.height * 0.55)),
    );
  }

  @override
  bool shouldRepaint(_Wash old) => old.c != c;
}

/// Engraved inner rim (and optional rivets) inside a chamfered plate.
class _Rim extends CustomPainter {
  final double r;
  final Color? accent;
  final bool rivets;
  const _Rim(this.r, {this.accent, this.rivets = false});

  @override
  void paint(Canvas canvas, Size s) {
    if (s.width < 4 * r || s.height < 4 * r) return;
    const inset = 3.5;
    final ri = math.max(1.0, r - 1.5);
    Path cut(double i, double rr) => Path()
      ..moveTo(i + rr, i)
      ..lineTo(s.width - i - rr, i)
      ..lineTo(s.width - i, i + rr)
      ..lineTo(s.width - i, s.height - i - rr)
      ..lineTo(s.width - i - rr, s.height - i)
      ..lineTo(i + rr, s.height - i)
      ..lineTo(i, s.height - i - rr)
      ..lineTo(i, i + rr)
      ..close();
    canvas.drawPath(
      cut(inset, ri),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color.fromRGBO(255, 230, 200, 0.14),
    );
    final a = accent;
    if (a != null) {
      // the lit top edge
      canvas.drawLine(
        Offset(r + 1, 0.75),
        Offset(s.width - r - 1, 0.75),
        Paint()
          ..strokeWidth = 1.5
          ..shader = LinearGradient(colors: [a.withValues(alpha: 0), Nf.mix(a, 0.85), a.withValues(alpha: 0)])
              .createShader(Rect.fromLTWH(0, 0, s.width, 2)),
      );
    }
    // Corner inlays follow the cut and taper along both edges. Keep
    // them within the padding even on the short level-up cards.
    final tint = Color.lerp(Nf.lineStrong, a ?? Nf.text, rivets ? 0.38 : 0.22)!;
    final length = math.min(rivets ? 56.0 : 32.0, s.shortestSide * 0.32);
    final metal = Paint()..color = tint;
    final corner = Path()
      ..moveTo(length, inset)
      ..lineTo(ri + inset, inset)
      ..lineTo(inset, ri + inset)
      ..lineTo(inset, length)
      ..lineTo(inset + 2, ri + inset + 2)
      ..lineTo(ri + inset + 2, inset + 2)
      ..close();
    for (final dx in [-1, 1]) {
      for (final dy in [-1, 1]) {
        canvas.save();
        canvas.translate(dx > 0 ? 0 : s.width, dy > 0 ? 0 : s.height);
        canvas.scale(dx.toDouble(), dy.toDouble());
        canvas.drawPath(corner, metal);
        if (rivets) {
          canvas.translate(r + 3, r + 3);
          canvas.rotate(math.pi / 4);
          canvas.drawRect(const Rect.fromLTWH(-3, -3, 6, 6), metal);
          canvas.drawRect(const Rect.fromLTWH(-1.6, -1.6, 3.2, 3.2), Paint()..color = Nf.bg);
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Rim old) => old.r != r || old.accent != accent || old.rivets != rivets;
}

/// The outline of a plate inside [r] with its corners cut by [c].
Path chamferPath(Rect r, double c) => Path()
  ..moveTo(r.left + c, r.top)
  ..lineTo(r.right - c, r.top)
  ..lineTo(r.right, r.top + c)
  ..lineTo(r.right, r.bottom - c)
  ..lineTo(r.right - c, r.bottom)
  ..lineTo(r.left + c, r.bottom)
  ..lineTo(r.left, r.bottom - c)
  ..lineTo(r.left, r.top + c)
  ..close();

// ----------------------------------------------------------------- motion

/// Hover, focus and press for the iron controls, with the motion that goes
/// with them: [heat] kindles on hover or focus and cools slowly, [seat]
/// sinks the plate while it is held, [flare] bursts once when it fires.
/// Wire [hoverChanged], [focusChanged], [pressChanged] and [fire] to the
/// detectors and build from [motion].
mixin IronMotion<T extends StatefulWidget> on State<T>, TickerProvider {
  bool hovered = false, focused = false;
  bool _still = false, _simple = false;
  late final AnimationController _heat, _focus, _seat, _flare;
  late final List<CurvedAnimation> _curves;

  /// Hover or focus (0 cold iron, 1 lit).
  late final Animation<double> heat;

  /// Keyboard focus alone.
  late final Animation<double> focusHeat;

  /// 1 while the plate is held down.
  late final Animation<double> seat;

  /// Burns down from 1 after the control fires.
  late final Animation<double> flare;

  /// All of the above, for builders and painters.
  late final Listenable motion;

  /// Disabled and locked controls stay cold.
  bool get kindles => true;
  bool get lit => kindles && (hovered || focused);

  @override
  void initState() {
    super.initState();
    _heat = AnimationController(vsync: this, duration: Nf.kindle, reverseDuration: Nf.cool);
    _focus = AnimationController(vsync: this, duration: Nf.kindle, reverseDuration: Nf.cool);
    _seat = AnimationController(vsync: this, duration: Nf.seat, reverseDuration: Nf.unseat);
    _flare = AnimationController(vsync: this, duration: Nf.flare);
    // a coal: up fast, then down fast at first with a long faint tail
    _curves = [
      CurvedAnimation(parent: _heat, curve: Curves.easeOut, reverseCurve: Curves.easeIn),
      CurvedAnimation(parent: _focus, curve: Curves.easeOut, reverseCurve: Curves.easeIn),
      CurvedAnimation(parent: _seat, curve: Curves.easeOut, reverseCurve: Curves.easeIn),
      CurvedAnimation(parent: _flare, curve: Curves.easeIn),
    ];
    heat = _curves[0];
    focusHeat = _curves[1];
    seat = _curves[2];
    flare = _curves[3];
    motion = Listenable.merge([_heat, _focus, _seat, _flare]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Nf.still(context);
    _simple = Nf.simple(context);
    // simple: a plain quick hover fade, no lingering coal
    for (final c in [_heat, _focus]) {
      c.duration = _simple ? const Duration(milliseconds: 70) : Nf.kindle;
      c.reverseDuration = _simple ? const Duration(milliseconds: 140) : Nf.cool;
    }
  }

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    for (final c in _curves) {
      c.dispose();
    }
    _heat.dispose();
    _focus.dispose();
    _seat.dispose();
    _flare.dispose();
    super.dispose();
  }

  void hoverChanged(bool v) => setState(() {
    hovered = v;
    _sync();
  });

  void focusChanged(bool v) => setState(() {
    focused = v;
    _sync();
  });

  void pressChanged(bool down) => _drive(_seat, down && kindles);

  /// Flares once and runs [action].
  void fire(VoidCallback? action) {
    if (action == null || !kindles) return;
    if (!_still && !_simple) _flare.reverse(from: 1);
    action();
  }

  void _sync() {
    _drive(_heat, lit);
    _drive(_focus, kindles && focused);
  }

  void _drive(AnimationController c, bool on) {
    final target = on ? 1.0 : 0.0;
    if (_still) {
      if (c.value != target) c.value = target;
    } else if (on) {
      if (c.value < 1 && c.status != AnimationStatus.forward) c.forward();
    } else if (c.value > 0 && c.status != AnimationStatus.reverse) {
      c.reverse();
    }
  }
}

/// Ember light on the rim of a chamfered plate: [heat] lights the rim and
/// throws a glow, [flare] bursts it once, [focus] adds the hot keyboard
/// rim. Painted over the child in its own layer, so the plate itself is not
/// repainted while the light moves.
class EmberRim extends StatelessWidget {
  final Animation<double> heat, flare, focus;
  final double cut;
  final Widget child;
  const EmberRim({super.key, required this.heat, required this.flare, required this.focus, this.cut = Nf.rLg, required this.child});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      foregroundPainter: _EmberRim(heat, flare, focus, cut, glow: !Nf.simple(context)),
      child: RepaintBoundary(child: child),
    ),
  );
}

class _EmberRim extends CustomPainter {
  final Animation<double> heat, flare, focus;
  final double cut;

  /// The blurred glow outside the rim (off in simple animations).
  final bool glow;
  _EmberRim(this.heat, this.flare, this.focus, this.cut, {this.glow = true}) : super(repaint: Listenable.merge([heat, flare, focus]));

  @override
  void paint(Canvas canvas, Size s) {
    final h = heat.value, f = flare.value, fo = focus.value;
    if (h < 0.005 && f < 0.005 && fo < 0.005) return;
    final path = chamferPath(Rect.fromLTWH(0.75, 0.75, s.width - 1.5, s.height - 1.5), cut);
    final light = math.min(1.0, 0.55 * h + 0.8 * f);
    if (glow && light > 0.01) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 + 7 * f
          ..color = Color.fromRGBO(255, 118, 36, 0.5 * light)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 + 6 * f),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Nf.ember.withValues(alpha: math.min(1.0, h + f)),
    );
    if (fo > 0.01) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Nf.emberHot.withValues(alpha: fo),
      );
    }
  }

  @override
  bool shouldRepaint(_EmberRim old) => old.heat != heat || old.flare != flare || old.focus != focus || old.cut != cut || old.glow != glow;
}

/// Light rising on its child: at [light] 0 it is black, at 1 its own
/// colours, and on the way up red comes first and blue last, so it passes
/// through ember. [alpha] fades it as a whole. Costs nothing once lit.
class Kindled extends SingleChildRenderObjectWidget {
  final double light, alpha;
  const Kindled({super.key, this.light = 1, this.alpha = 1, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKindled(light, alpha);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderKindled).set(light, alpha);
}

class _RenderKindled extends RenderProxyBox {
  double _light, _alpha;
  _RenderKindled(this._light, this._alpha);

  bool get _filtered => _light < 1 || _alpha < 1;

  void set(double light, double alpha) {
    light = light.clamp(0.0, 1.0);
    alpha = alpha.clamp(0.0, 1.0);
    if (light == _light && alpha == _alpha) return;
    final was = _filtered;
    _light = light;
    _alpha = alpha;
    if (was != _filtered) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _filtered;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (!_filtered) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    if (_alpha <= 0) {
      layer = null;
      return;
    }
    if (_light >= 1) {
      // only fading: an opacity layer is the cheapest way
      layer = context.pushOpacity(
        offset,
        Color.getAlphaFromOpacity(_alpha),
        super.paint,
        oldLayer: layer is OpacityLayer ? layer as OpacityLayer : null,
      );
      return;
    }
    final l = _light;
    final r = math.pow(l, 0.6).toDouble(), b = math.pow(l, 1.7).toDouble();
    layer = context.pushColorFilter(
      offset,
      ColorFilter.matrix([
        r, 0, 0, 0, 0, //
        0, l, 0, 0, 0,
        0, 0, b, 0, 0,
        0, 0, 0, _alpha, 0,
      ]),
      super.paint,
      oldLayer: layer is ColorFilterLayer ? layer as ColorFilterLayer : null,
    );
  }
}

/// One screen of an [AnimatedSwitcher]: the incoming screen is lit from
/// dark, the outgoing one is put out (it darkens, fades, and takes no more
/// input or focus). [fadeIn]: the night falls first (a screen opening over
/// the bare game); otherwise it is already there because another screen is
/// leaving. [kindle]: the content is lit out of the dark (screens with
/// their own reveal, like the level-up, turn it off). Simple animations
/// make all of it a quick fade.
class Emerge extends StatelessWidget {
  final Animation<double> animation;
  final bool fadeIn, kindle;
  final Widget child;
  const Emerge({super.key, required this.animation, this.fadeIn = false, this.kindle = true, required this.child});

  static double _at(double t, double from, double to, Curve curve) => curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final simple = Nf.simple(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value;
        final out = animation.status == AnimationStatus.reverse || animation.status == AnimationStatus.dismissed;
        final double light, alpha;
        if (simple) {
          (light, alpha) = (1, out ? t : Curves.easeOut.transform(t));
        } else if (out) {
          (light, alpha) = (t, Curves.easeIn.transform(t));
        } else {
          light = kindle ? (fadeIn ? _at(t, 0.12, 1, Curves.easeOutCubic) : 0.06 + 0.94 * _at(t, 0, 1, Curves.easeOutCubic)) : 1;
          alpha = fadeIn ? _at(t, 0, 0.4, Curves.easeOut) : 1;
        }
        return IgnorePointer(
          ignoring: out,
          child: ExcludeFocus(
            excluding: out,
            child: Kindled(light: light, alpha: alpha, child: child),
          ),
        );
      },
      child: RepaintBoundary(child: child),
    );
  }
}

// ---------------------------------------------------------------- buttons

enum BtnKind { normal, primary, success }

enum BtnSize { sm, md, lg }

/// An iron plate button; [BtnKind.primary] (and `success`) burns with ember
/// light. Hover kindles it, pressing seats the plate, firing flares it;
/// keyboard focus lights the rim and sets a flame on each side.
class NfButton extends StatefulWidget {
  final String label;
  final Widget? sub;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final BtnSize size;
  final bool expand;
  final double? minWidth;
  final bool autofocus;

  const NfButton(
    this.label, {
    super.key,
    this.onPressed,
    this.kind = BtnKind.normal,
    this.size = BtnSize.md,
    this.sub,
    this.expand = false,
    this.minWidth,
    this.autofocus = false,
  });

  @override
  State<NfButton> createState() => _NfButtonState();
}

class _NfButtonState extends State<NfButton> with TickerProviderStateMixin, IronMotion<NfButton> {
  static const _shade = BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.45), blurRadius: 12, offset: Offset(0, 4));

  @override
  bool get kindles => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final enabled = kindles;
    final ember = w.kind != BtnKind.normal;
    final (double h, double pad, double fs, double cut) = switch (w.size) {
      BtnSize.sm => (36.0, Nf.s4, 17.0, 5.0),
      BtnSize.md => (46.0, Nf.s5, 20.0, 7.0),
      BtnSize.lg => (56.0, Nf.s6, 24.0, 9.0),
    };
    Widget plate(BuildContext context, Widget? _) {
      final k = heat.value, f = flare.value, fo = focusHeat.value, sk = seat.value;
      final (List<Color> colors, Color border, Color ink, List<BoxShadow> shadow) = ember
          ? (
              [
                Color.lerp(const Color(0xff9e3921), const Color(0xffc95426), k)!,
                Color.lerp(const Color(0xff50151b), const Color(0xff731f17), k)!,
              ],
              Color.lerp(const Color(0xffd98a52), Nf.emberHot, k)!,
              const Color(0xfffff1de),
              Nf.emberGlow(0.8 + 0.45 * k + 0.9 * f),
            )
          : (
              [
                Color.lerp(const Color(0xff302935), const Color(0xff332729), k)!,
                Color.lerp(const Color(0xff141119), const Color(0xff1b1517), k)!,
              ],
              Color.lerp(Nf.line, const Color(0xff9a6a48), math.min(1.0, k + f))!,
              Color.lerp(Nf.text, Nf.emberHot, k)!,
              [
                // a seated plate sits on its shadow
                if (!Nf.lite) BoxShadow(color: _shade.color, blurRadius: 12 - 6 * sk, offset: Offset(0, 4 - 2.5 * sk)),
                if (k + f > 0.01) ...Nf.emberGlow(0.5 * k + 0.9 * f),
              ],
            );
      Widget label = Text(
        w.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Nf.display(size: fs, weight: FontWeight.w700, color: ink, spacing: 0.3).copyWith(
          height: 1.1,
          shadows: const [Shadow(color: Color.fromRGBO(0, 0, 0, 0.6), offset: Offset(0, 1), blurRadius: 2)],
        ),
      );
      if (w.sub != null) label = Column(mainAxisSize: MainAxisSize.min, children: [label, const SizedBox(height: 2), w.sub!]);
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(0, 1.5 * sk),
            child: CustomPaint(
              foregroundPainter: _Rim(cut, accent: ember ? Nf.emberHot : null),
              child: Container(
                constraints: BoxConstraints(minHeight: w.sub != null ? 64 : h, minWidth: w.minWidth ?? 0),
                width: w.expand ? double.infinity : null,
                padding: EdgeInsets.symmetric(horizontal: pad),
                decoration: ShapeDecoration(
                  shape: Nf.chamfer(cut, color: Color.lerp(border, Nf.emberHot, fo)!, width: 1 + fo),
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
                  shadows: shadow,
                ),
                // shrink-wraps the label (an aligned Container would fill the row)
                child: Center(
                  widthFactor: w.expand ? null : 1,
                  heightFactor: 1,
                  child: Opacity(opacity: enabled ? 1 : 0.45, child: label),
                ),
              ),
            ),
          ),
          if (fo > 0) ...[
            Positioned(left: -16, child: FlameMark(size: 14, heat: fo)),
            Positioned(right: -16, child: FlameMark(size: 14, heat: fo)),
          ],
        ],
      );
    }

    return FocusableActionDetector(
      enabled: enabled,
      autofocus: w.autofocus,
      mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowHoverHighlight: hoverChanged,
      onShowFocusHighlight: focusChanged,
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(w.onPressed))},
      child: GestureDetector(
        onTapDown: enabled ? (_) => pressChanged(true) : null,
        onTapCancel: () => pressChanged(false),
        onTapUp: (_) => pressChanged(false),
        onTap: enabled ? () => fire(w.onPressed) : null,
        child: RepaintBoundary(
          child: AnimatedBuilder(animation: motion, builder: plate),
        ),
      ),
    );
  }
}

/// A title-screen menu line: a word in the display face over a brush stroke
/// that is there from the start for the [primary] action and catches on
/// hover or focus for the others.
class MenuEntry extends StatefulWidget {
  final String label;
  final String? sub;
  final VoidCallback onPressed;
  final bool primary;
  final bool autofocus;
  final double size;

  /// A small mark after the label (the unread patch notes seal).
  final Widget? badge;

  const MenuEntry(
    this.label, {
    super.key,
    required this.onPressed,
    this.primary = false,
    this.autofocus = false,
    this.size = 30,
    this.sub,
    this.badge,
  });

  @override
  State<MenuEntry> createState() => _MenuEntryState();
}

class _MenuEntryState extends State<MenuEntry> with TickerProviderStateMixin, IronMotion<MenuEntry> {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    Widget entry(BuildContext context, Widget? _) {
      final k = heat.value;
      return Transform.translate(
        offset: Offset(0, 1.5 * seat.value),
        child: CustomPaint(
          painter: _InkStroke(rag: w.size * 0.8, cold: w.primary ? 1 : 0, heat: k, flare: flare.value, focus: focusHeat.value),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: w.size * 0.6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      w.label,
                      style: Nf.display(size: w.size, weight: FontWeight.w700, color: Color.lerp(Nf.text, const Color(0xfffff4dc), k)!, spacing: 0.4)
                          .copyWith(height: 1.1, shadows: const [Shadow(color: Color(0xff0b0910), offset: Offset(0, 2))]),
                    ),
                    if (w.badge != null) ...[const SizedBox(width: Nf.s2), w.badge!],
                  ],
                ),
                if (w.sub != null)
                  Text(
                    w.sub!,
                    style: Nf.ui(size: Nf.fsSm, color: Nf.text, spacing: 0.2).copyWith(fontFeatures: Nf.tabular),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return FocusableActionDetector(
      autofocus: w.autofocus,
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: hoverChanged,
      onShowFocusHighlight: focusChanged,
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(w.onPressed))},
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => pressChanged(true),
        onTapCancel: () => pressChanged(false),
        onTapUp: (_) => pressChanged(false),
        onTap: () => fire(w.onPressed),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: w.sub == null ? math.max(44, w.size * 1.55) : w.size * 1.4 + 26),
          child: RepaintBoundary(
            child: AnimatedBuilder(animation: motion, builder: entry),
          ),
        ),
      ),
    );
  }
}

/// A dry brush dragged once behind a menu entry: ragged at the far end, split
/// by the bristles. [cold] is the resting stroke of the primary entry; [heat]
/// brightens it, [focus] inks its edge for the keyboard.
class _InkStroke extends CustomPainter {
  /// Length of the ragged ends.
  final double rag;
  final double cold, heat, flare, focus;
  const _InkStroke({required this.rag, required this.cold, required this.heat, required this.flare, required this.focus});

  @override
  void paint(Canvas canvas, Size s) {
    final a = math.max(cold, heat);
    if (a < 0.01) return;
    final w = s.width, h = s.height, e = rag;
    final stroke = Path()
      ..moveTo(-e * 0.1, h * 0.3)
      ..lineTo(e * 0.25, h * 0.12)
      ..quadraticBezierTo(w * 0.5, h * 0.01, w + e * 0.1, h * 0.09)
      ..lineTo(w + e * 0.85, h * 0.05)
      ..lineTo(w + e * 0.4, h * 0.24)
      ..lineTo(w + e * 1.15, h * 0.3)
      ..lineTo(w + e * 0.5, h * 0.44)
      ..lineTo(w + e * 0.95, h * 0.56)
      ..lineTo(w + e * 0.3, h * 0.66)
      ..lineTo(w + e * 0.6, h * 0.82)
      ..lineTo(w, h * 0.88)
      ..quadraticBezierTo(w * 0.45, h * 0.99, e * 0.1, h * 0.9)
      ..lineTo(-e * 0.35, h * 0.8)
      ..lineTo(e * 0.02, h * 0.62)
      ..lineTo(-e * 0.45, h * 0.5)
      ..close();
    final base = Color.lerp(const Color(0xff74210f), const Color(0xffb53c16), math.min(1, heat + flare))!;
    canvas.drawPath(stroke, Paint()..color = base.withValues(alpha: a));
    final bristle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.5
      ..color = Color.fromRGBO(11, 9, 16, 0.38 * a);
    for (final (y, x0, x1) in const [(0.22, 0.5, 1.0), (0.4, 0.72, 1.06), (0.74, 0.35, 0.98), (0.6, 0.84, 1.04), (0.82, 0.05, 0.3)]) {
      canvas.drawLine(Offset(w * x0, h * y), Offset(w * x1, h * (y - 0.015)), bristle);
    }
    if (focus > 0.01) {
      canvas.drawPath(
        stroke,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2
          ..color = Nf.emberHot.withValues(alpha: focus),
      );
    }
  }

  @override
  bool shouldRepaint(_InkStroke old) => old.rag != rag || old.cold != cold || old.heat != heat || old.flare != flare || old.focus != focus;
}

// ------------------------------------------------------------------ text bits

/// A section head: a small line of the display face in ash.
class NfLabel extends StatelessWidget {
  final String text;
  final Color color;
  const NfLabel(this.text, {super.key, this.color = Nf.muted});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Nf.display(size: Nf.fsMd, weight: FontWeight.w700, color: color, spacing: 0.3).copyWith(height: 1.2),
  );
}

/// A keyboard key: a small iron keycap.
class Kbd extends StatelessWidget {
  final String text;
  const Kbd(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 24),
    padding: const EdgeInsets.fromLTRB(7, 1, 7, 3),
    decoration: ShapeDecoration(
      shape: Nf.chamfer(Nf.rSm, color: const Color(0xff4a3b32)),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xff2a2224), Color(0xff161214)],
      ),
      shadows: const [BoxShadow(color: Color(0xff070506), offset: Offset(0, 2))],
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: Nf.ui(size: 13, weight: FontWeight.w700, color: Nf.text),
    ),
  );
}

/// A screen title in the display face over a flame ornament.
class ScreenTitle extends StatelessWidget {
  final String text;
  final Color color;
  final List<Shadow>? glow;
  const ScreenTitle(this.text, {super.key, this.color = Nf.text, this.glow});

  static const emberGlow = [Shadow(color: Color.fromRGBO(255, 110, 30, 0.45), blurRadius: 26, offset: Offset(0, 4))];

  /// Soul light: experience and level-ups.
  static const blueGlow = [Shadow(color: Color.fromRGBO(110, 170, 255, 0.75), blurRadius: 24)];

  /// Blood: death.
  static const redGlow = [Shadow(color: Color.fromRGBO(200, 20, 40, 0.85), blurRadius: 26)];

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final size = compact ? Nf.fsTitleCompact : Nf.fsTitle(MediaQuery.sizeOf(context).width);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: Nf.display(size: size, spacing: size * 0.02, color: color).copyWith(
            height: 1.05,
            shadows: [
              const Shadow(color: Color.fromRGBO(0, 0, 0, 0.9), offset: Offset(0, 3), blurRadius: 6),
              ...(glow ?? emberGlow),
            ],
          ),
        ),
        SizedBox(height: compact ? 2 : Nf.s1),
        Ornament(width: compact ? 180 : 240),
      ],
    );
  }
}

/// Two tapering iron blades and a flame burning between them: the title
/// divider.
class Ornament extends StatelessWidget {
  final double width;
  const Ornament({super.key, this.width = 240});

  static const _flame = 15.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 18,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(child: CustomPaint(painter: _Ornament())),
        // stands on the blades' line (see _Ornament)
        Positioned(
          left: width / 2 - _flame * 0.33,
          top: 18 / 2 + 2 + 6 - _flame,
          child: const FlameMark(size: _flame, ambient: true),
        ),
      ],
    ),
  );
}

class _Ornament extends CustomPainter {
  const _Ornament();

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2, cy = s.height / 2 + 2;
    final blade = Paint()..color = const Color(0xb39a7458);
    final stud = Paint()..color = const Color(0xccb98a62);
    for (final dir in [-1.0, 1.0]) {
      final x0 = cx + dir * 13, x1 = cx + dir * (s.width / 2 - 2);
      c.drawPath(
        Path()
          ..moveTo(x0, cy - 1.4)
          ..lineTo(x1, cy)
          ..lineTo(x0, cy + 1.4)
          ..close(),
        blade,
      );
      final sx = cx + dir * 20;
      c.drawPath(
        Path()
          ..moveTo(sx, cy - 3.2)
          ..lineTo(sx + 3.2, cy)
          ..lineTo(sx, cy + 3.2)
          ..lineTo(sx - 3.2, cy)
          ..close(),
        stud,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// A small ember flame: focus marks, the title ornament. It is alive: the
/// tip sways and the height breathes. [heat] grows it out of a coal (0 draws
/// nothing); it holds still under reduced motion and with simple
/// animations. An [ambient] flame (one
/// that burns without anyone touching anything) also holds still on phones,
/// so a paused game doesn't keep drawing frames.
class FlameMark extends StatefulWidget {
  final double size;
  final double heat;
  final bool ambient;
  const FlameMark({super.key, this.size = 14, this.heat = 1, this.ambient = false});

  @override
  State<FlameMark> createState() => _FlameMarkState();
}

class _FlameMarkState extends State<FlameMark> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((d) => _t.value = _phase + d.inMicroseconds / 1e6);
  final _t = ValueNotifier<double>(0);
  // flames side by side don't flicker in step
  late final double _phase = (identityHashCode(this) % 997) / 97;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Nf.still(context) || Nf.simple(context);
    _sync();
  }

  @override
  void didUpdateWidget(FlameMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final run = widget.heat > 0 && !_still && !(widget.ambient && Nf.lite);
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size(widget.size * 0.66, widget.size), painter: _Flame(widget.size, widget.heat, _t)),
  );
}

class _Flame extends CustomPainter {
  final double h, heat;
  final ValueNotifier<double> t;
  _Flame(this.h, this.heat, this.t) : super(repaint: t);

  @override
  void paint(Canvas c, Size s) => _paintFlame(c, Offset(s.width / 2, s.height), h, t: t.value, heat: heat);

  @override
  bool shouldRepaint(_Flame old) => old.h != h || old.heat != heat || old.t != t;
}

/// A flame [h] tall standing on [base] (bottom centre), at time [t] of its
/// flicker, grown to [heat].
void _paintFlame(Canvas c, Offset base, double h, {double t = 0, double heat = 1}) {
  if (heat <= 0.01) return;
  // breathing height, a swaying tip and a pulsing core; sums of unrelated
  // sines never quite repeat
  final breath = 1 + 0.07 * math.sin(t * 9.1) + 0.04 * math.sin(t * 15.7 + 1.3);
  final sway = 0.11 * math.sin(t * 5.3) + 0.06 * math.sin(t * 12.9 + 0.7);
  h *= (0.3 + 0.7 * heat) * breath;
  final w = h * 0.62 * (0.75 + 0.25 * heat);
  final a = math.min(1.0, heat * 1.6);
  Path drop(double k, double lean) {
    final hw = w * k / 2, hh = h * k;
    final x = base.dx, y = base.dy, l = lean * hw * 2;
    return Path()
      ..moveTo(x, y)
      ..cubicTo(x - hw * 1.15, y, x - hw * 1.05 + l * 0.3, y - hh * 0.5, x - hw * 0.3 + l * 0.7, y - hh * 0.72)
      ..cubicTo(x - hw * 0.05 + l * 0.8, y - hh * 0.82, x + hw * 0.05 + l, y - hh * 0.9, x + hw * 0.15 + l, y - hh)
      ..cubicTo(x + hw * 0.75 + l * 0.7, y - hh * 0.72, x + hw * 1.2 + l * 0.3, y - hh * 0.4, x + hw * 0.95, y - hh * 0.18)
      ..cubicTo(x + hw * 0.8, y - hh * 0.02, x + hw * 0.4, y, x, y)
      ..close();
  }

  final rect = Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h);
  c.drawPath(
    drop(1, sway),
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          Nf.emberHot.withValues(alpha: a),
          Nf.ember.withValues(alpha: a),
          const Color(0x00c2410c),
        ],
        stops: const [0, 0.55, 1],
      ).createShader(rect),
  );
  c.drawPath(drop(0.48 + 0.05 * math.sin(t * 13.3 + 2.1), sway * 0.6), Paint()..color = const Color(0xfffff0cf).withValues(alpha: a));
}

/// A full-screen layer: centred content that scrolls when taller than the
/// screen, under the night closing in from the edges. Overlays don't blur
/// the game themselves: the game view bakes the blur into its frozen frame.
class ScreenLayer extends StatelessWidget {
  final List<Widget> children;
  final bool overlay;
  final bool dim;
  final double gap;

  /// Positioned widgets over the layer (corner links, the volume).
  final List<Widget> corners;

  const ScreenLayer({super.key, required this.children, this.overlay = false, this.dim = true, this.gap = Nf.s5, this.corners = const []});

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final gap = compact ? math.min(this.gap, Nf.s3) : this.gap;
    final pad = compact ? Nf.s2 : Nf.s4;
    final bg = overlay
        ? Nf.veil
        // over the title scene: the same picture stays in view, only darker
        : const LinearGradient(colors: [Nf.scrim, Nf.scrim]);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: dim ? bg : null),
      child: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: Nf.s4, vertical: pad),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - pad * 2)),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ...corners,
          ],
        ),
      ),
    );
  }
}

/// A square iron button with an icon (volume, winter scenery).
class IronIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool selected;

  /// Ink and rim while [selected].
  final Color selectedColor;

  const IronIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.selectedColor = Nf.ember,
  });

  @override
  State<IronIconButton> createState() => _IronIconButtonState();
}

class _IronIconButtonState extends State<IronIconButton> with TickerProviderStateMixin, IronMotion<IronIconButton> {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Tooltip(
      message: w.tooltip,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: hoverChanged,
        onShowFocusHighlight: focusChanged,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(w.onPressed))},
        child: Semantics(
          button: true,
          selected: w.selected,
          label: w.tooltip,
          child: GestureDetector(
            onTapDown: (_) => pressChanged(true),
            onTapCancel: () => pressChanged(false),
            onTapUp: (_) => pressChanged(false),
            onTap: () => fire(w.onPressed),
            child: AnimatedBuilder(
              animation: motion,
              builder: (context, _) {
                final k = heat.value, f = flare.value;
                final ink = w.selected ? w.selectedColor : Color.lerp(Nf.muted, Nf.emberHot, math.min(1.0, k + f))!;
                return Transform.translate(
                  offset: Offset(0, 1.5 * seat.value),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: ironKnob(heat: k, flare: f, focus: focusHeat.value, rim: w.selected ? Nf.mix(w.selectedColor, 0.7) : null),
                    child: Icon(w.icon, size: 21, color: ink),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The small iron plate behind corner controls (volume, winter toggle),
/// warmed by [heat] (hover), [flare] (just pressed) and [focus] (keyboard).
ShapeDecoration ironKnob({double heat = 0, double flare = 0, double focus = 0, Color? rim}) => ShapeDecoration(
  shape: Nf.chamfer(
    Nf.rMd,
    color: Color.lerp(rim ?? Color.lerp(Nf.line, const Color(0xff8a5f42), heat)!, Nf.emberHot, math.max(focus, flare))!,
    width: 1 + focus,
  ),
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color.lerp(const Color(0xf2241d1f), const Color(0xff302527), heat)!,
      Color.lerp(const Color(0xf2141012), const Color(0xff1a1416), heat)!,
    ],
  ),
  shadows: [
    if (!Nf.lite) const BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.45), blurRadius: 12, offset: Offset(0, 4)),
    if (flare > 0.01) ...Nf.emberGlow(0.7 * flare),
  ],
);

/// A labelled meter: [value] against the largest of its kind ([max]).
class StatBar extends StatelessWidget {
  final String label;
  final double value, max;
  final Color color;

  /// Shown instead of the raw value.
  final String? text;
  final double labelWidth;
  final String Function(double v) format;

  const StatBar(this.label, this.value, this.max, this.color, {super.key, this.text, this.labelWidth = 64, required this.format});

  @override
  Widget build(BuildContext context) {
    final k = max > 0 ? math.max(0.04, value / max).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              style: Nf.display(size: 15, weight: FontWeight.w500, color: Nf.muted),
            ),
          ),
          Expanded(
            child: Container(
              height: 8,
              alignment: Alignment.centerLeft,
              decoration: ShapeDecoration(
                color: const Color(0xff0a0709),
                shape: Nf.chamfer(2, color: const Color(0xff2e2521)),
              ),
              padding: const EdgeInsets.all(1.5),
              child: FractionallySizedBox(
                widthFactor: k,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: Nf.chamfer(1.5, color: Colors.transparent, width: 0),
                    gradient: LinearGradient(colors: [Nf.mix(color, 0.45), color]),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              text ?? format(value),
              textAlign: TextAlign.right,
              style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w700).copyWith(fontFeatures: Nf.tabular),
            ),
          ),
        ],
      ),
    );
  }
}
