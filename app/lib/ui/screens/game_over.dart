// Game over summary and damage breakdown.

import 'package:flutter/material.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../render/canvas2d.dart' show cssColor;
import '../../render/hud.dart' show fmtTime;
import '../icon_glyph.dart';
import '../theme.dart';

const Map<String, String> srcNames = {'ability': 'Ability', 'raise': 'Raised Dead', 'bomb': 'Bomb'};

String _thousands(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class GameOverScreen extends StatelessWidget {
  final GameState state;
  final VoidCallback onRetry, onChange, onMenu;
  final VoidCallback? onExportPerf;

  /// Co-op: whose summary it is, everyone's names, and the way back to the lobby.
  final String? playerId;
  final Map<String, String> names;
  final VoidCallback? onLobby;
  const GameOverScreen({
    super.key,
    required this.state,
    required this.onRetry,
    required this.onChange,
    required this.onMenu,
    this.onExportPerf,
    this.playerId,
    this.names = const {},
    this.onLobby,
  });

  @override
  Widget build(BuildContext context) {
    final p = state.players.firstWhere((p) => p.id == playerId, orElse: () => state.players[0]);
    final coop = onLobby != null;
    final items = [('Survived', fmtTime(state.time)), ('Wave', '${state.wave.n}'), ('Level', '${p.level}'), ('Kills', '${p.kills}')];
    final rows = p.dmgDealt.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = rows.isEmpty ? 1.0 : rows[0].value;
    final width = MediaQuery.sizeOf(context).width;
    // phones in landscape: the summary beside the damage table
    final compact = Nf.compact(context) && width >= 600;
    Widget figure((String, String) it) => Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? Nf.s1 : Nf.s2),
          child: Column(children: [
            FittedBox(
              child: Text(it.$2,
                  style: Nf.display(size: compact ? 28 : 36, color: Nf.text).copyWith(height: 1.05, fontFeatures: Nf.tabular, shadows: const [
                    Shadow(color: Color.fromRGBO(0, 0, 0, 0.8), offset: Offset(0, 2), blurRadius: 4),
                  ])),
            ),
            NfLabel(it.$1),
          ]),
        );
    // figures in a row, divided by iron rules
    Widget figures(List<(String, String)> row) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < row.length; i++) ...[
              if (i > 0) Container(width: 1, margin: const EdgeInsets.symmetric(vertical: Nf.s2), color: Nf.line),
              Expanded(child: figure(row[i])),
            ],
          ]),
        );
    final damage = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const NfLabel('Damage dealt'),
      SizedBox(height: compact ? Nf.s1 : Nf.s2),
      if (rows.isEmpty)
        Text('No damage dealt', style: Nf.ui(size: Nf.fsSm, color: Nf.muted))
      else
        for (final e in rows) _DamageRow(src: e.key, player: p, share: e.value / top, value: _thousands(roundInt(e.value)), dense: compact),
    ]);
    final team = [
      const SizedBox(height: Nf.s4),
      const NfLabel('Your team'),
      SizedBox(height: compact ? Nf.s1 : Nf.s2),
      for (final q in state.players)
        if (!identical(q, p))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: names[q.id] ?? 'Player', style: TextStyle(fontWeight: FontWeight.w600, color: cssColor(characterDefs[q.charId]!.accent))),
                    TextSpan(text: '  ${characterDefs[q.charId]!.name}${q.gone ? ', left' : ''}', style: const TextStyle(color: Nf.muted)),
                  ]),
                  overflow: TextOverflow.ellipsis,
                  style: Nf.ui(size: Nf.fsSm),
                ),
              ),
              Text('Level ${q.level}   ${q.kills} kills', style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w700).copyWith(fontFeatures: Nf.tabular)),
            ]),
          ),
    ];
    final btnW = compact ? 150.0 : 170.0;
    return ScreenLayer(
      overlay: true,
      children: [
        ScreenTitle(coop ? 'Your team has fallen' : 'You have fallen', color: Color(0xffe8737c), glow: ScreenTitle.redGlow),
        Panel(
          width: (width - Nf.s6).clamp(0.0, compact ? 640.0 : 480.0),
          rivets: !compact,
          padding: EdgeInsets.all(compact ? Nf.s4 : Nf.s5),
          child: compact
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 210,
                    child: Column(children: [
                      figures(items.sublist(0, 2)),
                      Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: Nf.s3), color: Nf.line),
                      figures(items.sublist(2)),
                    ]),
                  ),
                  const SizedBox(width: Nf.s5),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [damage, if (coop) ...team])),
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [figures(items), const SizedBox(height: Nf.s4), damage, if (coop) ...team],
                ),
        ),
        Wrap(spacing: Nf.s3, runSpacing: Nf.s3, alignment: WrapAlignment.center, children: [
          if (coop)
            NfButton('Back to the lobby', kind: BtnKind.primary, onPressed: onLobby, minWidth: btnW, autofocus: true)
          else ...[
            NfButton('Retry', kind: BtnKind.primary, onPressed: onRetry, minWidth: btnW, autofocus: true),
            NfButton('Change hero', onPressed: onChange, minWidth: btnW),
          ],
          if (onExportPerf != null) NfButton('Export perf', onPressed: onExportPerf, minWidth: btnW),
          NfButton('Main menu', onPressed: onMenu, minWidth: btnW),
        ]),
      ],
    );
  }
}

/// One source of damage: its symbol, name and total, with a bar against
/// the top source.
class _DamageRow extends StatelessWidget {
  final String src;
  final Player player;
  final double share;
  final String value;
  final bool dense;
  const _DamageRow({required this.src, required this.player, required this.share, required this.value, required this.dense});

  @override
  Widget build(BuildContext context) {
    final w = weaponDefs[src];
    WeaponInst? inst;
    for (final x in player.weapons) {
      if (x.id == src) inst = x;
    }
    final color = w != null ? cssColor(w.color) : Nf.muted;
    final name = w != null ? (inst != null ? weaponName(inst) : w.name) : (srcNames[src] ?? src);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 3 : 5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 20, child: w != null ? Center(child: IconGlyph(w.icon, size: 15, color: color)) : null),
          const SizedBox(width: Nf.s1),
          Expanded(child: Text(name, overflow: TextOverflow.ellipsis, style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w600, color: inst?.evolved == true ? Nf.gold : Nf.text))),
          Text(value, style: Nf.ui(size: Nf.fsSm, weight: FontWeight.w700).copyWith(fontFeatures: Nf.tabular)),
        ]),
        const SizedBox(height: 4),
        Container(
          height: 4,
          alignment: Alignment.centerLeft,
          color: const Color(0xff0a0709),
          child: FractionallySizedBox(
            widthFactor: share.clamp(0.02, 1.0),
            heightFactor: 1,
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Nf.mix(color, 0.4), color]))),
          ),
        ),
      ]),
    );
  }
}
