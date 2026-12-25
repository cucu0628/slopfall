// The co-op lobby: how others get in (the host's code or address, to copy),
// the team and their heroes, one's own hero, and the start, which waits until
// every guest is ready.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final waiting = switch (room) { final HostRoom r => r.notReady, _ => const <Member>[] };
    final String next; // what the start waits for
    if (room.isHost) {
      next = alone
          ? 'Waiting for others to join. You can start when everyone is ready.'
          : (waiting.isEmpty ? 'Everyone is ready.' : 'Waiting for ${waiting.map((m) => m.name).join(', ')} to be ready.');
    } else if (!room.me.ready) {
      next = '${note == null ? '' : '$note '}Choose your hero, then press Ready.';
    } else {
      next = members.skip(1).any((m) => !m.ready) ? 'Waiting for the others to be ready...' : 'Waiting for ${members[0].name} to begin...';
    }
    final status = Text(next, textAlign: TextAlign.center, style: hint.copyWith(color: Nf.text));
    final invite = room.isHost ? SizedBox(width: w, child: _Invite(code: room.code, addresses: room.addresses)) : null;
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
          status,
          ?invite,
          SizedBox(width: w, child: team),
          SizedBox(width: w, child: roster),
        ],
      );
    }
    return ScreenLayer(
      gap: Nf.s4,
      children: [
        const ScreenTitle('Lobby'),
        ?invite,
        SizedBox(width: w, child: team),
        const NfLabel('Choose your hero'),
        SizedBox(width: w, child: roster),
        status,
        Wrap(spacing: Nf.s4, runSpacing: Nf.s3, alignment: WrapAlignment.center, children: [leave, start]),
      ],
    );
  }
}

/// How friends get in: the room code, or on the local network the address, and
/// a button that copies it.
class _Invite extends StatefulWidget {
  final String? code;
  final List<String> addresses;
  const _Invite({required this.code, required this.addresses});

  @override
  State<_Invite> createState() => _InviteState();
}

class _InviteState extends State<_Invite> {
  Timer? _copied;

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      return; // a browser may refuse; the code is there to read
    }
    if (!mounted) return;
    _copied?.cancel();
    setState(() => _copied = Timer(const Duration(seconds: 2), () => setState(() => _copied = null)));
  }

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final code = widget.code, at = widget.addresses;
    final hint = Nf.ui(size: Nf.fsSm, color: Nf.muted, height: 1.3);
    final secret = code ?? at.firstOrNull;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact) const NfLabel('Invite your friends', color: Nf.text),
        Text(
          code != null
              ? 'Send them this room code. They type it in under Co-op, Join a game.'
              : (at.isEmpty ? 'You are not connected to a network.' : 'On the same network they find you under Co-op, Join a game. If not, they type in ${at.length > 1 ? 'this address or ${at[1]}' : 'this address'}.'),
          style: hint,
        ),
      ],
    );
    final share = secret == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SelectableText(
                  secret,
                  maxLines: 1,
                  style: Nf.ui(size: code != null ? Nf.fsXl : Nf.fsLg, weight: FontWeight.w800, color: Nf.emberHot, spacing: code != null ? 4 : 0.5),
                ),
              ),
              const SizedBox(width: Nf.s3),
              NfButton(_copied != null ? 'Copied' : 'Copy', size: BtnSize.sm, minWidth: 88, onPressed: () => _copy(secret)),
            ],
          );
    return Panel(
      padding: EdgeInsets.symmetric(horizontal: compact ? Nf.s3 : Nf.s4, vertical: compact ? Nf.s1 : Nf.s3),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 480 || share == null
            ? Row(
                children: [
                  Expanded(child: words),
                  if (share != null) ...[const SizedBox(width: Nf.s4), share],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [words, const SizedBox(height: Nf.s2), share],
              ),
      ),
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
        child: Text('Free seat', style: Nf.display(size: 16, weight: FontWeight.w500, color: Nf.faint)),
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
