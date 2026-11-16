/// What the app does differently in a browser. The browser file uses
/// browser-only libraries, so it's swapped in only for the web build.
library;

export 'platform_stub.dart' if (dart.library.js_interop) 'platform_web.dart';
