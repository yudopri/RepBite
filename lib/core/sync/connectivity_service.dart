import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Connectivity abstraction so [SyncService] can be unit-tested with a
/// fake and so the plugin API stays in exactly one file.
abstract interface class ConnectivityChecker {
  Future<bool> isOnline();

  /// Emits the online state on every change (deduplicated).
  Stream<bool> get onOnlineChanged;
}

/// `connectivity_plus` implementation: online = any non-`none` transport.
final class PluginConnectivityChecker implements ConnectivityChecker {
  PluginConnectivityChecker([Connectivity? connectivity])
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  static bool _isOnline(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  Future<bool> isOnline() async => _isOnline(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onOnlineChanged {
    late StreamController<bool> controller;
    StreamSubscription<List<ConnectivityResult>>? sub;
    bool? last;

    controller = StreamController<bool>(
      onListen: () {
        // Seed with the current state so listeners never wait blind.
        unawaited(
          isOnline().then((online) {
            last = online;
            if (!controller.isClosed) controller.add(online);
          }),
        );
        sub = _connectivity.onConnectivityChanged.listen((results) {
          final online = _isOnline(results);
          if (online != last) {
            last = online;
            if (!controller.isClosed) controller.add(online);
          }
        });
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }
}
