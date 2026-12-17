/// Web: there are no local photo files (capture is unsupported on
/// web), so nothing is ever uploaded — rows stay `pending_photo`.
Future<({List<int> bytes, String filename})?> readPhotoFile(
  String path,
) async => null;
