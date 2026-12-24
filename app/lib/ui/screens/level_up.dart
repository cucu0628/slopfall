// Level-up / evolution choice cards.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart' show cssColor;
import '../icon_glyph.dart';
import '../theme.dart';

class OptionView {
  final String icon, color, name, tag, desc, evo, rarity;
  final bool isNew;
  const OptionView(this.icon, this.color, this.name, this.tag, this.isNew, this.desc, this.evo, [this.rarity = '']);
}

OptionView optionView(UpgradeOption o, String charId) {
  switch (o.kind) {
    case 'weapon':
      final d = weaponDefs[o.id]!;
      final paths = d.evos.map((e) => '${e.name} (${perkDefs[e.perk]!.name})').join(' or ');
      final evo = d.unique
          ? 'Unique: takes no weapon slot'
          : o.level == maxWeaponLevel
              ? 'Max level! Open a chest to evolve: $paths'
              : (o.level == 1 ? 'Evolves into $paths' : '');
      return OptionView(d.icon, d.color, d.name, o.level == 1 ? (d.coop ? 'New co-op weapon' : 'New weapon') : 'Level ${o.level}', o.level == 1, levelDesc(d, o.level), evo);
    case 'perk':
      final d = perkDefs[o.id]!;
      final r = o.rarity >= 0 && o.rarity < rarities.length ? rarities[o.rarity] : rarities[0];
      return OptionView(d.icon, o.rarity > 0 ? r.color : d.color, d.name, o.level == 1 ? (d.coop ? 'New co-op perk' : 'New perk') : 'Level ${o.level} of ${d.max}', o.level == 1,
          d.desc(r.mul), '', o.rarity > 0 ? r.name : '');
    case 'ability':
      final c = characterDefs[charId]!;
      return OptionView('★', c.accent, c.ability.name, 'Ability ${o.level} of $abilityMaxLevel', false, c.ability.upgrade, '');
    case 'evo':
      final w = weaponDefs[o.id]!, e = w.evos[o.level];
      return OptionView(w.icon, '#dcae58', e.name, 'Evolves ${w.name}', true, e.desc, 'Requires ${perkDefs[e.perk]!.name} ✓');
    case 'bonus':
      final d = bonusDefs[o.id]!;
      return OptionView(d.icon, d.color, d.name, 'Bonus ×${o.level}', false, d.desc, '');
    default:
      return const OptionView('✚', '#6bff8f', 'Restore', 'Heal', false, 'Heal 50% of max HP', '');
  }
}

class LevelUpScreen extends StatelessWidget {
  final List<UpgradeOption> choices;
  final Player player;
  final bool touch;
  final void Function(int i) onChoose;

  /// A line under the cards (co-op: the run goes on meanwhile).
  final String? note;
  const LevelUpScreen({super.key, required this.choices, required this.player, required this.touch, required this.onChoose, this.note});

  @override
  Widget build(BuildContext context) {
    final evolving = choices.isNotEmpty && choices[0].kind == 'evo';
    final compact = Nf.compact(context);
    final cards = <_Card>[
      for (var i = 0; i < choices.length; i++)
        _Card(view: optionView(choices[i], player.charId), index: i, touch: touch, onTap: () => onChoose(i), autofocus: i == 0),
    ];
    // Evolution paths whose perk is missing are shown locked, so the choice is visible.
    if (evolving) {
      final w = weaponDefs[choices[0].id]!;
      for (var i = 0; i < w.evos.length; i++) {
        if (choices.any((o) => o.level == i)) continue;
        final e = w.evos[i];
        cards.add(_Card(
          view: OptionView('🔒', '#74675d', e.name, 'Locked', false, e.desc, 'Requires ${perkDefs[e.perk]!.name} perk'),
          index: cards.length,
          touch: touch,
          locked: true,
        ));
      }
    }
    return ScreenLayer(
      overlay: true,
      children: [
        ScreenTitle(evolving ? 'Choose an evolution' : 'Level up!', color: evolving ? const Color(0xfff3d9a4) : const Color(0xffd3e6ff), glow: evolving ? null : ScreenTitle.blueGlow),
        _CardRow(cards: cards),
        if (note != null) Text(note!, textAlign: TextAlign.center, style: Nf.ui(size: Nf.fsSm, color: Nf.soul)),
        if (touch && !compact)
          Text('Tap a card', style: Nf.ui(color: Nf.muted))
        else if (!touch)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 5,
            children: [
              Text('Press', style: Nf.ui(color: Nf.muted)),
              for (var i = 1; i <= choices.length; i++) Kbd('$i'),
              Text('or click', style: Nf.ui(color: Nf.muted)),
            ],
          ),
      ],
    );
  }
}

