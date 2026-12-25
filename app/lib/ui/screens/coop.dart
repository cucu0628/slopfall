// Co-op entrance: the player's name, and the two ways in, each on a plate of
// its own: create a game (online or on the local network) or join one (by room
// code, by address, or picked from those found nearby). What goes wrong is
// said on the plate it happened on.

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
  late String? _message = widget.message;
  String? _error;
  bool _errorInJoin = false; // which plate the error belongs to
  String? _busy; // the control at work: a key below or a found lobby's address

  static const _online = 'online', _local = 'local', _typed = 'typed';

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

  Future<void> _try(String what, bool join, Future<void> Function() act) async {
    if (_busy != null) return;
    setState(() {
      _busy = what;
      _error = _message = null;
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
      _errorInJoin = join;
    });
  }

  void _create(String what, CoopNetwork network) => _try(what, false, () => widget.onHost(network, cleanName(_name.text)));

  void _join(String what, CoopNetwork network, String address) => _try(what, true, () => widget.onJoin(network, address, cleanName(_name.text)));

  /// A room code or an address: only an address has dots or colons, so a
  /// mistyped code is answered as a code.
  void _joinTyped(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    final code = widget.online.available ? parseCode(t) : null;
    final asCode = !widget.network.available || (widget.online.available && !t.contains(RegExp('[.:]')));
    _join(_typed, asCode ? widget.online : widget.network, code ?? t);
  }

  @override
  Widget build(BuildContext context) {
    final compact = Nf.compact(context);
    final w = (MediaQuery.sizeOf(context).width - MediaQuery.paddingOf(context).horizontal - Nf.s4 * 2).clamp(0.0, 760.0);
    final wide = w >= 560;
    final hint = Nf.ui(size: Nf.fsSm, color: Nf.muted, height: 1.3);
    final gap = compact ? Nf.s2 : Nf.s4;
    final ready = _busy == null;
    final online = widget.online.available, local = widget.network.available;

    List<Widget> alert({required bool join}) => [
      if (_error != null && _errorInJoin == join) ...[const SizedBox(height: Nf.s2), _Alert(_error!)],
    ];
    Widget plate(String title, List<Widget> children) => Panel(
      rivets: !compact,
      padding: compact ? const EdgeInsets.symmetric(horizontal: Nf.s3, vertical: Nf.s2) : const EdgeInsets.all(Nf.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Nf.display(size: compact ? Nf.fsLg : Nf.fsXl).copyWith(height: 1.2)),
          ...children,
        ],
      ),
    );

    Widget createButton(String key, String label, String sub, CoopNetwork network, {required bool primary}) => NfButton(
      _busy == key ? 'Creating...' : label,
      kind: primary ? BtnKind.primary : BtnKind.normal,
      expand: true,
      sub: Text(sub, textAlign: TextAlign.center, style: Nf.ui(size: Nf.fsSm, color: primary ? Nf.text : Nf.muted, height: 1.2)),
      onPressed: ready ? () => _create(key, network) : null,
    );
    final create = plate('Create a game', [
      if (!compact) Text('Up to three friends can join. It runs on your device.', style: hint),
      SizedBox(height: gap),
      if (online) createButton(_online, 'Create online', 'You get a room code to send to your friends', widget.online, primary: true),
      if (online && local) const SizedBox(height: Nf.s2),
      if (local) createButton(_local, 'Create on this network', 'For friends on the same Wi-Fi, no code needed', widget.network, primary: !online),
      ...alert(join: false),
    ]);

    final join = plate('Join a game', [
      Text(online ? 'Type in the room code${local ? ' or address' : ''} the host gave you.' : 'Type in the address the host gave you.', style: hint),
      const SizedBox(height: Nf.s2),
      Row(
        children: [
          Expanded(
            child: IronField(
              controller: _address,
              label: online ? (local ? 'Room code or address' : 'Room code') : 'Address',
              hint: online ? 'For example K7MPX' : 'For example 192.168.1.20',
              address: true,
              onSubmitted: _joinTyped,
            ),
          ),
          const SizedBox(width: Nf.s2),
          // burns once there is something to join
          ValueListenableBuilder(
            valueListenable: _address,
            builder: (context, value, _) {
              final typed = value.text.trim().isNotEmpty;
              return NfButton(
                _busy == _typed ? 'Joining...' : 'Join',
                kind: typed ? BtnKind.primary : BtnKind.normal,
                onPressed: ready && typed ? () => _joinTyped(_address.text) : null,
              );
            },
          ),
        ],
      ),
      ...alert(join: true),
      if (local) ...[
        SizedBox(height: gap),
        const NfLabel('Games on your network'),
        if (_found.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Nf.s1),
            child: Text('None yet. They appear here by themselves.', style: hint),
          )
        else
          for (final f in _found)
            Padding(
              padding: const EdgeInsets.only(top: Nf.s2),
              child: _FoundRow(f, joining: _busy == f.address, onJoin: ready && f.info.build == buildId && f.info.players < f.info.max ? () => _join(f.address, widget.network, f.address) : null),
            ),
      ],
    ]);

    final name = Panel(
      width: w,
      padding: EdgeInsets.symmetric(horizontal: compact ? Nf.s3 : Nf.s5, vertical: compact ? Nf.s1 : Nf.s3),
      child: Row(
        children: [
          const NfLabel('Your name'),
          const SizedBox(width: Nf.s3),
          Expanded(child: IronField(controller: _name, label: 'Your name', hint: 'Player', maxLength: maxNameLength)),
          if (wide) ...[const SizedBox(width: Nf.s3), Text('This is what your team sees.', style: hint)],
        ],
      ),
    );
    final ways = SizedBox(
      width: w,
      child: wide
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: create),
                  SizedBox(width: gap),
                  Expanded(child: join),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [create, SizedBox(height: gap), join],
            ),
    );
    final back = NfButton('Back', size: compact ? BtnSize.sm : BtnSize.md, onPressed: widget.onBack);
    return ScreenLayer(
      gap: gap,
      children: [
        if (compact)
          SizedBox(
            width: w,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const ScreenTitle('Co-op'),
                Align(alignment: Alignment.centerLeft, child: back),
              ],
            ),
          )
        else
          const ScreenTitle('Co-op'),
        if (_message case final message?) _Alert(message),
        name,
        ways,
        if (!compact) back,
      ],
    );
  }
}

