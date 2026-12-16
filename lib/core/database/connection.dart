import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:repbite/core/constants/app_constants.dart';

/// Opens the on-device SQLite file under application documents:
/// `<docs>/repbite.sqlite`. Created lazily on first query.
LazyDatabase openRepbiteDatabase() {
  return LazyDatabase(() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final file = File(p.join(docsDir.path, AppConstants.databaseFileName));
    return NativeDatabase.createInBackground(file);
  });
}

/// In-memory database for tests (`NativeDatabase.memory()`).
QueryExecutor inMemoryDatabase() => NativeDatabase.memory();