class _Card extends StatefulWidget {
  final OptionView view;
  final int index;
  final bool touch, locked, autofocus;
  final VoidCallback? onTap;
  /// In a row of equal-height cards: the key hint sits at the bottom.
  final bool stretch;
  final double width;
  const _Card({
    required this.view,
    required this.index,
    required this.touch,
    this.onTap,
    this.locked = false,
    this.autofocus = false,
    this.stretch = false,
    this.width = _cardW,
  });

  _Card sized({required bool stretch, required double width}) =>
      _Card(view: view, index: index, touch: touch, onTap: onTap, locked: locked, autofocus: autofocus, stretch: stretch, width: width);

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> with TickerProviderStateMixin, IronMotion<_Card> {
  AnimationController? _burn;
  late Animation<double> _front;
  bool _simple = false;

  @override
  bool get kindles => !widget.locked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_burn != null) return;
    // each card burns in a little after the one before it; simple: a quick
    // staggered fade
    _simple = Nf.simple(context);
    final i = widget.index.clamp(0, 3);
    final wait = Duration(milliseconds: _simple ? 40 * i : 90 + 110 * i);
    final run = Duration(milliseconds: _simple ? 200 : 620);
    final burn = _burn = AnimationController(vsync: this, duration: wait + run);
    _front = CurvedAnimation(parent: burn, curve: Interval(wait.inMicroseconds / burn.duration!.inMicroseconds, 1, curve: _simple ? Curves.easeOut : Curves.easeInOutSine));
    if (Nf.still(context)) {
      burn.value = 1;
    } else {
      burn.forward();
    }
  }

  @override
  void dispose() {
    _burn?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.view;
    final c = cssColor(v.color);
    // short screens (phones in landscape): a smaller icon and tighter text
    final compact = Nf.compact(context);
    final pad = compact ? Nf.s3 : Nf.s4, padTop = compact ? Nf.s3 : Nf.s5;
    final well = compact ? 42.0 : 70.0;
    final rare = v.rarity == 'Rare', epic = v.rarity == 'Epic';
    // the plate itself stays still; ember light on its rim answers hover and focus
    final Color? border = epic ? Nf.gold : (rare ? Nf.mix(c, 0.7) : null);
    final card = Panel(
      accent: c,
      width: widget.width,
      borderColor: border,
      glow: [if (epic) const BoxShadow(color: Color.fromRGBO(220, 174, 88, 0.35), blurRadius: 22)],
      padding: EdgeInsets.fromLTRB(pad, padTop, pad, pad),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 0 : 236 - Nf.s5 - Nf.s4),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          fit: widget.stretch ? StackFit.expand : StackFit.loose,
          children: [
            if (v.rarity.isNotEmpty)
              Positioned(
                top: -padTop + (compact ? 2 : Nf.s1),
                right: -pad + (compact ? Nf.s2 : Nf.s3),
                child: Text(v.rarity, style: Nf.display(size: compact ? 14 : 16, color: epic ? Nf.gold : c)),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: widget.stretch ? MainAxisSize.max : MainAxisSize.min,
              children: [
                const SizedBox(width: double.infinity),
                // the symbol sits in a ringed sigil, lit in its colour
                SizedBox(
                  width: well,
                  height: well,
                  child: CustomPaint(
                    painter: _Sigil(c, gold: epic || v.tag.startsWith('Evolves')),
                    child: Center(child: IconGlyph(v.icon, size: well * 0.5, color: c, shadows: [Shadow(color: c, blurRadius: compact ? 8 : 14)])),
                  ),
                ),
                SizedBox(height: compact ? Nf.s1 : Nf.s2),
                Text(v.name, textAlign: TextAlign.center, style: Nf.display(size: compact ? 18 : 23).copyWith(height: 1.1)),
                const SizedBox(height: 2),
                Text(v.tag, style: Nf.display(size: compact ? 14 : 16, weight: FontWeight.w500, color: v.isNew ? Nf.ember : Nf.muted)),
                SizedBox(height: compact ? Nf.s1 : Nf.s2),
                Text(v.desc, textAlign: TextAlign.center, style: Nf.ui(size: compact ? Nf.fsSm : 15, height: compact ? 1.25 : 1.4)),
                if (v.evo.isNotEmpty) ...[
                  SizedBox(height: compact ? Nf.s1 : Nf.s2),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.only(top: compact ? Nf.s1 : Nf.s2),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Nf.lineFaint))),
                    child: Text(v.evo, textAlign: TextAlign.center, style: Nf.ui(size: Nf.fsSm, height: compact ? 1.25 : 1.4, color: Nf.gold)),
                  ),
                ],
                if (!widget.touch && !widget.locked) ...[
                  if (widget.stretch) const Spacer(),
                  const SizedBox(height: Nf.s3),
                  Kbd('${widget.index + 1}'),
                ],
              ],
            ),
          ],
        ),
      ),
    );
    // the card is painted once into its own layer: the burn only clips it and
    // paints the edge over it, the rim light only paints over it
    final lit = EmberRim(heat: heat, flare: flare, focus: focusHeat, child: card);
    final anim = _simple ? _FadeIn(front: _front, child: lit) : _BurnIn(front: _front, seed: widget.index, child: lit);
    if (widget.locked) {
      return Opacity(
        opacity: 0.55,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            0.5, 0.35, 0.15, 0, 0, //
            0.2, 0.65, 0.15, 0, 0,
            0.2, 0.35, 0.45, 0, 0,
            0, 0, 0, 1, 0,
          ]),
          child: anim,
        ),
      );
    }
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: hoverChanged,
      onShowFocusHighlight: focusChanged,
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(widget.onTap))},
      child: GestureDetector(onTap: () => fire(widget.onTap), child: anim),
    );
  }
}

