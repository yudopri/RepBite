import 'package:uuid/uuid.dart';

/// Client-side UUID v4 generation — ids are minted on-device so every
/// row can be created fully offline and later pushed to the VPS as-is.
final class IdGenerator {
  IdGenerator._();

  static const _uuid = Uuid();

  static String newId() => _uuid.v4();

  static final _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool isUuid(String value) => _uuidPattern.hasMatch(value);
}
