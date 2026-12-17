/// Platform-specific food-photo pipeline: native file-based capture/
/// compression on mobile, explicit unsupported failure on web.
library;

export 'photo_service_stub.dart'
    if (dart.library.io) 'photo_service_native.dart'
    if (dart.library.js_interop) 'photo_service_stub.dart';
