import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/utils/id_generator.dart';

/// Camera/gallery capture + mandatory compression pipeline.
///
/// Output contract (consumed by `NutritionService.logPhoto` /
/// `SyncService` upload): a JPEG ≤ 800×800 @75% stored at
/// `<app documents>/nutrition_photos/<uuid>.jpg`. Capture itself needs
/// no app-level permission handler on modern Android/iOS (system
/// picker/camera intents); iOS usage descriptions are in Info.plist.
final class FoodPhotoService {
  FoodPhotoService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Picks (or shoots) a photo, compresses it, stores it locally, and
  /// returns the stored path. Returns null when the user cancels.
  Future<String?> pickCompressAndSave(ImageSource source) async {
    final picked = await _picker.pickImage(source: source);
    if (picked == null) return null;
    return compressToLocalFile(picked.path);
  }

  /// Compression half of the pipeline, split out for reuse/testing.
  ///
  /// Fails explicitly instead of queueing the original uncompressed image:
  /// every queued photo must satisfy the size/format contract.
  Future<String> compressToLocalFile(String sourcePath) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'nutrition_photos'));
    await dir.create(recursive: true);
    final targetPath = p.join(dir.path, '${IdGenerator.newId()}.jpg');

    final compressed = await FlutterImageCompress.compressAndGetFile(
      sourcePath,
      targetPath,
      minWidth: AppConstants.photoMaxWidth,
      minHeight: AppConstants.photoMaxHeight,
      quality: AppConstants.photoJpegQuality,
      format: CompressFormat.jpeg,
    );
    if (compressed == null) {
      throw StateError('Gagal mengompres foto makanan.');
    }

    final output = File(compressed.path);
    if (!await output.exists() || await output.length() == 0) {
      throw StateError('Hasil kompresi foto kosong atau tidak ditemukan.');
    }
    return output.path;
  }
}
