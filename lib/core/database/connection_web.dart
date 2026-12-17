import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// Web: Drift over the sqlite3 WASM module (`web/sqlite3.wasm`, served
/// alongside index.html) backed by an in-memory file system.
///
/// Smoke-test scope only: data does NOT survive a page reload on web
/// (session tokens persist via flutter_secure_storage_web, the DB does
/// not — after a reload a full pull rehydrates from the server only
/// until the saved `since` cursor skips it). Persistent web storage
/// (IndexedDB VFS / OPFS) is follow-up work; Android/iOS native
/// `connection_native.dart` remains the production path.
LazyDatabase openRepbiteDatabase() {
  return LazyDatabase(() async {
    final wasm = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
    wasm.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
    return WasmDatabase.inMemory(wasm);
  });
}

/// Tests run on the VM (native connection); there is no synchronous
/// in-memory executor on web because the WASM module loads async.
QueryExecutor inMemoryDatabase() => throw UnsupportedError(
      'inMemoryDatabase() is not available on web; use openRepbiteDatabase().',
    );
