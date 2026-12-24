// MSI Afterburner / RTSS-style live telemetry and full-run profiler.
//
// Captures per-frame intervals, Flutter FrameTiming build/raster durations,
// simulation & draw-recording times, per-layer draw breakdowns and worst
// stutter spikes into flat typed buffers (zero GC churn per frame), then
// exports a self-contained JSON report file for offline bottleneck analysis.

import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:nightfall_sim/nightfall_sim.dart';

import '../render/quality.dart';
import '../storage/kv.dart';
import 'device_info.dart';

/// Live snapshot displayed by the HUD overlay (updated ~4×/s).
class PerfLiveStats {
  final double fps;
  final double onePercentLowFps;
  final double frameMs;
  final double worstFrameMs;
  final double buildMs;
  final double worstBuildMs;
  final double rasterMs;
  final double worstRasterMs;
  final double simMs;
  final double drawMs;
  final int slowFrames;
  final int windowFrames;
  final int wave;
  final int enemies;
  final int projectiles;
  final int pickups;
  final int particles;
  final int texts;
  final QualityLevel quality;
  final QualityPreset preset;
  final double worldScale;
  final double webScale;
  final int fpsCap;
  final int physW, physH;
  final double dpr;
  final bool recording;
  final int recordedFrames;
  final double recordedSec;

  const PerfLiveStats({
    this.fps = 0,
    this.onePercentLowFps = 0,
    this.frameMs = 0,
    this.worstFrameMs = 0,
    this.buildMs = 0,
    this.worstBuildMs = 0,
    this.rasterMs = 0,
    this.worstRasterMs = 0,
    this.simMs = 0,
    this.drawMs = 0,
    this.slowFrames = 0,
    this.windowFrames = 0,
    this.wave = 0,
    this.enemies = 0,
    this.projectiles = 0,
    this.pickups = 0,
    this.particles = 0,
    this.texts = 0,
    this.quality = QualityLevel.high,
    this.preset = QualityPreset.auto,
    this.worldScale = 1,
    this.webScale = 1,
    this.fpsCap = 60,
    this.physW = 0,
    this.physH = 0,
    this.dpr = 1,
    this.recording = false,
    this.recordedFrames = 0,
    this.recordedSec = 0,
  });
}

class _SecondBucket {
  final double wallSec, gameSec;
  final int wave;
  final double fps, onePctLowFps, p95Ms, p99Ms, worstMs;
  final double avgBuildMs, maxBuildMs, avgRasterMs, maxRasterMs, avgSimMs, avgDrawMs;
  final int enemies, projectiles, eprojectiles, pickups, particles, texts, zones, hazards;
  final String quality;
  final double worldScale, webScale;
  final int fpsCap;

  const _SecondBucket({
    required this.wallSec,
    required this.gameSec,
    required this.wave,
    required this.fps,
    required this.onePctLowFps,
    required this.p95Ms,
    required this.p99Ms,
    required this.worstMs,
    required this.avgBuildMs,
    required this.maxBuildMs,
    required this.avgRasterMs,
    required this.maxRasterMs,
    required this.avgSimMs,
    required this.avgDrawMs,
    required this.enemies,
    required this.projectiles,
    required this.eprojectiles,
    required this.pickups,
    required this.particles,
    required this.texts,
    required this.zones,
    required this.hazards,
    required this.quality,
    required this.worldScale,
    required this.webScale,
    required this.fpsCap,
  });