/// Simple animations: the card fades in rising a few pixels.
class _FadeIn extends StatelessWidget {
  final Animation<double> front;
  final Widget child;
  const _FadeIn({required this.front, required this.child});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: front,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, 10 * (1 - front.value)),
          child: Kindled(alpha: front.value, child: child),
        ),
        child: child,
      );
}

/// The level-up reveal: the card is uncovered by a ragged burning edge that
/// rises from its foot, with a charred band behind it and sparks flying off.
/// [front] runs 0 (all hidden) to 1 (all shown).
class _BurnIn extends StatelessWidget {
  final Animation<double> front;
  final int seed;
  final Widget child;
  const _BurnIn({required this.front, required this.seed, required this.child});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: front,
        builder: (context, child) {
          // the same widgets throughout, so the card isn't rebuilt when the burn ends
          final p = front.value, done = p >= 1;
          return CustomPaint(
            foregroundPainter: done ? null : _BurnEdge(p, seed),
            child: ClipPath(clipper: done ? null : _BurnClip(p, seed), clipBehavior: done ? Clip.none : Clip.antiAlias, child: child),
          );
        },
        child: child,
      );
}

/// Where the burning edge stands across the card at progress [p]: a wavy
/// line that rises from below the foot to above the head.
double _burnY(double x, Size s, double p, int seed) {
  const amp = 10.0;
  final base = s.height + amp * 1.6 - p * (s.height + amp * 3.2);
  final k = seed * 1.7;
  return base +
      amp * (0.55 * math.sin(x * 0.043 + k + p * 3) + 0.3 * math.sin(x * 0.11 + k * 2.3 - p * 6) + 0.15 * math.sin(x * 0.27 + k * 0.7 + p * 11));
}

/// The burning edge as a polyline; [into] continues an open path instead
/// of starting a new one.
Path _burnLine(Size s, double p, int seed, {double dy = 0, Path? into}) {
  final path = into ?? (Path()..moveTo(0, _burnY(0, s, p, seed) + dy));
  if (into != null) path.lineTo(0, _burnY(0, s, p, seed) + dy);
  for (var x = 6.0; x < s.width; x += 6) {
    path.lineTo(x, _burnY(x, s, p, seed) + dy);
  }
  return path..lineTo(s.width, _burnY(s.width, s, p, seed) + dy);
}

class _BurnClip extends CustomClipper<Path> {
  final double p;
  final int seed;
  const _BurnClip(this.p, this.seed);

  @override
  Path getClip(Size s) {
    // room around the card for its own shadow
    const m = 40.0;
    final path = Path()
      ..moveTo(-m, s.height + m)
      ..lineTo(-m, _burnY(0, s, p, seed));
    return _burnLine(s, p, seed, into: path)
      ..lineTo(s.width + m, _burnY(s.width, s, p, seed))
      ..lineTo(s.width + m, s.height + m)
      ..close();
  }

