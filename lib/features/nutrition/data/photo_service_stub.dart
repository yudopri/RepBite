import 'package:image_picker/image_picker.dart';
import 'package:repbite/core/error/failures.dart';

/// Web fallback: the capture→compress→store pipeline is file-based
/// (`dart:io`, `flutter_image_compress`, path_provider have no web
/// implementation) and is not available in the browser build. The
/// dashboard surfaces this as a snackbar; manual/preset logging and
/// JSON sync still work on web. Photo testing stays on Android.
final class FoodPhotoService {
  FoodPhotoService({ImagePicker? picker});

  static const SyncFailure _unsupported = SyncFailure(
    'Analisis foto belum tersedia di web. Uji fitur foto di aplikasi Android.',
  );

  /// Picks (or shoots) a photo... — unsupported on web, see class doc.
  Future<String?> pickCompressAndSave(ImageSource source) async =>
      throw _unsupported;

  /// Compression half of the pipeline... — unsupported on web.
  Future<String> compressToLocalFile(String sourcePath) async =>
      throw _unsupported;
}
