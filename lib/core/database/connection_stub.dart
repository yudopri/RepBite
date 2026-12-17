import 'package:drift/drift.dart';

/// Fallback for platforms without a Drift connection implementation.
LazyDatabase openRepbiteDatabase() => throw UnsupportedError(
      'openRepbiteDatabase() is not implemented on this platform.',
    );

/// Fallback for platforms without a Drift connection implementation.
QueryExecutor inMemoryDatabase() => throw UnsupportedError(
      'inMemoryDatabase() is not implemented on this platform.',
    );
