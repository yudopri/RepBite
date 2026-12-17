/// Platform-specific queued-photo file access for SyncService uploads.
library;

export 'photo_file_stub.dart'
    if (dart.library.io) 'photo_file_native.dart'
    if (dart.library.js_interop) 'photo_file_stub.dart';
