// Settings: the master volume and how much the interface animates. Opened
// from the main menu and from the pause screen; Back (or Esc) returns there.

import 'package:flutter/material.dart';

import '../../render/quality.dart';
import '../theme.dart';

class SettingsScreen extends StatelessWidget {
  final double volume; // 0..1
  final bool muted;
  final ValueChanged<double> onVolume;
  final VoidCallback onToggleMute;
  final bool simpleAnimations;
  final ValueChanged<bool> onAnimations;
  final QualityPreset qualityPreset;
  final ValueChanged<QualityPreset>? onQuality;
  final FpsCap fpsCap;
  final ValueChanged<FpsCap>? onFpsCap;
  final bool perfOverlay;
  final ValueChanged<bool>? onPerfOverlay;
  final bool perfRecord;
  final ValueChanged<bool>? onPerfRecord;
  final bool hasPerfReport;
  final Future<String?> Function()? onExportPerf;
  final VoidCallback onBack;
  /// Over a paused run instead of the menu.
  final bool overlay;
  /// The top-right corner control (the winter scenery toggle).
  final Widget? corner;

  const SettingsScreen({
    super.key,
    required this.volume,
    required this.muted,
    required this.onVolume,
    required this.onToggleMute,
    required this.simpleAnimations,
    required this.onAnimations,
    this.qualityPreset = QualityPreset.auto,
    this.onQuality,
    this.fpsCap = FpsCap.auto,
    this.onFpsCap,
    this.perfOverlay = false,
    this.onPerfOverlay,
    this.perfRecord = false,
    this.onPerfRecord,
    this.hasPerfReport = false,
    this.onExportPerf,
    required this.onBack,
    this.overlay = false,
    this.corner,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = Nf.compact(context);
    final twoCol = compact && size.width >= 600;
    final w = (size.width - MediaQuery.paddingOf(context).horizontal - Nf.s4 * 2).clamp(0.0, twoCol ? 700.0 : 600.0);
    final back = NfButton('Back', size: compact ? BtnSize.sm : BtnSize.md, onPressed: onBack, autofocus: true);
    final choices = [
      _Choice(
        title: 'Full',
        desc: 'Cards burn in, snow falls and flames flicker.',
        selected: !simpleAnimations,
        onTap: () => onAnimations(false),
      ),
      _Choice(
        title: 'Simple',
        desc: 'Quick fades and still flames, for weaker devices.',
        selected: simpleAnimations,
        onTap: () => onAnimations(true),
      ),
    ];
    final gap = compact ? Nf.s2 : Nf.s4;
    final hasPerf = onQuality != null || onFpsCap != null || onPerfOverlay != null || onPerfRecord != null;
    final soundAndAnim = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const NfLabel('Sound'),
        const SizedBox(height: Nf.s1),
        _VolumeRow(volume: volume, muted: muted, onChanged: onVolume, onToggleMute: onToggleMute),
        SizedBox(height: gap),
        const NfLabel('Animations'),
        const SizedBox(height: Nf.s2),
        if (!twoCol && w >= 420)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: choices[0]),
              const SizedBox(width: Nf.s3),
              Expanded(child: choices[1]),
            ]),
          )
        else ...[
          choices[0],
          const SizedBox(height: Nf.s2),
          choices[1],
        ],
        if (Nf.still(context)) ...[
          const SizedBox(height: Nf.s2),
          Text('Your system asks for reduced motion, so the interface stays still with either choice.',
              style: Nf.ui(size: Nf.fsSm, color: Nf.muted, height: 1.35)),
        ],
      ],
    );
    final perfSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onQuality != null) ...[
          const NfLabel('Graphics'),
          const SizedBox(height: Nf.s2),
          Wrap(
            spacing: Nf.s2,
            runSpacing: Nf.s1,
            children: [
              for (final p in QualityPreset.values)
                _Chip(label: p.label, selected: qualityPreset == p, onTap: () => onQuality!(p)),
            ],
          ),
          const SizedBox(height: Nf.s1),
          Text(qualityPreset.desc, style: Nf.ui(size: Nf.fsXs, color: Nf.muted)),
        ],
        if (onFpsCap != null) ...[
          SizedBox(height: gap),
          const NfLabel('Frame cap'),
          const SizedBox(height: Nf.s1),
          Wrap(
            spacing: Nf.s2,
            runSpacing: Nf.s1,
            children: [
              for (final c in FpsCap.values)
                _Chip(label: c == FpsCap.auto ? 'Auto' : '${c.hz} FPS', selected: fpsCap == c, onTap: () => onFpsCap!(c)),
            ],
          ),
          const SizedBox(height: Nf.s1),
          Text('Auto caps to 30 FPS on Potato (sim always 60 Hz).', style: Nf.ui(size: Nf.fsXs, color: Nf.muted)),
        ],
        if (onPerfOverlay != null || onPerfRecord != null) ...[
          SizedBox(height: gap),
          const NfLabel('Performance monitor'),
          const SizedBox(height: Nf.s1),
          Wrap(
            spacing: Nf.s2,
            runSpacing: Nf.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (onPerfOverlay != null)
                _Chip(label: 'HUD overlay (F3)', selected: perfOverlay, onTap: () => onPerfOverlay!(!perfOverlay)),
              if (onPerfRecord != null)
                _Chip(label: 'Record runs (F4)', selected: perfRecord, onTap: () => onPerfRecord!(!perfRecord)),
              if (hasPerfReport && onExportPerf != null)
                NfButton('Export perf', size: BtnSize.sm, onPressed: () => onExportPerf!()),
            ],
          ),
        ],
      ],
    );
    final panel = Panel(
      width: w,
      rivets: !compact,
      padding: EdgeInsets.fromLTRB(compact ? Nf.s4 : Nf.s5, compact ? Nf.s3 : Nf.s5, compact ? Nf.s4 : Nf.s5, compact ? Nf.s3 : Nf.s5),
      child: twoCol && hasPerf
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: soundAndAnim),
                Container(width: 1, height: 210, margin: const EdgeInsets.symmetric(horizontal: Nf.s4), color: Nf.line),
                Expanded(child: perfSection),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                soundAndAnim,
                if (hasPerf) ...[SizedBox(height: gap), perfSection],
              ],
            ),
    );
    return ScreenLayer(
      overlay: overlay,
      gap: compact ? Nf.s3 : Nf.s4,
      corners: [if (corner != null) screenCorner(corner!)],
      children: compact
          ? [
              // short screens: Back beside the title
              SizedBox(
                width: w,
                child: Stack(alignment: Alignment.center, children: [
                  const ScreenTitle('Settings'),
                  Align(alignment: Alignment.centerLeft, child: back),
                ]),
              ),
              panel,
            ]
          : [const ScreenTitle('Settings'), panel, back],
    );
  }
}