  Map<String, Object?> toJson() => {
        'wallSec': _r2(wallSec),
        'gameSec': _r2(gameSec),
        'wave': wave,
        'fps': _r1(fps),
        'fps1PctLow': _r1(onePctLowFps),
        'p95Ms': _r2(p95Ms),
        'p99Ms': _r2(p99Ms),
        'worstMs': _r2(worstMs),
        'buildAvgMs': _r2(avgBuildMs),
        'buildMaxMs': _r2(maxBuildMs),
        'rasterAvgMs': _r2(avgRasterMs),
        'rasterMaxMs': _r2(maxRasterMs),
        'simAvgMs': _r2(avgSimMs),
        'drawAvgMs': _r2(avgDrawMs),
        'enemies': enemies,
        'projectiles': projectiles,
        'eprojectiles': eprojectiles,
        'pickups': pickups,
        'particles': particles,
        'texts': texts,
        'zones': zones,
        'hazards': hazards,
        'quality': quality,
        'worldScale': _r2(worldScale),
        'webScale': _r2(webScale),
        'fpsCap': fpsCap,
      };
}

class _Spike {
  final double wallSec, gameSec;
  final int wave;
  final double frameMs, buildMs, rasterMs, simMs, drawMs;
  final int enemies, projectiles, pickups, particles;
  final String quality;
  final String tag;

  const _Spike({
    required this.wallSec,
    required this.gameSec,
    required this.wave,
    required this.frameMs,
    required this.buildMs,
    required this.rasterMs,
    required this.simMs,
    required this.drawMs,
    required this.enemies,
    required this.projectiles,
    required this.pickups,
    required this.particles,
    required this.quality,
    required this.tag,
  });

  Map<String, Object?> toJson() => {
        'wallSec': _r2(wallSec),
        'gameSec': _r2(gameSec),
        'wave': wave,
        'frameMs': _r2(frameMs),
        'buildMs': _r2(buildMs),
        'rasterMs': _r2(rasterMs),
        'simMs': _r2(simMs),
        'drawMs': _r2(drawMs),
        'enemies': enemies,
        'projectiles': projectiles,
        'pickups': pickups,
        'particles': particles,
        'quality': quality,
        if (tag.isNotEmpty) 'tag': tag,
      };
}

double _r1(double v) => (v * 10).roundToDouble() / 10;
double _r2(double v) => (v * 100).roundToDouble() / 100;

/// How often each frame length came up, in steps of 0.1 ms. The numbers of a
/// whole run come out of it at the same small price however long the run is.
class FrameHistogram {
  static const int _steps = 5000; // 500 ms, and whatever is longer
  final Uint32List _n = Uint32List(_steps + 1);
  int count = 0;
  double _sum = 0, max = 0;

  void add(double ms) {
    _n[(ms * 10).round().clamp(0, _steps)]++;
    count++;
    _sum += ms;
    if (ms > max) max = ms;
  }

  void clear() {
    _n.fillRange(0, _n.length, 0);
    count = 0;
    _sum = max = 0;
  }

  double get avg => count == 0 ? 0 : _sum / count;
  double _ms(int step) => step == _steps ? max : math.min(max, step / 10);

  List<double> percentiles(List<double> ascending) {
    final out = <double>[];
    var i = 0, seen = _n[0];
    for (final q in ascending) {
      final rank = (count - 1) * q;
      while (seen <= rank && i < _steps) {
        seen += _n[++i];
      }
      out.add(count == 0 ? 0 : _ms(i));
    }
    return out;
  }

  /// Share of the frames longer than [ms], in percent.
  double over(double ms) {
    var n = 0;
    for (var i = (ms * 10).round() + 1; i <= _steps; i++) {
      n += _n[i];
    }
    return count == 0 ? 0 : n * 100 / count;
  }

  /// Frame rate of the longest [tail] of all frames (0.01 is the "1 % low").
  double lowFps(double tail) {
    if (count == 0) return 0;
    final want = math.max(1, (count * tail).ceil());
    var left = want, sum = 0.0;
    for (var i = _steps; i >= 0 && left > 0; i--) {
      final n = math.min(left, _n[i]);
      sum += n * _ms(i);
      left -= n;
    }
    return sum > 0 ? 1000 * want / sum : 0;
  }

