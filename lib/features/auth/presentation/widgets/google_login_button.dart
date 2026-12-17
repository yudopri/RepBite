/// Platform-specific "Continue with Google" button: custom filled
/// button on mobile, official GIS renderButton on web.
library;

export 'google_login_button_stub.dart'
    if (dart.library.io) 'google_login_button_native.dart'
    if (dart.library.js_interop) 'google_login_button_web.dart';
