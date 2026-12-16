import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/app/app.dart';

/// Entry point. Drift opens lazily on first query; the 7-day session
/// check + first sync run in SessionGate's first frame (Stage 2).
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: RepBiteApp()));
}