  Map<String, double> stats() {
    final [p50, p95, p99] = percentiles(const [0.5, 0.95, 0.99]);
    return {'avg': _r2(avg), 'p50': _r2(p50), 'p95': _r2(p95), 'p99': _r2(p99), 'max': _r2(max)};
  }
}

/// Central performance telemetry collector shared by [GameView], [Session],
/// [Renderer] and [PerfOverlay].
class PerfRecorder {
  static const int graphLength = 120;
  static const int _maxSpikes = 25;
  static const String _recoveryKey = 'nightfall.perf.recovery';
  static const int _checkpointEverySec = 5;
  static const int _checkpointParts = 60; // the last 5 minutes

  final KeyValueStore? _kv;
  String? _recoveredJson;
  int _saved = 0; // seconds of the timeline that are in the storage
  int _checkpoints = 0, _checkpointWorstUs = 0;

  PerfRecorder({KeyValueStore? storage}) : _kv = storage {
    _recoveredJson = _kv?.get(_recoveryKey);
  }

  /// Notifies the HUD overlay when new live stats are ready.
  final ValueNotifier<PerfLiveStats> live = ValueNotifier(const PerfLiveStats());

  // Ring buffer for the Afterburner-style frametime sparkline.
  final Float32List graphFrameMs = Float32List(graphLength);
  final Float32List graphBuildMs = Float32List(graphLength);
  final Float32List graphRasterMs = Float32List(graphLength);
  int graphHead = 0;
  int graphCount = 0;

  // FrameTiming callback state.
  bool _listening = false;
  double _lastBuildMs = 0;
  double _lastRasterMs = 0;
  double _lastTotalSpanMs = 0;
  int _lastVsyncUs = 0;
  bool _hasEngineTiming = false;

  /// Build and raster times come many frames at a time, a moment late (100 ms
  /// on the web, up to a second elsewhere): one of them per frame, in order.
  final Queue<(double, double)> _work = Queue();

  // Rolling 1-second window for live display and timeline buckets.
  final List<double> _winFrame = [];
  final List<double> _winBuild = [];
  final List<double> _winRaster = [];
  final List<double> _winSim = [];
  final List<double> _winDraw = [];
  double _winWall = 0;
  double _uiRefreshWall = 0;

  // Latest per-frame counters supplied by the game loop.
  double _lastSimMs = 0;
  double _lastDrawMs = 0;
  String _frameTag = '';
  int _wave = 0, _enemies = 0, _projectiles = 0, _eprojectiles = 0, _pickups = 0, _particles = 0, _texts = 0, _zones = 0, _hazards = 0;
  double _gameSec = 0;
  QualityLevel _quality = QualityLevel.high;
  QualityPreset _preset = QualityPreset.auto;
  double _worldScale = 1, _webScale = 1, _dpr = 1;
  double _logicalW = 0, _logicalH = 0;
  int _fpsCap = 60;
  String _charId = '';
  bool _winter = false;
  bool _coop = false;

  // The recorded run.
  bool _recording = false;
  bool get recording => _recording;
  bool get hasLiveReport => _recCount > 0;
  bool get hasRecoveredReport => _recCount == 0 && _recoveredJson != null && _recoveredJson!.isNotEmpty;
  bool get hasReport => hasLiveReport || hasRecoveredReport;
  int get recordedFrames => _recCount;

  int get _recCount => _frameH.count;
  double _recWallSec = 0;
  DateTime? _recStartedAt;
  final FrameHistogram _frameH = FrameHistogram(), _buildH = FrameHistogram(), _rasterH = FrameHistogram(), _simH = FrameHistogram(), _drawH = FrameHistogram();
  final List<_SecondBucket> _timeline = [];
  final List<_Spike> _spikes = [];

  // Per-phase Dart draw profiling accumulated during a recording.
  final Map<String, int> phaseUs = {};
  final Map<String, int> phaseWorstUs = {};
  int _phaseFrames = 0;
  int _autosaveCount = 0;
  int _autosaveTotalUs = 0;
  int _autosaveWorstUs = 0;

