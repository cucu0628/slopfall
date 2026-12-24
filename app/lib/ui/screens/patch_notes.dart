import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../patch_notes.dart';
import '../canvas_view.dart';
import '../theme.dart';

class PatchNotesScreen extends StatelessWidget {
  final List<Patch> patches;
  final VoidCallback onBack;
  const PatchNotesScreen({super.key, required this.patches, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final narrow = MediaQuery.sizeOf(context).width < 560;
    final inset = narrow ? Nf.s4 : Nf.s6;
    return ColoredBox(
      color: Nf.scrim,
      child: SafeArea(
        minimum: EdgeInsets.all(compact || narrow ? Nf.s2 : Nf.s5),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 760, maxHeight: 840),
            clipBehavior: Clip.antiAlias,
            decoration: ShapeDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Nf.surfaceTop, Nf.surfaceBottom]),
              shape: Nf.chamfer(Nf.rLg, color: Nf.lineStrong),
              shadows: Nf.lite ? null : Nf.shadow2,
            ),
            child: Column(children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: inset, vertical: compact ? Nf.s2 : Nf.s4),
                child: Row(children: [
                  Expanded(child: Text('Patch notes', style: Nf.display(size: Nf.fsXl))),
                  NfButton('Back', size: BtnSize.sm, onPressed: onBack, autofocus: true),
                ]),
              ),
              Expanded(
                child: Scrollbar(
                  child: ListView(
                    primary: true,
                    padding: EdgeInsets.zero,
                    children: [
                      if (patches.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(inset),
                          child: Text('Patch notes are unavailable. Try restarting the game.', style: Nf.ui()),
                        ),
                      for (final patch in patches) ...[
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: patch.id == 'winter' ? const [Color(0xff183458), Color(0xff285e82)] : const [Color(0xff3a1a0e), Color(0xff1a100d)],
                            ),
                            border: const Border.symmetric(horizontal: BorderSide(color: Nf.line)),
                          ),
                          child: CustomPaint(
                            painter: patch.id == 'winter' ? const _Snowfall() : null,
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: inset, vertical: Nf.s2),
                              child: Row(children: [
                                Expanded(
                                  child: Text(patch.title,
                                      style: Nf.display(size: narrow ? 30 : 42, color: const Color(0xfff7eedf))
                                          .copyWith(shadows: const [Shadow(color: Color.fromRGBO(0, 0, 0, 0.7), offset: Offset(0, 2), blurRadius: 4)])),
                                ),
                                if (patch.id == 'winter')
                                  HeroPortrait('snowman', size: compact || narrow ? 68 : 100)
                                else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: Nf.s4, horizontal: Nf.s2),
                                    child: Text(patch.date, style: Nf.ui(size: Nf.fsSm, color: Nf.muted)),
                                  ),
                              ]),
                            ),
                          ),
                        ),
                        for (final (heading, notes) in patch.sections)
                          Padding(
                            padding: EdgeInsets.fromLTRB(inset, Nf.s5, inset, 0),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(heading, style: Nf.display(size: 23, color: const Color(0xffeda66a))),
                              for (final (name, body) in notes)
                                Padding(
                                  padding: const EdgeInsets.only(top: Nf.s2),
                                  child: Text.rich(TextSpan(style: Nf.ui(height: 1.45), children: [
                                    if (name.isNotEmpty) TextSpan(text: '$name  ', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xfff3cfa3))),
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
