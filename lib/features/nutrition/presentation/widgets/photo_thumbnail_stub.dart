import 'package:flutter/material.dart';

/// Web: local photo files do not exist (capture unsupported), so the
/// row renders the generic meal icon like a manual log.
Widget buildPhotoThumbnail(String path) => const Icon(Icons.restaurant);