/// Mute button, slider and the level.
class _VolumeRow extends StatelessWidget {
  final double volume;
  final bool muted;
  final ValueChanged<double> onChanged;
  final VoidCallback onToggleMute;
  const _VolumeRow({required this.volume, required this.muted, required this.onChanged, required this.onToggleMute});

  @override
  Widget build(BuildContext context) {
    final silent = muted || volume == 0;
    final icon = silent ? Icons.volume_off_rounded : (volume < 0.5 ? Icons.volume_down_rounded : Icons.volume_up_rounded);
    return Row(children: [
      IronIconButton(icon: icon, tooltip: silent ? 'Sound on (M)' : 'Mute (M)', onPressed: onToggleMute),
      const SizedBox(width: Nf.s2),
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: silent ? Nf.faint : Nf.ember,
            inactiveTrackColor: const Color(0xff3a2e29),
            thumbColor: silent ? Nf.muted : Nf.emberHot,
            overlayColor: Nf.ember.withValues(alpha: 0.12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
          ),
          child: Slider(
            value: volume.clamp(0.0, 1.0),
            onChanged: onChanged,
            semanticFormatterCallback: (v) => 'Volume ${(v * 100).round()} %',
          ),
        ),
      ),
      SizedBox(
        width: 58,
        child: Text(
          muted ? 'Muted' : '${(volume * 100).round()}%',
          textAlign: TextAlign.right,
          style: Nf.ui(size: Nf.fsMd, weight: FontWeight.w700, color: silent ? Nf.muted : Nf.text).copyWith(fontFeatures: Nf.tabular),
        ),
      ),
    ]);
  }
}

