// The co-op lobby: the team and their heroes, one's own hero, and the start,
// which waits until every guest is ready.

import 'package:flutter/material.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../../net/room.dart';
import '../../render/canvas2d.dart' show cssColor;
import '../canvas_view.dart';
import '../theme.dart';
import 'char_select.dart' show HeroMedallion;

class LobbyScreen extends StatelessWidget {
  final Room room;
  final VoidCallback onStart, onLeave;
  final void Function(String charId) onHero;
  final void Function(bool ready) onReady;

  /// Why a guest is back here.
  final String? note;
  const LobbyScreen({super.key, required this.room, required this.onStart, required this.onLeave, required this.onHero, required this.onReady, this.note});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: room, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final compact = Nf.compact(context);
    final w = (MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal - Nf.s4 * 2).clamp(0.0, 760.0);
    final members = room.members, mine = room.me.charId;
    final n = characterIds.length;
    final gap = compact ? Nf.s2 : Nf.s3;
    final perRow = w / n >= 72 ? n : (n / 2).ceil();
    final tileW = ((w - gap * (perRow - 1)) / perRow).clamp(0.0, 100.0);
    final roster = Wrap(
      alignment: WrapAlignment.center,
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final id in characterIds)
          SizedBox(
            width: tileW,
            child: HeroMedallion(id, selected: id == mine, compact: true, autofocus: id == mine, onSelect: () => onHero(id), onPick: () {}),
          ),
      ],
    );
    final slotsPerRow = w >= 520 ? maxTeam : 2;
    final slotW = (w - gap * (slotsPerRow - 1)) / slotsPerRow;
    final team = Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (var i = 0; i < maxTeam; i++)
          SizedBox(
            width: slotW,
            child: _Slot(i < members.length ? members[i] : null, host: i == 0, me: i < members.length && members[i].id == room.myId, compact: compact),
          ),
      ],
    );
    final alone = members.length < 2;
    final hint = Nf.ui(size: Nf.fsSm, color: Nf.muted, height: 1.35);
    final Widget status;
    final waiting = switch (room) { final HostRoom r => r.notReady, _ => const <Member>[] };
    if (!room.isHost) {
      final others = members.skip(1).where((m) => !m.ready).length;
      final text = !room.me.ready ? 'Press Ready when you are set.' : (others > 0 ? 'Waiting for the others to be ready...' : 'Waiting for ${members[0].name} to begin...');
      status = Text(room.me.ready || note == null ? text : '$note $text', textAlign: TextAlign.center, style: hint);
    } else {
      final at = room.addresses, code = room.code;
      status = Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: alone
                  ? 'Waiting for others to join. '
                  : (waiting.isEmpty ? 'Everyone is ready. ' : 'Waiting for ${waiting.map((m) => m.name).join(', ')} to be ready. '),
            ),
            if (code != null) ...[
              const TextSpan(text: 'Room code: '),
              TextSpan(
                text: code,
                style: Nf.ui(size: Nf.fsLg, weight: FontWeight.w800, color: Nf.emberHot).copyWith(letterSpacing: 3),
              ),
            ] else if (at.isNotEmpty) ...[
              const TextSpan(text: 'Your address: '),
              TextSpan(
                text: at.take(2).join('  or  '),
                style: const TextStyle(color: Nf.text, fontWeight: FontWeight.w700),
              ),
            ] else
              const TextSpan(text: 'You are not connected to a network.'),
          ],
        ),
        textAlign: TextAlign.center,
        style: hint,
      );
    }
    final size = compact ? BtnSize.sm : BtnSize.md;
    final leave = NfButton('Leave', size: size, onPressed: onLeave);
    final minWidth = compact ? null : 170.0;
    final ready = room.me.ready;
    final start = room.isHost
        ? NfButton('Start', size: size, kind: BtnKind.primary, minWidth: minWidth, onPressed: alone || waiting.isNotEmpty ? null : onStart)
        : NfButton(ready ? 'Cancel ready' : 'Ready', size: size, kind: ready ? BtnKind.normal : BtnKind.primary, minWidth: minWidth, onPressed: () => onReady(!ready));
    if (compact) {
      return ScreenLayer(
        gap: Nf.s2,
        children: [
          SizedBox(
            width: w,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const ScreenTitle('Lobby'),
                Align(alignment: Alignment.centerLeft, child: leave),
                Align(alignment: Alignment.centerRight, child: start),
              ],
            ),
          ),
          SizedBox(width: w, child: team),
          status,
          SizedBox(width: w, child: roster),
        ],
      );
    }
    return ScreenLayer(
      gap: Nf.s4,
      children: [
        const ScreenTitle('Lobby'),
        SizedBox(width: w, child: team),
        status,
        const NfLabel('Choose your hero'),
        SizedBox(width: w, child: roster),
        Wrap(spacing: Nf.s4, runSpacing: Nf.s3, alignment: WrapAlignment.center, children: [leave, start]),
      ],
    );
  }
}

/// A place in the team: the hero with the player's name, or an empty seat.
class _Slot extends StatelessWidget {
  final Member? member;
  final bool host, me, compact;
  const _Slot(this.member, {required this.host, required this.me, required this.compact});

  @override
  Widget build(BuildContext context) {
    final m = member;
    final portrait = compact ? 44.0 : 72.0;
    if (m == null) {
      return Container(
        height: compact ? 60 : 160,
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: Nf.well, shape: Nf.chamfer(Nf.rMd, color: Nf.lineFaint)),
        child: Text('Free', style: Nf.display(size: 16, weight: FontWeight.w500, color: Nf.faint)),
      );
    }
    final c = characterDefs[m.charId]!;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Nf.ui(weight: FontWeight.w700, color: me ? Nf.emberHot : Nf.text)),
        Text(
          '${c.name}${host ? ', host' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Nf.display(size: 15, weight: FontWeight.w500, color: cssColor(c.accent)),
        ),
        // the host has no say of their own: they start
        if (!compact)
          Text(host ? '' : (m.ready ? 'Ready' : 'Not ready'), style: Nf.ui(size: Nf.fsSm, weight: m.ready ? FontWeight.w700 : FontWeight.w400, color: m.ready ? Nf.green : Nf.faint)),
      ],
    );
    return Panel(
      accent: cssColor(c.accent),
      borderColor: m.ready ? Nf.green : (me ? Nf.lineStrong : null),
      padding: const EdgeInsets.symmetric(horizontal: Nf.s2, vertical: Nf.s1),
      child: SizedBox(
        height: compact ? 52 : 152,
        child: compact
            ? Row(
                children: [
                  HeroPortrait(m.charId, size: portrait),
                  const SizedBox(width: Nf.s1),
                  Expanded(child: words),
                  if (m.ready) const Icon(Icons.check, size: 18, color: Nf.green, semanticLabel: 'Ready'),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HeroPortrait(m.charId, size: portrait),
                  const SizedBox(height: Nf.s1),
                  words,
                ],
              ),
      ),
    );
  }
}
