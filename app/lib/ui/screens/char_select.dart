// Character select: a roster of hero medallions over the chosen hero's
// dossier, and Play. Tapping a medallion chooses that hero, tapping the
// chosen one again (or Enter on it) starts the run.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart' show cssColor;
import '../canvas_view.dart';
import '../theme.dart';

class CharSelect extends StatefulWidget {
  final void Function(String id) onPick;
  final VoidCallback onBack;

  /// The hero chosen when the screen opens (the last one played).
  final String? initial;
  const CharSelect({super.key, required this.onPick, required this.onBack, this.initial});

  @override
  State<CharSelect> createState() => _CharSelectState();
}

class _CharSelectState extends State<CharSelect> {
  late String _id = characterIds.contains(widget.initial) ? widget.initial! : characterIds[0];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = Nf.compact(context);
    final room = size.width - MediaQuery.paddingOf(context).horizontal - Nf.s4 * 2;
    final w = room.clamp(0.0, compact ? 760.0 : 860.0);
    final n = characterIds.length;
    // one row of medallions where they fit, otherwise two even rows
    final perRow = w / n >= 76 ? n : (n / 2).ceil();
    final gap = compact ? Nf.s2 : Nf.s3;
    final tileW = math.min(compact ? 200.0 : 116.0, (w - gap * (perRow - 1)) / perRow);
    final stacked = w < 560;
    Widget tile(int i) => SizedBox(
      width: tileW,
      child: HeroMedallion(
        characterIds[i],
        selected: characterIds[i] == _id,
        compact: compact,
        autofocus: characterIds[i] == _id,
        onSelect: () => setState(() => _id = characterIds[i]),
        onPick: () => widget.onPick(characterIds[i]),
      ),
    );
    final roster = Wrap(alignment: WrapAlignment.center, spacing: gap, runSpacing: gap, children: [for (var i = 0; i < n; i++) tile(i)]);
    final play = NfButton(
      'Play',
      kind: BtnKind.primary,
      size: BtnSize.lg,
      minWidth: compact ? 140 : 200,
      onPressed: () => widget.onPick(_id),
    );
    final back = NfButton('Back', size: compact ? BtnSize.sm : BtnSize.md, onPressed: widget.onBack);
    final dossier = _Dossier(_id, key: ValueKey(_id), compact: compact, stacked: stacked);
    if (compact) {
      return ScreenLayer(
        children: [
          SizedBox(
            width: w,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const ScreenTitle('Choose your hero'),
                Align(alignment: Alignment.centerLeft, child: back),
              ],
            ),
          ),
          SizedBox(width: w, child: roster),
          SizedBox(
            width: w,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: dossier),
                  const SizedBox(width: Nf.s3),
                  Center(child: play),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return ScreenLayer(
      gap: Nf.s4,
      children: [
        const ScreenTitle('Choose your hero'),
        SizedBox(width: w, child: roster),
        SizedBox(width: w, child: dossier),
        Wrap(
          spacing: Nf.s4,
          runSpacing: Nf.s3,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [back, play],
        ),
      ],
    );
  }
}

/// A hero in the roster: portrait over the name on a small iron plate.
class HeroMedallion extends StatefulWidget {
  final String id;
  final bool selected, compact, autofocus;
  final VoidCallback onSelect, onPick;
  const HeroMedallion(
    this.id, {
    super.key,
    required this.selected,
    required this.compact,
    required this.autofocus,
    required this.onSelect,
    required this.onPick,
  });

  @override
  State<HeroMedallion> createState() => _HeroMedallionState();
}