/// What went wrong, read out by screen readers as it appears.
class _Alert extends StatelessWidget {
  final String text;
  const _Alert(this.text);

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(text, style: Nf.ui(size: Nf.fsSm, color: Nf.red, weight: FontWeight.w600, height: 1.3)),
  );
}

/// A lobby on the network: whose it is, how full, and Join.
class _FoundRow extends StatelessWidget {
  final FoundLobby lobby;
  final bool joining;
  final VoidCallback? onJoin;
  const _FoundRow(this.lobby, {required this.joining, required this.onJoin});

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
                Text(cleanName(i.host), maxLines: 1, overflow: TextOverflow.ellipsis, style: Nf.ui(weight: FontWeight.w700)),
                Text(
                  i.build == buildId ? '${i.players} of ${i.max} players' : 'Another version of the game',
                  style: Nf.ui(size: Nf.fsSm, color: Nf.muted),
                ),
              ],
            ),
          ),
          NfButton(joining ? 'Joining...' : 'Join', size: BtnSize.sm, kind: BtnKind.primary, onPressed: onJoin),
        ],
      ),
    );
  }
}

/// A text field engraved into the plate; its rim burns while it has the focus.
class IronField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;

  /// For screen readers.
  final String? label;
  final int maxLength;
  final bool address;
  final ValueChanged<String>? onSubmitted;
  const IronField({super.key, required this.controller, required this.hint, this.label, this.maxLength = 60, this.address = false, this.onSubmitted});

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
    child: Semantics(
      label: widget.label,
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
    ),
  );
}
