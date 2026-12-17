import 'dart:io';

import 'package:flutter/material.dart';

/// Native: local compressed photo file as a small square thumbnail.
Widget buildPhotoThumbnail(String path) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: Image.file(
      File(path),
      width: 48,
      height: 48,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => const Icon(Icons.restaurant),
    ),
  );
}