  void attach() {
    if (_listening) return;
    try {
      SchedulerBinding.instance.addTimingsCallback(_onTimings);
      _listening = true;
    } catch (_) {
      // Plain unit tests without a Flutter binding still record frame metrics.
    }
  }

  void detach() {
    if (!_listening) return;
    _listening = false;
    try {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    } catch (_) {}
  }

  void startRecording({required String charId, required bool winter, required bool coop}) {
    attach();
    _recording = true;
    for (final h in [_frameH, _buildH, _rasterH, _simH, _drawH]) {
      h.clear();
    }
    _recWallSec = 0;
    _recStartedAt = DateTime.now();
    _charId = charId;
    _winter = winter;
    _coop = coop;
    _timeline.clear();
    _spikes.clear();
    phaseUs.clear();
    phaseWorstUs.clear();
    _phaseFrames = 0;
    _autosaveCount = 0;
    _autosaveTotalUs = 0;
    _autosaveWorstUs = 0;
    _saved = _checkpoints = _checkpointWorstUs = 0;
    _publishLive();
  }

  void stopRecording() {
    if (!_recording) return;
    _recording = false;
    saveCheckpoint();
    _publishLive();
  }

  /// Keeps the recording in local storage, so that it can be exported after a
  /// crash. Only the seconds since the last time are written, in a part of
  /// their own next to a small summary: writing everything each time took
  /// longer the longer the run was, and was itself the worst stutter.
  void saveCheckpoint() {
    final kv = _kv;
    if (kv == null || _recCount == 0) return;
    final sw = Stopwatch()..start();
    try {
      while (_saved < _timeline.length) {
        final part = _saved ~/ _checkpointEverySec, from = part * _checkpointEverySec;
        final to = math.min(_timeline.length, from + _checkpointEverySec);
        kv.set('$_recoveryKey.${part % _checkpointParts}', jsonEncode([for (var i = from; i < to; i++) _timeline[i].toJson()]));
        // an unfinished part is written again next time
        _saved = to;
        if (to - from < _checkpointEverySec) break;
      }
      final report = buildReport(recovered: true);
      final encoded = jsonEncode(report);
      kv.set(_recoveryKey, encoded);
      _recoveredJson = encoded;
    } catch (_) {
      // Storage full or unavailable: keep recording in RAM without crashing.
    }
    _checkpoints++;
    _checkpointWorstUs = math.max(_checkpointWorstUs, sw.elapsedMicroseconds);
  }

  /// The stored report with its timeline put together again.
  Map<String, Object?> _recoveredReport() {
    final report = jsonDecode(_recoveredJson!) as Map<String, Object?>;
    final seconds = report.remove('timelineSeconds');
    if (seconds is! int) return report; // written by an older version
    final parts = (seconds / _checkpointEverySec).ceil();
    final timeline = <Object?>[];
    for (var i = math.max(0, parts - _checkpointParts); i < parts; i++) {
      final part = _kv?.get('$_recoveryKey.${i % _checkpointParts}');
      if (part != null) timeline.addAll(jsonDecode(part) as List<Object?>);
    }
    return report..['timeline1s'] = timeline;
  }

  void markTag(String tag) {
    _frameTag = _frameTag.isEmpty ? tag : '$_frameTag+$tag';
  }

  void recordAutosaveUs(int us) {
    _autosaveCount++;
    _autosaveTotalUs += us;
    if (us > _autosaveWorstUs) _autosaveWorstUs = us;
    if (us > 3000) markTag('autosave');
  }

  void recordSimUs(int us) => _lastSimMs = us / 1000.0;

  void recordDrawUs(int us) {
    _lastDrawMs = us / 1000.0;
    if (_recording) _phaseFrames++;
  }

