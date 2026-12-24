// Co-op entrance: the player's name, hosting a lobby online or on the local
// network, and joining: a lobby found nearby, a room code or an address.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:nightfall_relay/client.dart' show parseCode;

import '../../net/protocol.dart' show buildId, cleanName, maxNameLength;
import '../../net/transport.dart';
import '../theme.dart';

class CoopScreen extends StatefulWidget {
  final CoopNetwork network, online;
  final String name, address;

  /// Why the player is back here (the host left, for one).
  final String? message;

  /// Both throw a [NetException] when it does not work out.
  final Future<void> Function(CoopNetwork network, String name) onHost;
  final Future<void> Function(CoopNetwork network, String address, String name) onJoin;
  final VoidCallback onBack;
  const CoopScreen({
    super.key,
    required this.network,
    required this.online,
    required this.name,
    required this.address,
    required this.onHost,
    required this.onJoin,
    required this.onBack,
    this.message,
  });

  @override
  State<CoopScreen> createState() => _CoopScreenState();
}

class _CoopScreenState extends State<CoopScreen> {
  late final _name = TextEditingController(text: widget.name);
  late final _address = TextEditingController(text: widget.address);
  late final StreamSubscription<List<FoundLobby>> _finder;
  List<FoundLobby> _found = const [];
  late String? _error = widget.message;
  String? _busy; // what is under way

  @override
  void initState() {
    super.initState();
    _finder = widget.network.find().listen((found) => setState(() => _found = found));
  }

  @override
  void dispose() {
    _finder.cancel();
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _try(String what, Future<void> Function() act) async {
    if (_busy != null) return;
    setState(() {
      _busy = what;
      _error = null;
    });
    String? error;
    try {
      await act();
    } on NetException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Something went wrong. Try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = null;
      _error = error;
    });
  }

  void _host(CoopNetwork network) => _try('Opening the lobby...', () => widget.onHost(network, cleanName(_name.text)));

  void _join(CoopNetwork network, String address) => _try('Joining...', () => widget.onJoin(network, address, cleanName(_name.text)));

  /// A room code or an address: they never look alike.
  void _joinTyped(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    final code = widget.online.available ? parseCode(t) : null;
    _join(code != null || !widget.network.available ? widget.online : widget.network, code ?? t);
  }

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final w = (MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal - Nf.s4 * 2).clamp(0.0, 720.0);
    final wide = w >= 560;
    final hint = Nf.ui(size: Nf.fsSm, color: Nf.muted, height: 1.35);
    final gap = SizedBox(height: compact ? Nf.s2 : Nf.s3);
    final ready = _busy == null;
    final online = widget.online.available, local = widget.network.available;

    final host = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const NfLabel('Your name'),
        const SizedBox(height: Nf.s2),
        IronField(controller: _name, hint: 'Player', maxLength: maxNameLength),
        SizedBox(height: compact ? Nf.s3 : Nf.s5),
        const NfLabel('Host'),
        const SizedBox(height: Nf.s1),
        Text('The game runs on your device. Up to three friends can join.', style: hint),
        gap,
        if (online) NfButton('Host online', kind: BtnKind.primary, expand: true, onPressed: ready ? () => _host(widget.online) : null),
        if (online && local) const SizedBox(height: Nf.s2),
        if (local) NfButton('Host on this network', kind: online ? BtnKind.normal : BtnKind.primary, expand: true, onPressed: ready ? () => _host(widget.network) : null),
      ],
    );
    final join = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const NfLabel('Join'),
        const SizedBox(height: Nf.s1),
        if (!local)
          const SizedBox.shrink()
        else if (_found.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Nf.s2),
            child: Text('Looking for games on your network...', style: hint),
          )
        else
          for (final f in _found)
            Padding(
              padding: const EdgeInsets.only(top: Nf.s2),
              child: _FoundRow(f, onJoin: ready && f.info.build == buildId ? () => _join(widget.network, f.address) : null),
            ),
        if (local) SizedBox(height: compact ? Nf.s2 : Nf.s5),
        Text(
          !local ? 'Type in the room code shown in the host\'s lobby.' : 'Or type in the ${online ? 'room code or address' : 'address'} shown in the host\'s lobby.',
          style: hint,
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: IronField(controller: _address, hint: online ? 'K7MPX' : '192.168.1.20', address: true, onSubmitted: _joinTyped),
            ),
            const SizedBox(width: Nf.s2),
            NfButton('Join', onPressed: ready ? () => _joinTyped(_address.text) : null),
          ],
        ),
      ],
    );
    final back = NfButton('Back', size: compact ? BtnSize.sm : BtnSize.md, onPressed: widget.onBack);
    final panel = Panel(
      width: w,
      rivets: !compact,
      padding: EdgeInsets.all(compact ? Nf.s3 : Nf.s5),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: host),
                Container(width: 1, height: compact ? 190 : 260, margin: EdgeInsets.symmetric(horizontal: compact ? Nf.s4 : Nf.s5), color: Nf.line),
                Expanded(child: join),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                host,
                const SizedBox(height: Nf.s5),
                join,
              ],
            ),
    );
    final status = Text(
      _error ?? _busy ?? '',
      textAlign: TextAlign.center,
      style: Nf.ui(size: Nf.fsSm, color: _error != null ? Nf.red : Nf.muted, weight: FontWeight.w600),
    );
    return ScreenLayer(
      gap: compact ? Nf.s2 : Nf.s4,
      children: compact
          ? [
              SizedBox(
                width: w,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const ScreenTitle('Co-op'),
                    Align(alignment: Alignment.centerLeft, child: back),
                  ],
                ),
              ),
              panel,
              status,
            ]
          : [const ScreenTitle('Co-op'), panel, status, back],
    );
  }
}