/// One of the animation choices: an iron plate with a diamond mark that
/// burns when it is the chosen one.
class _Choice extends StatefulWidget {
  final String title, desc;
  final bool selected;
  final VoidCallback onTap;
  const _Choice({required this.title, required this.desc, required this.selected, required this.onTap});

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> with TickerProviderStateMixin, IronMotion<_Choice> {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    final sel = w.selected;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: sel,
      button: true,
      label: w.title,
      hint: w.desc,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: hoverChanged,
        onShowFocusHighlight: focusChanged,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => fire(w.onTap))},
        child: GestureDetector(
          onTapDown: (_) => pressChanged(true),
          onTapCancel: () => pressChanged(false),
          onTapUp: (_) => pressChanged(false),
          onTap: () => fire(w.onTap),
          child: AnimatedBuilder(
            animation: motion,
            builder: (context, _) {
              final k = heat.value, f = flare.value, fo = focusHeat.value;
              final rim = sel ? Nf.ember : Color.lerp(Nf.line, const Color(0xff8a5f42), k)!;
              return Transform.translate(
                offset: Offset(0, 1.5 * seat.value),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(Nf.s3, Nf.s2, Nf.s3, Nf.s3),
                  decoration: ShapeDecoration(
                    shape: Nf.chamfer(Nf.rMd, color: Color.lerp(rim, Nf.emberHot, fo)!, width: sel || fo > 0 ? 1.5 : 1),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: sel
                          ? [Color.lerp(const Color(0xff3a2418), const Color(0xff4a2c1a), f)!, const Color(0xff1a1213)]
                          : [Color.lerp(const Color(0xff231c1e), const Color(0xff2c2325), k)!, const Color(0xff141012)],
                    ),
                    shadows: sel ? Nf.emberGlow(0.45 + 0.6 * f) : null,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      CustomPaint(size: const Size(14, 14), painter: _Mark(sel)),
                      const SizedBox(width: Nf.s2),
                      Text(w.title, style: Nf.display(size: 21, color: sel ? Nf.emberHot : Color.lerp(Nf.text, Nf.emberHot, k)!).copyWith(height: 1.2)),
                    ]),
                    const SizedBox(height: 2),
                    Text(w.desc, style: Nf.ui(size: Nf.fsSm, color: sel ? Nf.text : Nf.muted, height: 1.35)),
                  ]),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A diamond stud: hollow iron, or burning for the chosen option.
class _Mark extends CustomPainter {
  final bool on;
  const _Mark(this.on);

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final r = s.width / 2 - 1;
    final path = Path()
      ..moveTo(o.dx, o.dy - r)
      ..lineTo(o.dx + r, o.dy)
      ..lineTo(o.dx, o.dy + r)
      ..lineTo(o.dx - r, o.dy)
      ..close();
    if (on) {
      c.drawPath(path, Paint()..color = Nf.emberHot);
      c.drawCircle(o, r * 0.32, Paint()..color = const Color(0xfffff0cf));
    } else {
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xff6e5a4c),
      );
    }
  }

  @override
  bool shouldRepaint(_Mark old) => old.on != on;
}

/// Compact toggle / option chip in the same forged-iron style.
class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Nf.s3, vertical: 5),
          decoration: ShapeDecoration(
            shape: Nf.chamfer(Nf.rSm, color: selected ? Nf.ember : Nf.line, width: selected ? 1.5 : 1),
            color: selected ? const Color(0xff3a2418) : const Color(0xff1b161b),
          ),
          child: Text(
            label,
            style: Nf.ui(size: Nf.fsSm, weight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? Nf.emberHot : Nf.muted),
          ),
        ),
      ),
    );
  }
}
