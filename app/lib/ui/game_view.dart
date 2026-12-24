// The game canvas: a ticker (or, with a frame rate limit, every nth refresh of
// the screen) advances the session every rendered frame and a custom painter draws it. Mouse position
// and buttons feed the input.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/session.dart';
import '../perf/perf_recorder.dart';
import 'theme.dart';

class GameView extends StatefulWidget {
  final Session session;

  /// Called on any pointer press (audio unlock, touch detection).
  final void Function(PointerDownEvent e)? onPointerDown;

  /// Optional live performance monitor & run profiler.
  final PerfRecorder? perf;

  /// An overlay (level up, pause, game over) covers the run: the last frame
  /// is kept as one image instead of redrawing the whole world every frame,
  /// so the overlay's own animations stay smooth on phones.
  final bool frozen;

  const GameView({super.key, required this.session, this.onPointerDown, this.perf, this.frozen = false});

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Timer? _capTimer;
  int? _capFrame;
  int _every = 1; // refreshes of the screen per frame
  Duration _skip = Duration.zero;
  final ValueNotifier<int> _frame = ValueNotifier(0);
  final _Still _still = _Still();
  Duration _last = Duration.zero;

  // A minimized window gets no frames, but a co-op run has to go on: the
  // others may be playing on this very machine's clock.
  Timer? _backup;
  final Stopwatch _sinceUpdate = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTicker)..start();
    _setBackup();
  }

  /// Every refresh of the screen, or evenly every second, third... one when the
  /// frame rate is limited. In a browser the page does the limiting.
  void _syncDriver() {
    final cap = kIsWeb || _unseen < 5 ? 0 : widget.session.renderer.effectiveFpsCap;
    var hz = View.of(context).display.refreshRate;
    if (hz <= 0) hz = 60;
    final every = cap == 0 ? 1 : math.max(1, (hz / cap + 0.05).floor());
    if (every == _every && (_ticker.isActive || _capTimer != null || _capFrame != null)) return;
    _stopDriver();
    _every = every;
    _last = Duration.zero;
    if (every == 1) {
      _ticker.start();
    } else {
      _skip = Duration(microseconds: ((every - 0.5) * 1e6 / hz).round());
      _nextFrame();
    }
  }

  void _stopDriver() {
    _capTimer?.cancel();
    _capTimer = null;
    if (_capFrame != null) SchedulerBinding.instance.cancelFrameCallbackWithId(_capFrame!);
    _capFrame = null;
    if (_ticker.isActive) _ticker.stop();
  }

  /// Sleeps through the refreshes to leave out and asks for the one after: no
  /// frame is made in between, and the pictures stay in step with the screen.
  void _nextFrame() {
    _capTimer = Timer(_skip, () {
      _capTimer = null;
      _capFrame = SchedulerBinding.instance.scheduleFrameCallback((now) {
        _capFrame = null;
        _nextFrame();
        _onTicker(now);
      });
    });
  }

  void _setBackup() {
    _backup?.cancel();
    _backup = widget.session.coop == null
        ? null
        : Timer.periodic(const Duration(milliseconds: 16), (_) {
            final idle = _sinceUpdate.elapsedMicroseconds / 1e6;
            if (!_backupOn && idle < 0.2) return;
            _backupOn = true;
            _sinceUpdate.reset();
            widget.session.update(idle);
          });
  }

  bool _backupOn = false; // frames have stopped, the timer runs the game

  // A run starts behind a dark veil: the bitmaps of its first moments are made
  // then, and not while the player is already fighting.
  double _ready = 0, _preparing = 0, _veil = 1;
  int _stuck = 0, _unseen = 0;
  static const _patience = 3.0; // seconds; then it starts with what there is

  /// One more slice of the preparation. The first pictures of the run are part
  /// of it: everything is drawn for the first time in them.
  bool _prepare(double dt) {
    if (_ready >= 1) return _unseen++ >= 4;
    final s = widget.session;
    if (s.renderer.w <= 0) return false;
    _preparing += dt;
    final done = s.renderer.prepare(s.state, s.me);
    _stuck = done > _ready ? 0 : _stuck + 1;
    _ready = _preparing > _patience || _stuck > 20 ? 1 : math.max(_ready, done);
    return false;
  }

  void _onTicker(Duration elapsed) {
    final dt = _last == Duration.zero ? 1 / 60 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    _stepFrame(dt);
  }

  void _stepFrame(double dt) {
    _backupOn = false;
    _sinceUpdate.reset();
    if (_unseen < 5 && !_prepare(dt)) {
      _frame.value++;
      return;
    }
    _syncDriver();
    _veil = math.max(0, _veil - math.min(dt, 0.05) * 4);
    final s = widget.session;
    final r = s.renderer;
    final p = widget.perf;
    if (!s.paused && !widget.frozen) {
      r.observeFrame(dt);
    }
    s.update(dt);
    if (!widget.frozen || _still.image == null) _frame.value++;
    if (p != null && !s.paused && !widget.frozen) {
      p.recordFrame(
        dtSeconds: dt,
        state: s.state,
        particles: s.fx.particles.length,
        texts: s.fx.texts.length,
        quality: r.qualityLevel,
        preset: r.qualityPreset,
        worldScale: r.nativeWorldScale,
        webScale: r.resolution.scale,
        fpsCap: r.effectiveFpsCap,
        logicalW: r.w,
        logicalH: r.h,
        dpr: r.dpr,
        winter: r.winter,
        coop: s.coop != null,
        charId: s.charId,
      );
    }
  }

  @override
  void didUpdateWidget(GameView old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) {
      // a new run: restart the clock so the first frame doesn't jump
      _stopDriver();
      _ready = _preparing = 0;
      _stuck = _unseen = 0;
      _veil = 1;
      _syncDriver();
      _setBackup();
    }
    if (old.frozen != widget.frozen || !identical(old.session, widget.session)) {
      _still.clear();
      _frame.value++;
    }
  }

  @override
  void dispose() {
    _backup?.cancel();
    _stopDriver();
    _ticker.dispose();
    _frame.dispose();
    _still.clear();
    super.dispose();
  }

  void _mouse(PointerEvent e) {
    if (e.kind != PointerDeviceKind.mouse) return;
    final inp = widget.session.input;
    if (inp == null) return;
    inp.mouseX = e.localPosition.dx;
    inp.mouseY = e.localPosition.dy;
    inp.mouseSeen = true;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerHover: _mouse,
      onPointerMove: _mouse,
      onPointerDown: (e) {
        _mouse(e);
        widget.onPointerDown?.call(e);
        if (e.kind == PointerDeviceKind.mouse && e.buttons & kSecondaryMouseButton != 0) widget.session.input?.rmb = true;
      },
      onPointerUp: (e) {
        if (e.kind == PointerDeviceKind.mouse && e.buttons & kSecondaryMouseButton == 0) widget.session.input?.rmb = false;
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.precise,
        child: LayoutBuilder(
          builder: (context, c) {
            widget.session.renderer
              ..resize(c.maxWidth, c.maxHeight)
              ..dpr = MediaQuery.devicePixelRatioOf(context);
            return RepaintBoundary(
              child: CustomPaint(
                size: Size(c.maxWidth, c.maxHeight),
                painter: _GamePainter(widget.session, _frame, widget.frozen ? _still : null, () => (_ready, _veil)),
                isComplex: true,
                willChange: !widget.frozen,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GamePainter extends CustomPainter {
  final Session session;
  final _Still? still;
  final (double, double) Function() start; // how ready the run is, and how dark
  _GamePainter(this.session, Listenable frame, this.still, this.start) : super(repaint: frame);

  @override
  void paint(Canvas canvas, Size size) {
    session.renderer.resize(size.width, size.height);
    final s = still;
    final (ready, veil) = start();
    if (ready < 1) {
      canvas.drawRect(Offset.zero & size, Paint()..color = Nf.bg);
      final bar = Rect.fromCenter(center: size.center(Offset.zero), width: 140, height: 3);
      canvas.drawRect(bar, Paint()..color = Nf.ember.withValues(alpha: 0.2));
      canvas.drawRect(bar.topLeft & Size(bar.width * ready, bar.height), Paint()..color = Nf.ember);
      return;
    }
    if (s != null) {
      final blur = session.renderer.quality.blurOverlay && !Nf.simpleMotion.value;
      final img = s.capture(session, size, session.renderer.dpr, blur: blur);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      );
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    session.paint(canvas);
    if (veil > 0) canvas.drawRect(Offset.zero & size, Paint()..color = Nf.bg.withValues(alpha: veil));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GamePainter old) => !identical(old.session, session) || old.still != still;
}

/// The frozen frame behind an overlay, optionally blurred like a CSS backdrop filter.
class _Still {
  ui.Image? image;
  Size _size = Size.zero;
  double _dpr = 0;
  bool _blurred = false;

  ui.Image capture(Session session, Size size, double dpr, {required bool blur}) {
    final cached = image;
    if (cached != null && size == _size && dpr == _dpr && blur == _blurred) return cached;
    clear();
    // Quarter-resolution capture: fast and looks soft behind the overlay.
    final k = dpr / 2;
    final w = (size.width * k).ceil().clamp(1, 16384), h = (size.height * k).ceil().clamp(1, 16384);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)
      ..scale(k)
      ..clipRect(Offset.zero & size);
    session.paint(c);
    final pic = rec.endRecording();
    final sharp = pic.toImageSync(w, h);
    pic.dispose();
    if (!blur) {
      _size = size;
      _dpr = dpr;
      _blurred = false;
      return image = sharp;
    }
    final rec2 = ui.PictureRecorder();
    Canvas(rec2).drawImage(sharp, Offset.zero, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 3 * k, sigmaY: 3 * k, tileMode: TileMode.clamp));
    final pic2 = rec2.endRecording();
    final img = pic2.toImageSync(w, h);
    pic2.dispose();
    sharp.dispose();
    _size = size;
    _dpr = dpr;
    _blurred = true;
    return image = img;
  }

  void clear() {
    image?.dispose();
    image = null;
  }
}