/// A lobby on the network: whose it is, how full, and Join.
class _FoundRow extends StatelessWidget {
  final FoundLobby lobby;
  final VoidCallback? onJoin;
  const _FoundRow(this.lobby, {required this.onJoin});

  @override
  Widget build(BuildContext context) {
    final i = lobby.info;
    return Container(
      padding: const EdgeInsets.fromLTRB(Nf.s3, Nf.s1, Nf.s1, Nf.s1),
      decoration: ShapeDecoration(color: Nf.well, shape: Nf.chamfer(Nf.rMd)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cleanName(i.host), overflow: TextOverflow.ellipsis, style: Nf.ui(weight: FontWeight.w700)),
                Text(
                  i.build == buildId ? '${i.players} of ${i.max} players' : 'Another version of the game',
                  style: Nf.ui(size: Nf.fsSm, color: Nf.muted),
                ),
              ],
            ),
          ),
          NfButton('Join', size: BtnSize.sm, kind: BtnKind.primary, onPressed: onJoin),
        ],
      ),
    );
  }
}

/// A text field engraved into the plate; its rim burns while it has the focus.
class IronField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLength;
  final bool address;
  final ValueChanged<String>? onSubmitted;
  const IronField({super.key, required this.controller, required this.hint, this.maxLength = 60, this.address = false, this.onSubmitted});

  @override
  State<IronField> createState() => _IronFieldState();
}

class _IronFieldState extends State<IronField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 42,
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: Nf.s3),
    decoration: ShapeDecoration(
      color: Nf.well,
      shape: Nf.chamfer(Nf.rMd, color: _focus.hasFocus ? Nf.ember : Nf.line, width: _focus.hasFocus ? 1.5 : 1),
    ),
    child: TextField(
      controller: widget.controller,
      focusNode: _focus,
      style: Nf.ui(),
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: widget.address ? TextInputType.url : TextInputType.name,
      inputFormatters: [LengthLimitingTextInputFormatter(widget.maxLength)],
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration.collapsed(
        hintText: widget.hint,
        hintStyle: Nf.ui(color: Nf.faint),
      ),
    ),
  );
}
