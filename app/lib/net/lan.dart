// Co-op over the local network: WebSockets for the game, UDP broadcasts to
// find each other. Not in browsers: a page can neither listen for connections
// nor, coming from https, open an unencrypted one.

export 'lan_native.dart' if (dart.library.js_interop) 'lan_web.dart';
