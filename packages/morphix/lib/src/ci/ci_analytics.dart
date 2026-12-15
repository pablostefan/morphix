import 'dart:io';

import 'package:morphix_catalog/analytics_report.dart';

import 'ci_errors.dart';
import 'ci_preview_report.dart';

/// Validates and copies the optional test analytics report into a preview.
/// Validation failures are represented by MX-904 and never include payloads.
void publishAnalyticsReport({
  required String sourcePath,
  required Directory dest,
}) {
  publishPreviewReport(
    sourcePath: sourcePath,
    dest: dest,
    limit: maxAnalyticsBytes,
    validate: isAnalyticsReport,
    relativePath: 'morphix-analytics/analytics.json',
    error: MorphixCiCode.analyticsInvalid,
  );
}
