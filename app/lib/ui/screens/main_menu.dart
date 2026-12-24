// Main menu: the title and the menu entries (Continue / New run / Codex /
// Settings / Patch notes, save export / import) down the left side, beside
// the heroes' fire (vigil.dart); controls and links along the foot.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// The outline colour of the figures (heroes/shared.dart).
const _ink = Color(0xff0b0910);

/// Marks the title "Pre-release". Turn off for the final version.
const _preRelease = true;

class MainMenu extends StatelessWidget {
  final String? continueInfo;
  final String? saveMessage;
  final bool saveMessageError;
  final bool touch;
  final VoidCallback onContinue, onNewRun, onCodex, onSettings, onExport, onImport;
  final VoidCallback? onExportPerf;
  final VoidCallback onPatchNotes;

  /// Null where co-op cannot work (in a browser).
  final VoidCallback? onCoop;
  final bool unreadPatch;

  /// The top-right corner control (the winter scenery toggle).
  final Widget corner;

  const MainMenu({
    super.key,
    required this.continueInfo,
    required this.saveMessage,
    required this.saveMessageError,
    required this.touch,
    required this.onContinue,
    required this.onNewRun,
    required this.onCodex,
    required this.onSettings,
    required this.onPatchNotes,
    this.onCoop,
    required this.unreadPatch,
    required this.onExport,
    required this.onImport,
    this.onExportPerf,
    required this.corner,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final row = Nf.splitMenu(size);
    final tall = size.width < size.height * 1.08; // the fire burns below the menu
    final logo = row ? (size.height * 0.2).clamp(56.0, 96.0) : math.min(size.width * (tall ? 0.21 : 0.095), size.height * 0.19).clamp(56.0, 168.0);
    final entry = row ? 26.0 : (logo * 0.27).clamp(26.0, 40.0);
    final minor = row ? 20.0 : entry * 0.8;
    final saved = continueInfo != null;
    // small words cross the scene's horizon: a hard ink edge keeps them legible
    const edge = [Shadow(color: _ink, offset: Offset(0, 1.5)), Shadow(color: _ink, blurRadius: 5), Shadow(color: _ink, blurRadius: 5)];
    final small = Nf.display(size: row ? 16 : 18, weight: FontWeight.w500, color: Nf.muted).copyWith(shadows: edge);
    final lesser = [
      if (row && onCoop != null) MenuEntry('Co-op', size: minor, onPressed: onCoop!),
      MenuEntry('Codex', size: minor, onPressed: onCodex),
      MenuEntry('Settings', size: minor, onPressed: onSettings),
      MenuEntry('Patch notes', size: minor, onPressed: onPatchNotes, badge: unreadPatch ? const _Seal('New') : null),
    ];
    // words line up with the title: pull each entry back by its own padding
    Widget flush(double size, Widget child) => Transform.translate(offset: Offset(-size * 0.6, 0), child: child);
    final menu = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Title(size: logo),
        SizedBox(height: row ? Nf.s2 : logo * 0.24),
        if (saved) ...[
          flush(entry, MenuEntry('Continue', primary: true, autofocus: true, size: entry, sub: continueInfo, onPressed: onContinue)),
          SizedBox(height: row ? 0 : Nf.s1),
        ],
        flush(entry, MenuEntry('New run', primary: !saved, autofocus: !saved, size: entry, onPressed: onNewRun)),
        if (onCoop != null && !row) flush(entry, MenuEntry('Co-op', size: entry, onPressed: onCoop!)),
        SizedBox(height: row ? 0 : Nf.s2),
        if (row) flush(minor, Row(mainAxisSize: MainAxisSize.min, children: lesser)) else for (final e in lesser) flush(minor, e),
        SizedBox(height: row ? 0 : Nf.s2),
        Wrap(
          spacing: Nf.s5,
          children: [
            if (saved) _TextAction('Export save', style: small, onTap: onExport),
            _TextAction('Import save', style: small, onTap: onImport),
            if (onExportPerf != null) _TextAction('Export perf', style: small, onTap: onExportPerf!),
          ],
        ),
        if (saveMessage != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(
              saveMessage!,
              style: Nf.ui(size: Nf.fsSm, color: saveMessageError ? Nf.red : Nf.green).copyWith(shadows: edge),
            ),
          ),
      ],
    );
    final side = row || tall ? Nf.s5 : (size.width * 0.055).clamp(Nf.s5, 120.0);
    return SafeArea(
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) => SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(side, Nf.s2, Nf.s4, 0),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - Nf.s2)),
                      child: Align(alignment: Alignment(-1, tall ? -0.75 : (row ? 0 : -0.45)), child: menu),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(side, Nf.s2, Nf.s4, row ? Nf.s2 : Nf.s4),
                child: _Footer(touch: touch, small: row || tall),
              ),
            ],
          ),
          screenCorner(corner),
        ],
      ),
    );
  }
}

