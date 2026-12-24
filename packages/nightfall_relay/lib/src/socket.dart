/// The least a WebSocket has to do, natively and in browsers.
library;

export 'socket_native.dart' if (dart.library.js_interop) 'socket_web.dart';