class _HeroMedallionState extends State<HeroMedallion> with TickerProviderStateMixin, IronMotion<HeroMedallion> {
  @override
  void didUpdateWidget(HeroMedallion old) {
    super.didUpdateWidget(old);
    // chosen by keyboard focus or by a tap: the medallion flares as it takes the light
    if (widget.selected && !old.selected) fire(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = characterDefs[widget.id]!;
    final accent = cssColor(c.accent);
    final sel = widget.selected;
    final portrait = widget.compact ? 46.0 : 64.0;
    // the chosen hero burns steadily; hover and focus kindle the others
    final plate = AnimatedBuilder(
      animation: motion,
      builder: (context, child) {
        final k = heat.value, f = flare.value, fo = focusHeat.value;
        final lit = sel ? 1.0 : k;
        final rim = sel ? Nf.ember : Color.lerp(Nf.line, const Color(0xff8a5f42), k)!;
        return Transform.translate(
          offset: Offset(0, 1.5 * seat.value),
          child: Container(
            padding: EdgeInsets.fromLTRB(Nf.s1, widget.compact ? 2 : Nf.s1, Nf.s1, widget.compact ? Nf.s1 : Nf.s2),
            decoration: ShapeDecoration(
              shape: Nf.chamfer(Nf.rMd, color: Color.lerp(rim, Nf.emberHot, math.max(fo, f))!, width: sel || fo > 0 ? 1.5 : 1),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: sel
                    ? [Color.lerp(Nf.surfaceTop, accent, 0.19 + 0.17 * f)!, Nf.surfaceBottom]
                    : const [Nf.surfaceTop, Nf.surfaceBottom],
              ),
              shadows: sel || f > 0.01 ? Nf.emberGlow(0.7 + 0.9 * f) : null,
            ),
            child: Column(
              children: [
                Opacity(opacity: 0.72 + 0.28 * lit, child: child),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    c.name,
                    maxLines: 1,
                    style: Nf.display(
                      size: widget.compact ? 15 : 17,
                      color: sel ? Color.lerp(accent, Colors.white, 0.3)! : Color.lerp(Nf.muted, Nf.text, k)!,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: HeroPortrait(widget.id, size: portrait),
    );
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: hoverChanged,
      onShowFocusHighlight: focusChanged,
      // moving the keyboard focus through the roster chooses as it goes
      onFocusChange: (f) {
        if (f && !sel) widget.onSelect();
      },
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(widget.onPick))},
      child: GestureDetector(
        onTapDown: (_) => pressChanged(true),
        onTapCancel: () => pressChanged(false),
        onTapUp: (_) => pressChanged(false),
        onTap: sel ? () => fire(widget.onPick) : widget.onSelect,
        child: RepaintBoundary(child: plate),
      ),
    );
  }
}

/// The chosen hero: portrait on a lit pedestal, name, title, stats,
/// weapon, passive and ability.
class _Dossier extends StatelessWidget {
  final String id;
  final bool compact, stacked;
  const _Dossier(this.id, {super.key, required this.compact, required this.stacked});

  @override
  Widget build(BuildContext context) {
    final c = characterDefs[id]!;
    final w = weaponDefs[c.weapon]!;
    final accent = cssColor(c.accent);
    final heroes = characterDefs.values;
    final maxHp = heroes.map((h) => h.hp).reduce(math.max), maxSpeed = heroes.map((h) => h.speed).reduce(math.max);
    final line = Nf.ui(size: compact ? Nf.fsSm : Nf.fsMd, height: 1.35);
    final key = Nf.display(size: compact ? 15 : 17, weight: FontWeight.w500, color: Nf.muted);
    final gap = compact ? Nf.s1 : Nf.s2;
    final name = Text(
      c.name,
      style: Nf.display(size: compact ? 26 : 38, color: Color.lerp(accent, Colors.white, 0.35)!).copyWith(height: 1),
    );
    final title = Text(
      c.title,
      style: Nf.display(size: compact ? 15 : 19, weight: FontWeight.w500, color: Nf.muted),
    );
    final stats = compact
        ? Text.rich(
            TextSpan(
              style: line,
              children: [
                TextSpan(text: 'Health ', style: key),
                TextSpan(
                  text: '${jsNum(c.hp)}    ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: 'Speed ', style: key),
                TextSpan(
                  text: jsNum(c.speed),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: '    Weapon ', style: key),
                TextSpan(
                  text: w.icon,
                  style: TextStyle(color: cssColor(w.color)),
                ),
                TextSpan(text: ' ${w.name}'),
              ],
            ),
          )
        : Column(
            children: [
              StatBar('Health', c.hp, maxHp, Nf.red, format: jsNum, labelWidth: 70),
              StatBar('Speed', c.speed, maxSpeed, accent, format: jsNum, labelWidth: 70),
            ],
          );
    final weapon = Text.rich(
      TextSpan(
        style: line,
        children: [
          TextSpan(text: 'Weapon  ', style: key),
          TextSpan(
            text: w.icon,
            style: TextStyle(color: cssColor(w.color)),
          ),
          TextSpan(
            text: ' ${w.name}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    final passive = Text.rich(
      TextSpan(
        style: line,
        children: [
          TextSpan(text: 'Passive  ', style: key),
          TextSpan(text: c.passive),
        ],
      ),
    );
    final ability = Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: compact ? Nf.s2 : Nf.s3, vertical: compact ? Nf.s1 : Nf.s2),
      decoration: ShapeDecoration(
        color: Nf.well,
        shape: Nf.chamfer(Nf.rMd, color: Nf.mix(accent, 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: c.ability.name,
                  style: Nf.display(size: compact ? 17 : 20, color: accent),
                ),
                TextSpan(
                  text: '   ${jsNum(c.ability.cd)} s cooldown',
                  style: Nf.ui(size: Nf.fsSm, color: Nf.muted),
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 0 : 2),
          Text(c.ability.desc, style: line),
        ],
      ),
    );
    final info = Column(
      crossAxisAlignment: stacked ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact) ...[name, const SizedBox(height: 2), title, SizedBox(height: Nf.s3)],
        stats,
        if (!compact) ...[SizedBox(height: gap), weapon],
        SizedBox(height: gap),
        passive,
        SizedBox(height: compact ? Nf.s2 : Nf.s3),
        ability,
      ],
    );
    final pedestal = _Pedestal(id: id, accent: accent, size: compact ? 76 : (stacked ? 132 : 168));
    final Widget body;
    if (compact) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(children: [pedestal, name, title]),
          const SizedBox(width: Nf.s3),
          Expanded(child: info),
        ],
      );
    } else if (stacked) {
      body = Column(children: [pedestal, info]);
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          pedestal,
          const SizedBox(width: Nf.s5),
          Expanded(child: info),
        ],
      );
    }
    // another hero is chosen: the iron frame stays, its contents are relit
    // from dark (and the pedestal's light flares up and settles)
    return Panel(
      accent: accent,
      rivets: !compact,
      padding: EdgeInsets.all(compact ? Nf.s3 : Nf.s5),
      // simple animations: a short fade instead of the relight
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: Nf.still(context) ? 1 : 0, end: 1),
        duration: Duration(milliseconds: Nf.simple(context) ? 150 : 340),
        curve: Curves.easeOutCubic,
        builder: (context, k, child) =>
            Nf.simple(context) ? Kindled(alpha: 0.4 + 0.6 * k, child: child) : Kindled(light: 0.3 + 0.7 * k, child: child),
        child: RepaintBoundary(child: body),
      ),
    );
  }
}

