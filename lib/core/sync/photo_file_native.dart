import 'dart:io';

import 'package:path/path.dart' as p;

/// Reads a queued photo's bytes for multipart upload. Returns null
/// when the file is missing/empty — the row stays `pending_photo`
/// and is retried next cycle (same contract as the old inline check).
Future<({List<int> bytes, String filename})?> readPhotoFile(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  return (bytes: bytes, filename: p.basename(path));
}
