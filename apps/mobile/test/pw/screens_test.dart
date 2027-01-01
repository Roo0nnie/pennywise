import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/providers.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';
import 'package:mobile/platform/file_exporter.dart';

import 'support.dart';

class _FakeFiles implements FileExporter {
  final saved = <String>[];

  @override
  Future<bool> save(String name, List<int> bytes, String mimeType) async {
    saved.add(name);
    return true;
  }

  @override
  Future<void> share(String name, List<int> bytes, String mimeType) async {}
}

class _App {
  _App(this.tester);

  final WidgetTester tester;

  /// The database runs on real async work, outside the test's fake clock.
  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    final error = tester.takeException();
    expect(error, isNull);
  }

  Future<void> start(
    DatabaseStore store, {
    double textScale = 1,
    FileExporter? files,
  }) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      PennyWiseApp(
        store: store,
        overrides: [
          if (files != null) fileExporterProvider.overrideWithValue(files),
        ],
      ),
    );
    await settle();
  }

  Future<void> tapOn(Finder finder) async {
    // Lazy lists build a target only once it is near the screen.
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

  Future<void> tap(String text) => tapOn(find.text(text));

  /// Same path as the system back button.
  Future<void> back() async {
    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await settle();
  }

  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox());
    await settle();
  }
}

Future<DatabaseStore> _seeded(WidgetTester tester) async {
  final store = temporaryStore();
  await tester.runAsync(() async {
    final db = await store.open();
    final fx = await Fixture.create(db, profile: true);
    final txns = TransactionService(db);
    await txns.create(fx.expense(payee: 'Cafe', tags: ['trip']));
    await txns.create(
      fx.expense(
        splits: [
          SplitLine(fx.category('food'), 1500),
          SplitLine(fx.category('health'), 1000),
        ],
      ),
    );
    await txns.createTransfer(
      TransferDraft(
        fromAccountId: fx.wallet,
        toAccountId: await fx.bank(),
        amountCentavos: 100,
        occurredAt: DateTime.now(),
      ),
    );
    await txns.reconcile(fx.wallet, 100);
    await db.close();
  });
  return store;
}

