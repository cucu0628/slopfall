import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('nightfallGpuInfo')
external JSString? get _gpuInfo;

@JS('nightfallSoftwareGpu')
external JSBoolean? get _softwareGpu;

@JS('nightfallContextLostCount')
external JSNumber? get _contextLostCount;

@JS('nightfallPace')
external JSObject? get _pace;

Map<String, Object?> platformDeviceInfo() {
  final nav = web.window.navigator;
  return {
    'platform': 'web',
    'userAgent': nav.userAgent,
    'cpuCores': nav.hardwareConcurrency,
    'gpuRenderer': _gpuInfo?.toDart ?? 'unknown',
    'softwareGpu': _softwareGpu?.toDart ?? false,
    'webglContextLostCount': _contextLostCount?.toDartInt ?? 0,
    // refresh rate of the screen, and every how many of them a frame is drawn
    'pace': _pace?.dartify(),
    'rawDpr': web.window.devicePixelRatio,
  };
}
