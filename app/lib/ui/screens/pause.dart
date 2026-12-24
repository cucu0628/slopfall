// Pause screen: stats and arsenal.

import 'package:flutter/material.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart' show cssColor;
import '../icon_glyph.dart';
import '../theme.dart';

String pct(double v) => '${v >= 0 ? '+' : ''}${roundInt(v * 100)}%';

class PauseScreen extends StatelessWidget {
  final Player player;
  final VoidCallback onResume, onQuit;
  final VoidCallback onSettings;
  final VoidCallback? onExportPerf;
  /// The top-right corner control (the winter scenery toggle).
  final Widget corner;

  /// Co-op: nothing is paused, this is only a menu over the run.
  final bool live;
  final String quitLabel;
  const PauseScreen({super.key, this.live = false, this.quitLabel = 'Quit to menu', required this.player, required this.onResume, required this.onQuit, required this.onSettings, this.onExportPerf, required this.corner});

  @override
  Widget build(BuildContext context) {
    final p = player, st = p.stats;
    final title = live
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            const ScreenTitle('The run goes on'),
            Text('Your hero stands still and can be hurt while you are here.', textAlign: TextAlign.center, style: Nf.ui(size: Nf.fsSm, color: Nf.muted)),
          ])
        : const ScreenTitle('Paused');
    // two meaningful groups instead of one 15-row list, so the pause screen
    // fits a 720 px tall window without scrolling
    final survival = <(String, String)>[
      ('Max HP', '${roundInt(st.maxHp)}'),
      ('Regeneration', '${st.regen.toStringAsFixed(1)}/s'),
      ('Armor', jsNum(st.armor)),
      ('Damage taken', '-${roundInt(st.dr * 100)}%'),
      ('Lifesteal', '${(st.lifesteal * 100).toStringAsFixed(1)}%'),
      ('Move speed', '${roundInt(st.speed)}'),
      ('Pickup range', '${roundInt(st.magnet)}'),
      ('Growth', pct(st.growth - 1)),
    ];
    final offense = <(String, String)>[
      ('Might', pct(st.might - 1)),
      ('Cooldown', pct(st.cooldown - 1)),
      ('Area', pct(st.area - 1)),
      ('Duration', pct(st.duration - 1)),
      ('Amount', '+${jsNum(st.amount)}'),
      ('Crit chance', '${roundInt(st.crit * 100)}%'),
      if (st.critDamage > 2) ('Crit damage', '${roundInt(st.critDamage * 100)}%'),
      if (st.bloodlustCap > 0) ('Bloodlust', '+${p.bloodlustStacks}% / ${roundInt(st.bloodlustCap)}%'),
      if (st.shatter > 0) ('Shatter', pct(st.shatter)),
      if (st.afterimage > 0) ('Afterimage', '${pct(st.afterimage)} · ${p.afterimageT.toStringAsFixed(1)}s'),
      ('Ignite chance', '${roundInt(st.burn * 100)}%'),
    ];
    final c = characterDefs[p.charId]!;
    final arsenal = <(String, String, String, String, bool)>[
      ('★', c.accent, c.ability.name, 'Lv ${p.abilityLevel}/$abilityMaxLevel', false),
      for (final w in p.weapons) (weaponDefs[w.id]!.icon, weaponDefs[w.id]!.color, weaponName(w), 'Lv ${w.level}', w.evolved),
      for (final k in p.perks) (perkDefs[k.id]!.icon, perkDefs[k.id]!.color, perkDefs[k.id]!.name, 'Lv ${k.level}/${perkDefs[k.id]!.max}', false),
      for (final e in p.bonus.entries) (bonusDefs[e.key]!.icon, bonusDefs[e.key]!.color, bonusDefs[e.key]!.name, '×${e.value}', false),
    ];
    final width = MediaQuery.sizeOf(context).width;
    // phones in landscape: the three columns side by side, denser rows
    final compact = Nf.compact(context) && width >= 700;
    final rowPad = compact ? 2.0 : 6.0;
    Widget group(String title, List<(String, String)> rows, double w) => SizedBox(
          width: w,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            NfLabel(title),
            const SizedBox(height: Nf.s2),
            StatTable(dense: compact, rows: [for (final (k, v) in rows) (Text(k, style: Nf.ui(size: Nf.fsSm, color: Nf.muted, height: 1.2)), v)]),
          ]),
        );
    Widget item((String, String, String, String, bool) a, {bool rule = true}) => Padding(
          padding: EdgeInsets.symmetric(vertical: rowPad / 2 + 1),
          child: Row(children: [
            // the symbol in a small iron socket, gold-rimmed once evolved
            Container(
              width: 26,
              height: 26,
              decoration: ShapeDecoration(
                color: Nf.well,
                shape: Nf.chamfer(Nf.rSm, color: a.$5 ? Nf.gold : Nf.mix(cssColor(a.$2), 0.45)),
              ),
              child: Center(child: IconGlyph(a.$1, size: 15, color: cssColor(a.$2))),
            ),
            const SizedBox(width: Nf.s2),
            Expanded(child: Text(a.$3, overflow: TextOverflow.ellipsis, style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w600, color: a.$5 ? Nf.gold : Nf.text))),
            Text(a.$4, style: Nf.ui(size: Nf.fsSm, color: Nf.muted).copyWith(fontFeatures: Nf.tabular)),
          ]),
        );
    final ars = SizedBox(
      width: compact ? 230 : 250,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const NfLabel('Arsenal'),
        const SizedBox(height: Nf.s2),
        for (var i = 0; i < arsenal.length; i++) item(arsenal[i], rule: i > 0),
      ]),
    );
    final Widget body;
    if (compact) {
      body = Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        ars,
        Container(width: 1, height: 200, margin: const EdgeInsets.symmetric(horizontal: Nf.s4), color: Nf.line),
        group('Survival', survival, 180),
        const SizedBox(width: Nf.s4),
        group('Offense', offense, 180),
      ]);
    } else if (width >= 900) {
      body = Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        ars,
        Container(width: 1, height: 300, margin: const EdgeInsets.symmetric(horizontal: Nf.s5), color: Nf.line),
        group('Survival', survival, 196),
        const SizedBox(width: Nf.s5),
        group('Offense', offense, 196),
      ]);
    } else if (width >= 620) {
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          group('Survival', survival, 220),
          const SizedBox(width: Nf.s5),
          group('Offense', offense, 220),
        ]),
        const SizedBox(height: Nf.s5),
        ars,
      ]);
    } else {
      final w = (width - Nf.s4 * 2 - Nf.s5 * 2).clamp(200.0, 320.0);
      body = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: w, child: ars),
        const SizedBox(height: Nf.s5),
        group('Survival', survival, w),
        const SizedBox(height: Nf.s5),
        group('Offense', offense, w),
      ]);
    }
    final actions = Wrap(spacing: Nf.s3, runSpacing: Nf.s3, alignment: WrapAlignment.center, children: [
      NfButton('Resume', kind: BtnKind.primary, onPressed: onResume, minWidth: compact ? 140 : 170, autofocus: true),
      NfButton('Settings', onPressed: onSettings, minWidth: compact ? 120 : 150),
      if (onExportPerf != null) NfButton('Export perf', onPressed: onExportPerf, minWidth: compact ? 120 : 150),
      NfButton(quitLabel, onPressed: onQuit, minWidth: compact ? 140 : 170),
    ]);
    final panel = Panel(rivets: !compact, padding: EdgeInsets.all(compact ? Nf.s3 : Nf.s5), child: body);
    return ScreenLayer(
      overlay: true,
      gap: Nf.s4,
      corners: [screenCorner(corner)],
      // portrait phones: Resume first, within thumb reach; the stats scroll below
      children: compact
          ? [title, actions, panel]
          : width < 620
              ? [title, actions, panel]
              : [title, panel, actions],
    );
  }
}

/// A ledger: key on the left, bold value on the right, a dotted leader
/// between them.
class StatTable extends StatelessWidget {
  final List<(Widget, String)> rows;
  final bool dense;
  const StatTable({super.key, required this.rows, this.dense = false});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final (key, value) in rows)
            Padding(
              padding: EdgeInsets.symmetric(vertical: dense ? 1.5 : 4.5),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                key,
                const Expanded(child: Padding(padding: EdgeInsets.fromLTRB(6, 0, 6, 5), child: CustomPaint(size: Size.fromHeight(1), painter: _Leader()))),
                Text(value, style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w700, height: 1.2).copyWith(fontFeatures: Nf.tabular)),
              ]),
            ),
        ],
      );
}

class _Leader extends CustomPainter {
  const _Leader();

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = const Color.fromRGBO(171, 156, 140, 0.35);
    for (var x = 1.0; x < s.width; x += 4) {
      c.drawCircle(Offset(x, 0.5), 0.75, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
