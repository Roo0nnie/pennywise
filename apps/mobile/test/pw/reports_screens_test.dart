import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/reports/report_catalog.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/l10n/l10n.dart';
import 'package:mobile/platform/file_exporter.dart';

import 'support.dart';

class _Files implements FileExporter {
  final saved = <String>[];
  final bytes = <List<int>>[];

  @override
  Future<bool> save(String name, List<int> data, String mimeType) async {
    saved.add(name);
    bytes.add(data);
    return true;
  }

  @override
  Future<void> share(String name, List<int> data, String mimeType) async {
    saved.add('shared:$name');
    bytes.add(data);
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  for (final scale in [1.0, 2.0]) {
    testWidgets('every report exports four formats at text scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final store = temporaryStore();
      await tester.runAsync(() async {
        final db = await store.open();
        final fx = await Fixture.create(db, profile: true);
        await TransactionService(db).create(fx.expense(payee: 'Cafe'));
        await db.close();
      });
      final files = _Files();
      await tester.pumpWidget(
        PennyWiseApp(
          store: store,
          overrides: [fileExporterProvider.overrideWithValue(files)],
        ),
      );

      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(tester.takeException(), isNull);
      }

      Future<void> tapOn(Finder finder) async {
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            200,
            scrollable: find.byType(Scrollable).hitTestable().first,
          );
        }
        await tester.ensureVisible(finder.last);
        await tester.pump();
        await tester.tap(finder.last);
        await settle();
      }

      /// Taps an export button and waits for the isolate to finish.
      Future<void> export(String label, int expected) async {
        await tapOn(find.text(label));
        for (var i = 0; i < 100 && files.saved.length < expected; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await settle();
        expect(files.saved.length, expected, reason: label);
        expect(files.bytes.last, isNotEmpty, reason: label);
      }

      await settle();
      await tapOn(find.byTooltip('More'));
      await tapOn(find.text('Reports'));
      expect(find.textContaining('cannot be loaded back'), findsOneWidget);

      final l10n = lookupAppLocalizations(const Locale('en'));
      var count = 0;
      for (final kind in ReportKind.values) {
        if (kind != ReportKind.register) {
          // The picker is at the top of a lazy list.
          tester
              .state<ScrollableState>(
                find.byType(Scrollable).hitTestable().first,
              )
              .position
              .jumpTo(0);
          await tester.pump();
          await tapOn(find.byKey(const ValueKey('report-kind')));
          await tapOn(find.text(kind.title(l10n)).last);
        }
        expect(find.text(kind.title(l10n)), findsWidgets);
        for (final label in [
          'Export CSV',
          'Export JSON',
          'Export Excel',
          'Export PDF',
        ]) {
          await export(label, ++count);
        }
      }
      expect(files.saved.where((n) => n.endsWith('.csv')), hasLength(8));
      expect(files.saved.where((n) => n.endsWith('.json')), hasLength(8));
      expect(files.saved.where((n) => n.endsWith('.xlsx')), hasLength(8));
      expect(files.saved.where((n) => n.endsWith('.pdf')), hasLength(8));
      expect(files.saved, contains(startsWith('audit-trail-')));

      // The audit report offers no way to change entries.
      tester
          .state<ScrollableState>(find.byType(Scrollable).hitTestable().first)
          .position
          .jumpTo(0);
      await tester.pump();
      await tapOn(find.byKey(const ValueKey('report-kind')));
      await tapOn(find.text(ReportKind.audit.title(l10n)).last);
      expect(
        find.textContaining('cannot be edited or deleted'),
        findsOneWidget,
      );
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Edit'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await settle();
    });
  }
}