  @override
  bool shouldReclip(_BurnClip old) => old.p != p || old.seed != seed;
}

class _BurnEdge extends CustomPainter {
  final double p;
  final int seed;
  const _BurnEdge(this.p, this.seed);

  @override
  void paint(Canvas canvas, Size s) {
    if (p <= 0) return;
    // the char and the edge stay on the plate
    canvas.save();
    canvas.clipPath(chamferPath(Offset.zero & s, Nf.rLg));
    // the char left behind the edge, cooling from black to nothing
    for (var i = 0; i < 6; i++) {
      canvas.drawPath(
        _burnLine(s, p, seed, dy: 3 + i * 4.0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = Color.fromRGBO(16, 8, 4, 0.7 * (1 - i / 6)),
      );
    }
    final line = _burnLine(s, p, seed);
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = const Color.fromRGBO(255, 106, 26, 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0xffffd49a),
    );
    canvas.restore();
    // sparks thrown up off the edge
    final spark = Paint();
    for (var i = 0; i < 9; i++) {
      final born = i / 9 * 0.8;
      final age = (p - born) * 4;
      if (age <= 0 || age >= 1) continue;
      final r = math.Random(seed * 31 + i);
      final x = s.width * (0.08 + 0.84 * r.nextDouble());
      final y = _burnY(x, s, born + 0.02, seed) - age * (30 + 40 * r.nextDouble());
      spark.color = Color.lerp(const Color(0xffffe2b0), Nf.ember, age)!.withValues(alpha: 1 - age);
      canvas.drawCircle(Offset(x + math.sin(age * 6 + i) * 4, y), 1.6 - age, spark);
    }
  }

  @override
  bool shouldRepaint(_BurnEdge old) => old.p != p || old.seed != seed;
}

const double _cardW = 236;

/// One row of equal-height cards when they fit side by side (like the
/// original flex row); otherwise they wrap and keep their own heights. On
/// short screens the cards narrow down to stay in one row.
class _CardRow extends StatelessWidget {
  final List<_Card> cards;
  const _CardRow({required this.cards});

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final gap = compact ? Nf.s3 : Nf.s4;
    return LayoutBuilder(builder: (context, c) {
      final n = cards.length;
      final room = c.maxWidth.isFinite ? c.maxWidth : MediaQuery.sizeOf(context).width - Nf.s4 * 2;
      var w = _cardW;
      if (compact) w = ((room - (n - 1) * gap) / n).clamp(150.0, _cardW);
      final fits = n * w + (n - 1) * gap <= room;
      if (!fits) {
        return Wrap(alignment: WrapAlignment.center, spacing: gap, runSpacing: gap, children: [for (final k in cards) k.sized(stretch: false, width: w)]);
      }
      return IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0) SizedBox(width: gap),
              cards[i].sized(stretch: true, width: w),
            ],
          ],
        ),
      );
    });
  }
}

/// The ringed well behind a card's symbol: an iron ring, a glow in the
/// symbol's colour and a fine inner ring (gold for treasure).
class _Sigil extends CustomPainter {
  final Color c;
  final bool gold;
  const _Sigil(this.c, {this.gold = false});

  @override
  void paint(Canvas canvas, Size s) {
    final o = s.center(Offset.zero);
    final r = s.width / 2;
    canvas.drawCircle(o, r, Paint()..color = const Color(0xff0d0a0c));
    canvas.drawCircle(o, r, Paint()..shader = RadialGradient(colors: [Nf.mix(c, 0.3), c.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: r)));
    canvas.drawCircle(
      o,
      r - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = gold ? const Color(0xff8a6a32) : const Color(0xff4a3b32),
    );
    canvas.drawCircle(
      o,
      r - 6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = gold ? Nf.mix(Nf.gold, 0.7) : Nf.mix(c, 0.4),
    );
    // four studs on the ring
    final stud = Paint()..color = gold ? Nf.gold : const Color(0xff6e5a4c);
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2 - math.pi / 2;
      canvas.drawCircle(o + Offset(math.cos(a), math.sin(a)) * (r - 1.5), 1.8, stud);
    }
  }

  @override
  bool shouldRepaint(_Sigil old) => old.c != c || old.gold != gold;
}