/// The hero standing in a pool of their own colour on a dark stone disc.
class _Pedestal extends StatelessWidget {
  final String id;
  final Color accent;
  final double size;
  const _Pedestal({required this.id, required this.accent, required this.size});

  // a new hero steps onto the stone: their light flares and settles
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: Nf.still(context) || Nf.simple(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 700),
        builder: (context, k, child) => CustomPaint(painter: _PedestalPainter(accent, math.sin(math.pi * math.sqrt(k))), child: child),
        child: Center(child: HeroPortrait(id, size: size)),
      ),
    ),
  );
}

class _PedestalPainter extends CustomPainter {
  final Color accent;
  final double flare;
  const _PedestalPainter(this.accent, this.flare);

  @override
  void paint(Canvas c, Size s) {
    final halo = Offset(s.width / 2, s.height * 0.52);
    final r = s.width * 0.5 * (1 + 0.1 * flare);
    c.drawCircle(
      halo,
      r,
      Paint()
        ..shader = RadialGradient(colors: [Nf.mix(accent, 0.26 + 0.34 * flare), accent.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: halo, radius: r)),
    );
    // A pointed chapel window behind the hero, cut into the same stone as the plinth.
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..color = Nf.mix(accent, 0.36 + 0.28 * flare);
    final cx = s.width * 32 / 72;
    final unit = s.width / 168;
    c.save();
    c.translate(cx, 0);
    c.scale(unit);
    for (final dx in [-1.0, 1.0]) {
      c.save();
      c.scale(dx, 1);
      for (final inset in [0.0, 6.0]) {
        final x = 56 - inset;
        final arch = Path()
          ..moveTo(0, 2 + inset)
          ..quadraticBezierTo(x, 29 + inset, x, 70)
          ..lineTo(x, 143);
        c.drawPath(arch, frame..strokeWidth = inset == 0 ? 1.7 : 0.8);
      }
      for (final y in [70.0, 132.0]) {
        c.drawLine(Offset(46, y), Offset(61, y), frame..strokeWidth = 3);
      }
      c.restore();
    }
    c.restore();
    // the stone the portrait's own shadow falls on (HeroPortrait draws feet at 60/72 of its size)
    final disc = Rect.fromCenter(center: Offset(s.width * 32 / 72, s.height * 61 / 72), width: s.width * 0.62, height: s.height * 0.17);
    c.drawOval(disc, Paint()..color = const Color(0xff17120f));
    c.drawOval(
      disc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Nf.mix(accent, 0.45 + 0.4 * flare),
    );
  }

  @override
  bool shouldRepaint(_PedestalPainter old) => old.accent != accent || old.flare != flare;
}
