/// Platform-specific local photo thumbnail for nutrition rows.
library;

export 'photo_thumbnail_stub.dart'
    if (dart.library.io) 'photo_thumbnail_native.dart'
    if (dart.library.js_interop) 'photo_thumbnail_stub.dart';
