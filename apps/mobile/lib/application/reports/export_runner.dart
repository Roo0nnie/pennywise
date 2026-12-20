import 'dart:isolate';

import '../../domain/formats.dart';
import 'report.dart';

/// Builds the file in a separate isolate, so a big report never freezes the
/// screen. The data holds only text, dates and numbers, so it crosses over.
Future<List<int>> runExport(
  Exporter exporter,
  ReportData data,
  AppFormats formats,
) => Isolate.run(() async => await exporter.export(data, formats));
