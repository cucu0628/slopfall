import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../canvas_view.dart';
import '../theme.dart';

// Prepend releases with a unique, stable id. The first id drives the menu badge.
typedef Patch = ({String id, String title, String hero, List<(String, List<(String, String)>)> sections});

const patches = <Patch>[
  (
    id: 'winter',
    title: 'Winter Update',
    hero: 'snowman',
    sections: [
      ('Winter theme', [
        ('Snowflake', 'Tap the snowflake in the main menu or pause screen to switch winter on or off. The game remembers your choice.'),
        ('Across the map', 'Snow covers the trees, puddles freeze over and enemies dress for the cold. The minimap and Codex change with the season.'),
      ]),
      ('New weapon · Void Orb', [
        ('Vortex', 'Pull enemies together, hit them every 0.3 seconds and finish with a 4× burst. Bosses resist the pull but still take damage.'),
        ('Evolutions', 'At level 8, pair the orb with Area for a larger, stronger Singularity or Duration for three staggered Event Horizon vortices.'),
      ]),
      ('Seven perk slots · Four new perks', [
        ('Extra slot', 'Every hero can equip seven perks, up from six. You still have six weapon slots.'),
        ('Bloodlust', 'Each kill adds 1% weapon speed and refreshes the 3-second timer. Each level raises the cap by 5%.'),
        ('Shatter', 'Deal 10% more damage to burning, slowed or frozen enemies.'),
        ('Precision', 'Raise critical damage from 200% to 220% with the first upgrade.'),
        ('Afterimage', 'Deal 12% more damage for 2 seconds after a dash.'),
      ]),
      ('Engineer & Turret rework', [
        ('Turret', 'Base damage rises from 8 to 12. Turrets deploy faster, pierce enemies and regroup when you move away. Haste speeds up fire and Area widens shots.'),
        ('Overclock', 'Instantly deploy a ring of turrets with one extra turret per ability level. They fire at triple speed for 6 seconds at level 1.'),
      ]),
      ('Art & performance', [
        ('Enemy art', 'Seven enemies got a visual refresh, including the Bat, Charger and Shaman. Look for sharper portraits in the Codex.'),
        ('Late waves', 'Crowds and the minimap take less work to draw. When frame rates drop, cosmetic effects scale back until performance recovers. Attack warnings stay visible.'),
      ]),
    ],
  ),
];

class PatchNotesScreen extends StatelessWidget {
  final VoidCallback onBack;
  const PatchNotesScreen({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final narrow = MediaQuery.sizeOf(context).width < 560;
    final inset = narrow ? Nf.s4 : Nf.s6;
    return ColoredBox(
      color: Nf.mix(Nf.bg, 0.78),
      child: SafeArea(
        minimum: EdgeInsets.all(compact || narrow ? Nf.s2 : Nf.s5),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 760, maxHeight: 840),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Nf.surfaceBottom, borderRadius: BorderRadius.circular(Nf.rLg), border: Border.all(color: Nf.lineStrong)),
            child: Column(children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset, vertical: compact ? Nf.s2 : Nf.s4),
                child: Row(children: [
                  Expanded(child: Text('Patch Notes', style: Nf.ui(size: Nf.fsLg, weight: FontWeight.w800))),
                  NfButton('Back', size: BtnSize.sm, onPressed: onBack, autofocus: true),
                ]),
              ),
              Expanded(
                child: Scrollbar(
                  child: ListView(
                    primary: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final patch in patches) ...[
                        Container(
                          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xff183458), Color(0xff285e82)])),
                          child: CustomPaint(
                            painter: patch.id == 'winter' ? const _Snowfall() : null,
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: inset, vertical: Nf.s2),
                              child: Row(children: [
                                Expanded(child: Text(patch.title, style: Nf.display(size: narrow ? 28 : 38, color: Colors.white))),
                                HeroPortrait(patch.hero, size: compact || narrow ? 68 : 100),
                              ]),
                            ),
                          ),
                        ),
                        for (final (heading, notes) in patch.sections)
                          Padding(
                            padding: EdgeInsets.fromLTRB(inset, Nf.s5, inset, 0),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(heading, style: Nf.ui(size: Nf.fsLg, weight: FontWeight.w800, color: Nf.gold)),
                              for (final (name, body) in notes)
                                Padding(
                                  padding: const EdgeInsets.only(top: Nf.s2),
                                  child: Text.rich(TextSpan(style: Nf.ui(height: 1.45), children: [
                                    TextSpan(text: '$name  ', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xff91dfff))),
                                    TextSpan(text: body),
                                  ])),
                                ),
                            ]),
                          ),
                        const SizedBox(height: Nf.s6),
                      ],
                    ],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Snowfall extends CustomPainter {
  const _Snowfall();

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(12);
    final paint = Paint();
    for (var i = 0; i < size.width / 6; i++) {
      final x = random.nextDouble();
      paint.color = Nf.mix(Colors.white, x * 0.6);
      canvas.drawCircle(Offset(x * size.width, random.nextDouble() * size.height), 0.6 + random.nextDouble() * 1.3, paint);
    }
    for (final side in [-1, 1]) {
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width + 2; x += 2) {
        path.lineTo(x, size.height - 10 + side * 7 * math.sin(x / 82));
      }
      path.lineTo(size.width, size.height);
      canvas.drawPath(path, paint..color = const Color(0x558bdfff));
    }
  }

  @override
  bool shouldRepaint(_Snowfall oldDelegate) => false;
}