void main() {
  // Each test reopens the same file on purpose.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  for (final scale in [1.0, 2.0]) {
    testWidgets('every screen opens at text scale $scale', (tester) async {
      final files = _FakeFiles();
      final app = _App(tester);
      await app.start(await _seeded(tester), textScale: scale, files: files);

      Future<void> nav(String tab) => app.tapOn(find.byTooltip(tab));

      await app.tapOn(find.byTooltip('Add transaction'));
      await app.tap('Transfer');
      await app.tap('Expense');
      await app.tap('Split across categories');
      await app.back();

      await nav('Transactions');
      await app.tapOn(find.byTooltip('Filter'));
      await app.tap('Apply');
      await app.tap('Cafe');
      await app.back();
      await app.tapOn(find.byType(BackButton));

      await nav('Budgets');
      await nav('Goals');
      await nav('More');
      await app.tap('Wallets');
      await app.tap('Wallet');
      await app.tap('Reconcile');
      await app.back();
      await app.tap('Edit');
      await app.back();
      await app.back();
      await app.back();

      await app.tap('Categories');
      await app.tap('New category');
      await app.back();
      await app.back();

      await app.tap('Tags');
      await app.tap('#trip');
      await app.back();
      await app.back();

      await app.tap('Reports');
      expect(find.textContaining('cannot be loaded back'), findsOneWidget);
      await app.tap('Export CSV');
      expect(files.saved.single, endsWith('.csv'));
      await app.back();

      await app.tap('Settings');
      await app.tap('Change username');
      await tester.enterText(find.byType(TextField), 'Sam');
      await tester.pump();
      await app.back();
      expect(find.text('Discard changes?'), findsOneWidget);
      await app.tap('Cancel');
      await app.tap('Save');
      await app.back();
      await nav('Home');
      expect(find.text('Sam'), findsOneWidget);
      await app.stop();
    });
  }

  testWidgets('the eye on Home hides every amount and is remembered', (
    tester,
  ) async {
    final store = await _seeded(tester);
    final app = _App(tester);
    await app.start(store);
    final amounts = find.textContaining(RegExp(r'₱\d'), findRichText: true);
    expect(amounts, findsWidgets);

    await app.tapOn(find.byTooltip('Hide amounts'));
    expect(amounts, findsNothing);
    expect(find.textContaining('₱••••••', findRichText: true), findsWidgets);

    // Still hidden after the app is opened again.
    await app.stop();
    await app.start(store);
    expect(amounts, findsNothing);

    // Other screens are not masked.
    await app.tapOn(find.byTooltip('Transactions'));
    expect(amounts, findsWidgets);

    await app.tapOn(find.byType(BackButton));
    await app.tapOn(find.byTooltip('Show amounts'));
    expect(amounts, findsWidgets);
    await app.stop();
  });

  testWidgets('theme choice applies at once', (tester) async {
    final app = _App(tester);
    await app.start(await _seeded(tester));
    await app.tapOn(find.byTooltip('More'));
    await app.tap('Settings');
    // Dark is the default, so it is the value the dropdown shows.
    var context = tester.element(find.text('Appearance'));
    expect(Theme.of(context).brightness, Brightness.dark);
    await app.tap('Dark');
    await app.tap('Light');
    context = tester.element(find.text('Appearance'));
    expect(Theme.of(context).brightness, Brightness.light);
    await app.stop();
  });

  testWidgets('damaged data offers reset, and reset starts over', (
    tester,
  ) async {
    final store = await _seeded(tester);
    await tester.runAsync(() async {
      final bytes = store.file.readAsBytesSync();
      for (var i = 1100; i < bytes.length; i += 97) {
        bytes[i] ^= 0xFF;
      }
      store.file.writeAsBytesSync(bytes);
    });
    final app = _App(tester);
    await app.start(store);
    expect(find.textContaining('cannot be repaired'), findsOneWidget);
    await app.tap('Reset');
    expect(find.text('Erase all data?'), findsOneWidget);
    await app.tap('Reset');
    expect(find.text('Get started'), findsOneWidget);
    await app.stop();
  });

  testWidgets('a failed upgrade shows an error and no reset', (tester) async {
    final good = temporaryStore();
    final store = DatabaseStore(
      file: good.file,
      keys: good.keys,
      build: (_) => throw MigrationFailed(),
    );
    final app = _App(tester);
    await app.start(store);
    expect(find.textContaining('could not prepare your data'), findsOneWidget);
    expect(find.text('Reset'), findsNothing);
    await app.stop();
  });

  testWidgets('a repeated entry asks before saving', (tester) async {
    final store = temporaryStore();
    await tester.runAsync(() async {
      final db = await store.open();
      final fx = await Fixture.create(db, profile: true);
      await TransactionService(db).create(fx.expense());
      await db.close();
    });
    final app = _App(tester);
    await app.start(store);
    Future<void> enterSame() async {
      await app.tapOn(find.byTooltip('Add transaction'));
      await app.tap('2');
      await app.tap('5');
      await app.tap('Save');
    }

    await enterSame();
    expect(find.text('Possible duplicate'), findsOneWidget);
    await app.tap('Cancel');
    await app.tap('Save');
    await app.tap('Save anyway');
    // 100.00 less two expenses of 25.00.
    expect(find.textContaining('50', findRichText: true), findsWidgets);
    expect(find.byTooltip('Add transaction'), findsOneWidget);
    await app.stop();
  });

  testWidgets('a category added from the transaction form is selected', (
    tester,
  ) async {
    final app = _App(tester);
    await app.start(await _seeded(tester));
    await app.tapOn(find.byTooltip('Add transaction'));
    await app.tap('New category');
    await tester.enterText(find.byType(TextField).first, 'Pets');
    await app.tap('Save');
    expect(
      tester.getSemantics(find.text('Pets')),
      isSemantics(isSelected: true),
    );
    await app.stop();
  });

  testWidgets('dragging a category reorders it', (tester) async {
    final app = _App(tester);
    await app.start(await _seeded(tester));
    await app.tapOn(find.byTooltip('More'));
    await app.tap('Categories');
    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Food'), lessThan(top('Transport')));
    await tester.timedDrag(
      find.byIcon(Icons.drag_handle_rounded).first,
      const Offset(0, 70),
      const Duration(milliseconds: 600),
    );
    await app.settle();
    expect(top('Food'), greaterThan(top('Transport')));
    await app.stop();
  });
}