/// The name, inked like the figures beside it: a heavy outline, bone on the
/// night's side and lit by the fire on the other.
class _Title extends StatelessWidget {
  final double size;
  const _Title({required this.size});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _word('Nightfall', size, FontWeight.w900, size * 0.005),
      // tucked up between the descenders
      Padding(
        padding: EdgeInsets.only(left: size * 0.04),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _word('Survivors', size * 0.46, FontWeight.w900, size * 0.012),
            if (_preRelease) ...[SizedBox(width: size * 0.16), _Seal('Pre-release', size: (size * 0.17).clamp(14.0, 22.0))],
          ],
        ),
      ),
    ],
  );

  Widget _word(String text, double size, FontWeight weight, double spacing) {
    final style = Nf.display(size: size, weight: weight, spacing: spacing).copyWith(height: 0.98);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ExcludeSemantics(
          child: Text(
            text,
            style: TextStyle(
              fontFamily: style.fontFamily,
              fontSize: size,
              fontWeight: weight,
              letterSpacing: spacing,
              height: 0.98,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeJoin = StrokeJoin.round
                ..strokeWidth = math.max(5, size * 0.1)
                ..color = _ink,
            ),
          ),
        ),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment(-1, -0.25),
            end: Alignment(1, 0.25),
            colors: [Color(0xffd3cbd2), Color(0xfff3e6cd), Color(0xffffd08c), Color(0xffff9f55)],
            stops: [0, 0.42, 0.8, 1],
          ).createShader(r),
          child: Text(text, style: style),
        ),
      ],
    );
  }
}

/// A small ember seal: unread patch notes, the pre-release mark.
class _Seal extends StatelessWidget {
  final String text;
  final double size;
  const _Seal(this.text, {this.size = 14});

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(size * 0.43, 0, size * 0.43, size * 0.14),
    decoration: ShapeDecoration(
      color: Nf.ember,
      shape: Nf.chamfer(Nf.rSm, color: Nf.emberHot),
      shadows: Nf.emberGlow(0.6),
    ),
    child: Text(
      text,
      style: Nf.display(size: size, weight: FontWeight.w700, color: const Color(0xff2a1206)),
    ),
  );
}

/// A quiet secondary action under the menu (save export / import).
class _TextAction extends StatefulWidget {
  final String label;
  final TextStyle style;
  final VoidCallback onTap;
  const _TextAction(this.label, {required this.style, required this.onTap});

  @override
  State<_TextAction> createState() => _TextActionState();
}

class _TextActionState extends State<_TextAction> with TickerProviderStateMixin, IronMotion<_TextAction> {
  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    mouseCursor: SystemMouseCursors.click,
    onShowHoverHighlight: hoverChanged,
    onShowFocusHighlight: focusChanged,
    actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(widget.onTap))},
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => fire(widget.onTap),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Nf.s2),
        child: AnimatedBuilder(
          animation: motion,
          builder: (context, _) => Text(
            widget.label,
            style: widget.style.copyWith(color: Color.lerp(widget.style.color, Nf.emberHot, math.min(1.0, heat.value + flare.value))),
          ),
        ),
      ),
    ),
  );
}

/// Controls on the left, the bug report and the copyright on the right.
class _Footer extends StatelessWidget {
  final bool touch, small;
  const _Footer({required this.touch, required this.small});

  @override
  Widget build(BuildContext context) {
    final size = small ? 13.0 : Nf.fsSm;
    final what = Nf.ui(size: size, color: Nf.muted);
    final key = Nf.ui(size: size, color: Nf.text, weight: FontWeight.w700);
    final controls = touch
        ? const [('Left side', 'move'), ('★', 'ability'), ('»', 'dash'), ('❚❚', 'pause')]
        : const [('WASD', 'move'), ('Mouse', 'aim'), ('Space', 'ability'), ('Shift', 'dash'), ('Esc', 'pause'), ('M', 'mute'), ('F11', 'fullscreen')];
    final help = Wrap(
      spacing: small ? Nf.s3 : Nf.s4,
      runSpacing: 2,
      children: [
        for (final (k, w) in controls)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: k, style: key),
                TextSpan(text: ' $w', style: what),
              ],
            ),
          ),
      ],
    );
    final faint = Nf.ui(size: small ? Nf.fsXs : Nf.fsSm, color: Nf.faint);
    Widget link(String text, String url) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
        child: Text(text, style: faint),
      ),
    );
    final links = Wrap(
      spacing: Nf.s4,
      children: [
        link('Report a bug', 'https://github.com/cucu0628/slopfall/issues/new?template=bug_report.yml'),
        link('© 2026 cucu0628. All rights reserved', 'https://github.com/cucu0628'),
      ],
    );
    if (MediaQuery.sizeOf(context).width < 700) {
      return SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            help,
            const SizedBox(height: Nf.s1),
            links,
          ],
        ),
      );
    }
    return Row(
      children: [
        Expanded(child: help),
        const SizedBox(width: Nf.s4),
        links,
      ],
    );
  }
}
