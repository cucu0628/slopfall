// The whole state of a late run is close to a megabyte of JSON, which a slow
// connection carries for many seconds. Zlib makes it about six times smaller.

export 'squeeze_native.dart' if (dart.library.js_interop) 'squeeze_web.dart';
