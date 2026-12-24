// MSI Afterburner / RTSS-style in-game performance overlay (F3 or Settings).
// Shows live FPS, 1% low, build/raster/sim/draw timings, entity counts,
// active quality tier, a live frametime sparkline graph, and REC / Export
// controls so any run can be recorded and saved to a JSON report file.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../perf/perf_recorder.dart';
import 'theme.dart';

class PerfOverlay extends StatefulWidget {
  final PerfRecorder recorder;
  final VoidCallback onToggleRecord;
  final Future<String?> Function() onExport;

  const PerfOverlay({
    super.key,
    required this.recorder,
    required this.onToggleRecord,
    required this.onExport,
  });

  @override
  State<PerfOverlay> createState() => _PerfOverlayState();
}

class _PerfOverlayState extends State<PerfOverlay> {
  String? _status;

  Future<void> _export() async {
    setState(() => _status = 'Saving…');
    try {
      final name = await widget.onExport();
      if (!mounted) return;
      setState(() => _status = name != null ? 'Saved $name' : null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = 'Export failed');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PerfLiveStats>(
      valueListenable: widget.recorder.live,
      builder: (context, s, _) {
        final fpsColor = s.fps >= (s.fpsCap == 30 ? 27 : 52)
            ? const Color(0xff72e088)
            : s.fps >= (s.fpsCap == 30 ? 20 : 35)
                ? const Color(0xfff5c056)
                : const Color(0xffff5c6c);
        final mono = Nf.ui(size: 11, color: Nf.text, height: 1.32).copyWith(fontFeatures: Nf.tabular);
        final dim = Nf.ui(size: 10.5, color: Nf.muted, height: 1.3).copyWith(fontFeatures: Nf.tabular);
        final scaleTag = s.webScale < 0.99
            ? '${(s.webScale * 100).round()}%'
            : s.worldScale < 0.99
                ? '${(s.worldScale * 100).round()}%'
                : '100%';
        return Container(
          width: 268,
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
            color: const Color.fromRGBO(6, 8, 16, 0.86),
            border: Border.all(color: s.recording ? const Color(0x99ff4d5a) : const Color(0x6694705a)),
            borderRadius: BorderRadius.circular(Nf.rSm),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('${s.fps.toStringAsFixed(0)} FPS', style: mono.copyWith(color: fpsColor, fontWeight: FontWeight.w700, fontSize: 12.5)),
                  const SizedBox(width: 8),
                  Text('1% ${s.onePercentLowFps.toStringAsFixed(0)}', style: dim),
                  const SizedBox(width: 8),
                  Text('${s.frameMs.toStringAsFixed(1)} ms', style: mono),
                  const Spacer(),
                  _Pill(
                    label: s.recording ? 'STOP' : 'REC',
                    color: s.recording ? const Color(0xffff5260) : Nf.ember,
                    dot: s.recording,
                    onTap: widget.onToggleRecord,
                  ),
                  if (widget.recorder.hasReport) ...[
                    const SizedBox(width: 4),
                    _Pill(label: 'SAVE', color: Nf.gold, onTap: _export),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 36,
                width: double.infinity,
                child: CustomPaint(painter: _FrametimeGraph(widget.recorder, s.fpsCap)),
              ),
              const SizedBox(height: 4),
              Text(
                'UI   ${s.buildMs.toStringAsFixed(1)} ms  (max ${s.worstBuildMs.toStringAsFixed(1)})   '
                'SIM ${s.simMs.toStringAsFixed(2)}  DRW ${s.drawMs.toStringAsFixed(2)}',
                style: mono,
              ),
              Text(
                'GPU  ${s.rasterMs.toStringAsFixed(1)} ms  (max ${s.worstRasterMs.toStringAsFixed(1)})   '
                'slow ${s.slowFrames}/${s.windowFrames}',
                style: mono,
              ),
              Text(
                'W${s.wave}  E:${s.enemies}  P:${s.projectiles}  G:${s.pickups}  FX:${s.particles}  T:${s.texts}',
                style: dim,
              ),
              Text(
                '${s.quality.name.toUpperCase()}(${s.preset.name})  $scaleTag  ${s.fpsCap > 0 ? '${s.fpsCap}Hz' : 'MAX'}  ${s.physW}×${s.physH}@${s.dpr.toStringAsFixed(1)}',
                style: dim,
              ),
              if (s.recording || _status != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    s.recording
                        ? 'REC ${s.recordedSec.toStringAsFixed(0)}s · ${s.recordedFrames} frames (F4 stop)'
                        : _status!,
                    overflow: TextOverflow.ellipsis,
                    style: dim.copyWith(color: s.recording ? const Color(0xffff8a93) : Nf.gold),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;
  final bool dot;
  final VoidCallback onTap;
  const _Pill({required this.label, required this.color, this.dot = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          border: Border.all(color: color.withValues(alpha: 0.7)),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            Text(label, style: Nf.ui(size: 9.5, weight: FontWeight.w700, color: color, height: 1.1)),
          ],
        ),
      ),
    );
  }
}

/// Live frametime sparkline (green <=16.7ms, amber <=33.3ms, red >33.3ms) with
/// 16.7 ms and 33.3 ms reference lines and raster-time shading underneath.
class _FrametimeGraph extends CustomPainter {
  final PerfRecorder recorder;
  final int fpsCap;
  _FrametimeGraph(this.recorder, this.fpsCap);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0x66000000);
    canvas.drawRect(Offset.zero & size, bg);

    const maxMs = 50.0;
    double yOf(double ms) => size.height * (1.0 - (ms.clamp(0.0, maxMs) / maxMs));

    // Reference lines: 16.7 ms (60 fps) and 33.3 ms (30 fps).
    final line60 = Paint()
      ..color = const Color(0x5572e088)
      ..strokeWidth = 1;
    final line30 = Paint()
      ..color = const Color(0x55f5c056)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, yOf(16.67)), Offset(size.width, yOf(16.67)), line60);
    canvas.drawLine(Offset(0, yOf(33.33)), Offset(size.width, yOf(33.33)), line30);

    final count = recorder.graphCount;
    if (count < 2) return;
    final n = PerfRecorder.graphLength;
    final stepX = size.width / (n - 1);
    final start = (recorder.graphHead - count + n) % n;

    final rasterPaint = Paint()
      ..color = const Color(0x444fa3ff)
      ..strokeWidth = math.max(1.0, stepX);
    final linePaint = Paint()
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    Offset? prev;
    for (var i = 0; i < count; i++) {
      final idx = (start + i) % n;
      final x = (n - count + i) * stepX;
      final ms = recorder.graphFrameMs[idx];
      final rMs = recorder.graphRasterMs[idx];
      if (rMs > 0.2) {
        canvas.drawLine(Offset(x, size.height), Offset(x, yOf(rMs)), rasterPaint);
      }
      final pt = Offset(x, yOf(ms));
      if (prev != null) {
        final warn = fpsCap == 30 ? 36.0 : 18.5;
        final bad = fpsCap == 30 ? 46.0 : 34.0;
        linePaint.color = ms <= warn
            ? const Color(0xff72e088)
            : ms <= bad
                ? const Color(0xfff5c056)
                : const Color(0xffff5c6c);
        canvas.drawLine(prev, pt, linePaint);
      }
      prev = pt;
    }
  }

  @override
  bool shouldRepaint(_FrametimeGraph old) => true;
}