  /// Called once per rendered gameplay frame after update + paint scheduling.
  void recordFrame({
    required double dtSeconds,
    required GameState state,
    required int particles,
    required int texts,
    required QualityLevel quality,
    required QualityPreset preset,
    required double worldScale,
    required double webScale,
    required int fpsCap,
    required double logicalW,
    required double logicalH,
    required double dpr,
    required bool winter,
    required bool coop,
    required String charId,
  }) {
    if (dtSeconds <= 0 || dtSeconds > 2.0) return;
    final frameMs = dtSeconds * 1000.0;
    if (_work.isNotEmpty) {
      final (build, raster) = _work.removeFirst();
      _lastBuildMs = build;
      _lastRasterMs = raster;
    }
    final buildMs = _hasEngineTiming ? _lastBuildMs : _lastSimMs + _lastDrawMs;
    final rasterMs = _hasEngineTiming ? _lastRasterMs : 0.0;

    _gameSec = state.time;
    _wave = state.wave.n;
    _enemies = state.enemies.length;
    _projectiles = state.projectiles.length;
    _eprojectiles = state.eprojectiles.length;
    _pickups = state.pickups.length;
    _particles = particles;
    _texts = texts;
    _zones = state.zones.length;
    _hazards = state.hazards.length;
    _quality = quality;
    _preset = preset;
    _worldScale = worldScale;
    _webScale = webScale;
    _fpsCap = fpsCap;
    _logicalW = logicalW;
    _logicalH = logicalH;
    _dpr = dpr;
    _winter = winter;
    _coop = coop;
    if (_charId.isEmpty) _charId = charId;

    // Push into sparkline ring buffer.
    graphFrameMs[graphHead] = frameMs;
    graphBuildMs[graphHead] = buildMs;
    graphRasterMs[graphHead] = rasterMs;
    graphHead = (graphHead + 1) % graphLength;
    if (graphCount < graphLength) graphCount++;

    _winFrame.add(frameMs);
    _winBuild.add(buildMs);
    _winRaster.add(rasterMs);
    _winSim.add(_lastSimMs);
    _winDraw.add(_lastDrawMs);
    _winWall += dtSeconds;
    _uiRefreshWall += dtSeconds;

    if (_recording) {
      _recWallSec += dtSeconds;
      _frameH.add(frameMs);
      _buildH.add(buildMs);
      _rasterH.add(rasterMs);
      _simH.add(_lastSimMs);
      _drawH.add(_lastDrawMs);
      _considerSpike(frameMs, buildMs, rasterMs, _lastSimMs, _lastDrawMs);
    }
    _frameTag = '';

    if (_winWall >= 1.0) {
      _flushSecondBucket();
    } else if (_uiRefreshWall >= 0.25) {
      _uiRefreshWall = 0;
      _publishLive();
    }
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _work.add((t.buildDuration.inMicroseconds / 1000.0, t.rasterDuration.inMicroseconds / 1000.0));
      _lastTotalSpanMs = t.totalSpan.inMicroseconds / 1000.0;
      final vsync = t.timestampInMicroseconds(FramePhase.vsyncStart);
      if (_lastVsyncUs > 0 && vsync > _lastVsyncUs) {
        // Kept for diagnostics if needed.
        _lastTotalSpanMs = math.max(_lastTotalSpanMs, (vsync - _lastVsyncUs) / 1000.0);
      }
      _lastVsyncUs = vsync;
      _hasEngineTiming = true;
    }
    // not the frames of a menu from before
    while (_work.length > timings.length * 2) {
      _work.removeFirst();
    }
  }

  void _considerSpike(double frameMs, double buildMs, double rasterMs, double simMs, double drawMs) {
    final threshold = _fpsCap == 30 ? 45.0 : 28.0;
    if (frameMs < threshold && buildMs + rasterMs < threshold) return;
    if (_spikes.length >= _maxSpikes && frameMs <= _spikes.last.frameMs) return;
    var tag = _frameTag;
    if (tag.isEmpty && _wave % 5 == 0 && _enemies > 0) tag = 'boss-wave';
    _spikes.add(_Spike(
      wallSec: _recWallSec,
      gameSec: _gameSec,
      wave: _wave,
      frameMs: frameMs,
      buildMs: buildMs,
      rasterMs: rasterMs,
      simMs: simMs,
      drawMs: drawMs,
      enemies: _enemies,
      projectiles: _projectiles,
      pickups: _pickups,
      particles: _particles,
      quality: _quality.name,
      tag: tag,
    ));
    _spikes.sort((a, b) => b.frameMs.compareTo(a.frameMs));
    if (_spikes.length > _maxSpikes) _spikes.length = _maxSpikes;
  }

  void _flushSecondBucket() {
    if (_winFrame.isEmpty) return;
    final fps = _winFrame.length / math.max(0.001, _winWall);
    final sorted = List<double>.from(_winFrame)..sort();
    final p95 = _percentile(sorted, 0.95);
    final p99 = _percentile(sorted, 0.99);
    final worst = sorted.last;
    final onePctLow = _onePercentLowFps(sorted);
    final avgBuild = _avg(_winBuild), maxBuild = _max(_winBuild);
    final avgRaster = _avg(_winRaster), maxRaster = _max(_winRaster);
    final avgSim = _avg(_winSim), avgDraw = _avg(_winDraw);

    if (_recording) {
      _timeline.add(_SecondBucket(
        wallSec: _recWallSec,
        gameSec: _gameSec,
        wave: _wave,
        fps: fps,
        onePctLowFps: onePctLow,
        p95Ms: p95,
        p99Ms: p99,
        worstMs: worst,
        avgBuildMs: avgBuild,
        maxBuildMs: maxBuild,
        avgRasterMs: avgRaster,
        maxRasterMs: maxRaster,
        avgSimMs: avgSim,
        avgDrawMs: avgDraw,
        enemies: _enemies,
        projectiles: _projectiles,
        eprojectiles: _eprojectiles,
        pickups: _pickups,
        particles: _particles,
        texts: _texts,
        zones: _zones,
        hazards: _hazards,
        quality: _quality.name,
        worldScale: _worldScale,
        webScale: _webScale,
        fpsCap: _fpsCap,
      ));
      if (_timeline.length % _checkpointEverySec == 0) saveCheckpoint();
    }

    _publishLive(
      fps: fps,
      onePctLow: onePctLow,
      avgFrame: _avg(_winFrame),
      worstFrame: worst,
      avgBuild: avgBuild,
      maxBuild: maxBuild,
      avgRaster: avgRaster,
      maxRaster: maxRaster,
      avgSim: avgSim,
      avgDraw: avgDraw,
    );

    _winFrame.clear();
    _winBuild.clear();
    _winRaster.clear();
    _winSim.clear();
    _winDraw.clear();
    _winWall = 0;
    _uiRefreshWall = 0;
  }

  void _publishLive({
    double? fps,
    double? onePctLow,
    double? avgFrame,
    double? worstFrame,
    double? avgBuild,
    double? maxBuild,
    double? avgRaster,
    double? maxRaster,
    double? avgSim,
    double? avgDraw,
  }) {
    final prev = live.value;
    final threshold = _fpsCap == 30 ? 40.0 : 25.0;
    final slow = _winFrame.where((ms) => ms > threshold).length;
    final curFps = fps ?? (_winWall > 0.05 ? _winFrame.length / _winWall : prev.fps);
    final curAvgFrame = avgFrame ?? (_winFrame.isNotEmpty ? _avg(_winFrame) : prev.frameMs);
    live.value = PerfLiveStats(
      fps: curFps,
      onePercentLowFps: onePctLow ?? prev.onePercentLowFps,
      frameMs: curAvgFrame,
      worstFrameMs: worstFrame ?? (_winFrame.isNotEmpty ? _max(_winFrame) : prev.worstFrameMs),
      buildMs: avgBuild ?? (_winBuild.isNotEmpty ? _avg(_winBuild) : prev.buildMs),
      worstBuildMs: maxBuild ?? (_winBuild.isNotEmpty ? _max(_winBuild) : prev.worstBuildMs),
      rasterMs: avgRaster ?? (_winRaster.isNotEmpty ? _avg(_winRaster) : prev.rasterMs),
      worstRasterMs: maxRaster ?? (_winRaster.isNotEmpty ? _max(_winRaster) : prev.worstRasterMs),
      simMs: avgSim ?? (_winSim.isNotEmpty ? _avg(_winSim) : prev.simMs),
      drawMs: avgDraw ?? (_winDraw.isNotEmpty ? _avg(_winDraw) : prev.drawMs),
      slowFrames: slow,
      windowFrames: _winFrame.length,
      wave: _wave,
      enemies: _enemies,
      projectiles: _projectiles,
      pickups: _pickups,
      particles: _particles,
      texts: _texts,
      quality: _quality,
      preset: _preset,
      worldScale: _worldScale,
      webScale: _webScale,
      fpsCap: _fpsCap,
      physW: (_logicalW * _dpr).round(),
      physH: (_logicalH * _dpr).round(),
      dpr: _dpr,
      recording: _recording,
      recordedFrames: _recCount,
      recordedSec: _recWallSec,
    );
  }

  /// Builds the JSON report of the recorded run. In a [recovered] one the
  /// timeline is stored apart.
  Map<String, Object?> buildReport({bool recovered = false}) {
    final n = _recCount;
    final avgFrame = _frameH.avg, avgBuild = _buildH.avg, avgRaster = _rasterH.avg;
    final avgFps = avgFrame > 0 ? 1000.0 / avgFrame : 0.0;
    final [p99] = _frameH.percentiles(const [0.99]);

    String diagnosis;
    if (n == 0) {
      diagnosis = 'no-data';
    } else if (avgRaster > avgBuild * 1.4 && avgRaster > 10) {
      diagnosis = 'raster-bound (GPU / fill-rate)';
    } else if (avgBuild > avgRaster * 1.4 && avgBuild > 10) {
      diagnosis = 'build-bound (CPU / Dart / CanvasKit draw calls)';
    } else if (p99 > avgFrame * 2.5 && p99 > 30) {
      diagnosis = 'spike-bound (periodic hitches)';
    } else if (avgFrame > 18) {
      diagnosis = 'mixed-cpu-gpu-bound';
    } else {
      diagnosis = 'smooth';
    }

    final phases = <String, Object?>{};
    final denom = math.max(1, _phaseFrames);
    for (final e in phaseUs.entries) {
      phases[e.key] = {
        'avgMs': _r2(e.value / denom / 1000.0),
        'totalMs': _r1(e.value / 1000.0),
        'worstMs': _r2((phaseWorstUs[e.key] ?? 0) / 1000.0),
      };
    }

    return {
      'format': 'nightfall-perf-v1',
      if (recovered) 'recoveredCheckpoint': true,
      'recordedAt': (_recStartedAt ?? DateTime.now()).toIso8601String(),
      'buildMode': kReleaseMode ? 'release' : (kProfileMode ? 'profile' : 'debug'),
      'device': {
        ...platformDeviceInfo(),
        'logicalWidth': _logicalW.round(),
        'logicalHeight': _logicalH.round(),
        'dpr': _r2(_dpr),
        'physicalWidth': (_logicalW * _dpr).round(),
        'physicalHeight': (_logicalH * _dpr).round(),
      },
      'run': {
        'charId': _charId,
        'winter': _winter,
        'coop': _coop,
        'preset': _preset.name,
        'finalQuality': _quality.name,
        'fpsCap': _fpsCap,
        'worldScale': _r2(_worldScale),
        'webScale': _r2(_webScale),
        'durationSec': _r2(_recWallSec),
        'finalWave': _wave,
        'finalGameSec': _r1(_gameSec),
      },
      'summary': {
        'diagnosis': diagnosis,
        'frames': n,
        'avgFps': _r1(avgFps),
        'fps1PctLow': _r1(_frameH.lowFps(0.01)),
        'fps01PctLow': _r1(_frameH.lowFps(0.001)),
        'frameMs': _frameH.stats(),
        'buildMs': _buildH.stats(),
        'rasterMs': _rasterH.stats(),
        'simMs': _simH.stats(),
        'drawRecordMs': _drawH.stats(),
        'pctOver16_7ms': _r1(_frameH.over(16.7)),
        'pctOver33_4ms': _r1(_frameH.over(33.4)),
        'pctOver50ms': _r1(_frameH.over(50)),
        'autosaves': {
          'count': _autosaveCount,
          'avgMs': _autosaveCount == 0 ? 0.0 : _r2(_autosaveTotalUs / _autosaveCount / 1000.0),
          'worstMs': _r2(_autosaveWorstUs / 1000.0),
        },
        // what the recording itself costs
        'checkpoints': {'count': _checkpoints, 'worstMs': _r2(_checkpointWorstUs / 1000.0)},
      },
      'drawPhases': phases,
      'worstSpikes': [for (final s in _spikes) s.toJson()],
      if (recovered) 'timelineSeconds': _timeline.length else 'timeline1s': [for (final b in _timeline) b.toJson()],
    };
  }

  /// Suggested export filename, e.g. `nightfall-perf-mage-w12-20261223-1030.json`.
  String suggestedFileName() {
    final now = DateTime.now();
    String p2(int v) => v.toString().padLeft(2, '0');
    final stamp = '${now.year}${p2(now.month)}${p2(now.day)}-${p2(now.hour)}${p2(now.minute)}';
    if (hasRecoveredReport) return 'nightfall-perf-recovered-$stamp.json';
    final hero = _charId.isEmpty ? 'run' : _charId;
    return 'nightfall-perf-$hero-w$_wave-$stamp.json';
  }

  /// The live recording, or else the one a crash left behind.
  Map<String, Object?> report() => hasLiveReport ? buildReport() : _recoveredReport();

  /// Saves the recorded (or crash-recovered) run report via the platform file
  /// picker / download. Returns the file name, or null if cancelled or empty.
  Future<String?> exportToFile() async {
    if (!hasReport) return null;
    final name = suggestedFileName();
    final json = const JsonEncoder.withIndent('  ').convert(report());
    final uri = await FilePicker.saveFile(
      fileName: name,
      bytes: Uint8List.fromList(utf8.encode(json)),
      mimeType: 'application/json',
    );
    return uri == null ? null : name;
  }

  void dispose() {
    detach();
    live.dispose();
  }

  static double _avg(List<double> xs) {
    if (xs.isEmpty) return 0;
    var s = 0.0;
    for (final x in xs) {
      s += x;
    }
    return s / xs.length;
  }

  static double _max(List<double> xs) {
    if (xs.isEmpty) return 0;
    var m = xs[0];
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] > m) m = xs[i];
    }
    return m;
  }

  static double _percentile(List<double> sorted, double q) {
    if (sorted.isEmpty) return 0;
    final idx = ((sorted.length - 1) * q).clamp(0, sorted.length - 1).round();
    return sorted[idx];
  }

  static double _onePercentLowFps(List<double> sorted) => _lowPercentFps(sorted, 0.01);

  static double _lowPercentFps(List<double> sorted, double tail) {
    if (sorted.isEmpty) return 0;
    final count = math.max(1, (sorted.length * tail).ceil());
    var sum = 0.0;
    for (var i = sorted.length - count; i < sorted.length; i++) {
      sum += sorted[i];
    }
    final avgTailMs = sum / count;
    return avgTailMs > 0 ? 1000.0 / avgTailMs : 0;
  }
}
