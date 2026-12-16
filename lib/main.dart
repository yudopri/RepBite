import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/app/app.dart';

/// Entry point. ProviderScope is mounted from day one so Stage 2 providers
/// (database, session, sync) can be registered without touching main().
/// Stage 2 bootstrap also opens Drift + runs the 7-day session check here
/// (or in the first frame) before deciding the initial route.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: RepBiteApp()));
}
