import 'dart:convert';
import 'dart:io';

import 'package:morphix_catalog/analytics_report.dart';

import 'ci_errors.dart';

/// Validates and copies the optional test analytics report into a preview.
/// Validation failures are represented by MX-904 and never include payloads.
void publishAnalyticsReport({
  required String sourcePath,
  required Directory dest,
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
    if (source.lengthSync() > maxAnalyticsBytes) {
      throw const FormatException();
    }
    final bytes = source.readAsBytesSync();
    if (bytes.length > maxAnalyticsBytes) throw const FormatException();

    final decoded = jsonDecode(utf8.decode(bytes));
    if (!isAnalyticsReport(decoded)) throw const FormatException();

    // Re-encoding also removes duplicate JSON object keys before publication.
    final reportBytes = utf8.encode(jsonEncode(decoded));
    if (reportBytes.length > maxAnalyticsBytes) throw const FormatException();
    final target = File('${dest.path}/morphix-analytics/analytics.json');
    target.parent.createSync(recursive: true);
    target.writeAsBytesSync(reportBytes, flush: true);
  } on MorphixCiError {
    rethrow;
  } on Object {
    throw MorphixCiError.of(MorphixCiCode.analyticsInvalid);
  }
}
