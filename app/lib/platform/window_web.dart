import 'dart:js_interop';

import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:web/web.dart' as web;

/// The browser draws the window: no title bar of our own.
Future<bool> initDesktopWindow() async => false;

/// Phones: web/index.html enters fullscreen and locks landscape on the first
/// tap (the browser only allows it in response to one).
Future<void> initMobileScreen() async {}

Future<void> toggleFullscreen() async {
  try {
    if (web.document.fullscreenElement != null) {
      await web.document.exitFullscreen().toDart;
    } else {
      await web.document.documentElement?.requestFullscreen().toDart;
    }
  } catch (_) {}
}

Future<void> enterGame() async {
  try {
    await WakelockPlus.enable();
  } catch (_) {}
}

Future<void> leaveGame() async {
  try {
    await WakelockPlus.disable();
  } catch (_) {}
}

/// Coarse pointer and no hover: a phone or tablet browser.
bool get isTouchPlatform {
  final w = web.window;
  return w.matchMedia('(pointer: coarse)').matches || (w.navigator.maxTouchPoints > 0 && w.matchMedia('(hover: none)').matches);
}

@JS('nightfallScale')
external JSFunction? get _nightfallScale;

@JS('nightfallFpsCap')
external JSFunction? get _nightfallFpsCap;

@JS('nightfallSoftwareGpu')
external JSBoolean? get _nightfallSoftwareGpu;

/// True when the browser has no hardware-accelerated WebGL 2 GPU.
bool get isSoftwareGpu => _nightfallSoftwareGpu?.toDart ?? false;

/// Draws with [scale] times the screen's resolution (web/index.html does it).
bool setRenderScale(double scale) {
  final f = _nightfallScale;
  if (f == null) return false;
  f.callAsFunction(null, scale.toJS);
  return true;
}

/// Limits browser requestAnimationFrame delivery to [hz] (0 = auto).
bool setFpsCap(int hz) {
  final f = _nightfallFpsCap;
  if (f == null) return false;
  f.callAsFunction(null, hz.toJS);
  return true;
}
