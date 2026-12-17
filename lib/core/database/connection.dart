/// Platform-specific Drift opening (native file vs web WASM).
///
/// Order matters: `dart.library.io` wins on VM/native targets, web
/// (no `dart:io`, `dart.library.js_interop` available) falls through
/// to the WASM implementation.
library;

export 'connection_stub.dart'
    if (dart.library.io) 'connection_native.dart'
    if (dart.library.js_interop) 'connection_web.dart';
