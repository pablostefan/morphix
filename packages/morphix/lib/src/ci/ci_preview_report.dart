import 'dart:convert';
import 'dart:io';

import 'ci_errors.dart';

Object? publishPreviewReport({
  required String sourcePath,
  required Directory dest,
  required int limit,
  required bool Function(Object?) validate,
  required String relativePath,
  required MorphixCiCode error,
}) {
  try {
    final sourceType = FileSystemEntity.typeSync(
      sourcePath,
      followLinks: false,
    );
    if (sourceType != FileSystemEntityType.file) {
      throw const FormatException();
    }

    final source = File(sourcePath);
    if (source.lengthSync() > limit) {
      throw const FormatException();
    }
    final bytes = source.readAsBytesSync();
    if (bytes.length > limit) throw const FormatException();

    final decoded = jsonDecode(utf8.decode(bytes));
    if (!validate(decoded)) throw const FormatException();

    // Re-encoding also removes duplicate JSON object keys before publication.
    final reportBytes = utf8.encode(jsonEncode(decoded));
    if (reportBytes.length > limit) throw const FormatException();
    final target = File('${dest.path}/$relativePath');
    target.parent.createSync(recursive: true);
    target.writeAsBytesSync(reportBytes, flush: true);
    return decoded;
  } on MorphixCiError {
    rethrow;
  } on Object {
    throw MorphixCiError.of(error);
  }
}
