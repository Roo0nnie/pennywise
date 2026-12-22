import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/profile_service.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';

/// First-run guided tour. These tests set up a user who has finished the
/// wizard but has not seen the tour.
class _Tour {
  _Tour(this.tester);

  final WidgetTester tester;

  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tester.takeException(), isNull);
  }

  Future<DatabaseStore> newUser() async {
    final store = temporaryStore();
    await tester.runAsync(() async {
      final db = await store.open();
      final profiles = ProfileService(db);
      await profiles.createProfile('Alex');
      await profiles.completeSetup();
      await AccountService(db).create(
        name: 'Wallet',
        type: AccountType.cash,
        openingBalanceCentavos: 100000,
      );
      await db.close();
    });
    return store;
  }

  Future<void> start(
    DatabaseStore store, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(PennyWiseApp(store: store));
    await settle();
  }

  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox());
    await settle();
  }

  Future<void> tapText(String text) async {
    final target = find.text(text).last;
    // Lazy lists build a target only once it is near the screen.
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        300,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
    }
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await settle();
  }
}

void main() {
  testWidgets('walks all seven steps, then never shows again', (tester) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);

    expect(find.text('Step 1 of 7'), findsOneWidget);
    expect(find.text('Welcome to Penny Wise'), findsOneWidget);

    const titles = [
      'Your money at a glance',
      'Your wallets',
      'Record a transaction',
      'Move around',
      'Everything else',
      'Your data stays on this phone',
    ];
    for (final (i, title) in titles.indexed) {
      await t.tapText('Next');
      expect(find.text('Step ${i + 2} of 7'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
    }
    // The last step has no Skip, and its button says Done.
    expect(find.text('Skip tour'), findsNothing);
    await t.tapText('Done');
    expect(find.textContaining('Step '), findsNothing);
    expect(find.text('Alex'), findsOneWidget);

    await t.stop();
    await t.start(store);
    expect(find.textContaining('Step '), findsNothing);
    await t.stop();
  });

  testWidgets('Skip ends the tour for good', (tester) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);

    await t.tapText('Skip tour');
    expect(find.textContaining('Step '), findsNothing);

    await t.stop();
    await t.start(store);
    expect(find.textContaining('Step '), findsNothing);
    await t.stop();
  });

  testWidgets('Back goes to the step before', (tester) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);

    expect(find.text('Back'), findsNothing);
    await t.tapText('Next');
    await t.tapText('Back');
    expect(find.text('Step 1 of 7'), findsOneWidget);
    await t.stop();
  });

  testWidgets('the screen underneath cannot be tapped during the tour', (
    tester,
  ) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);
    await t.tapText('Next');
    await t.tapText('Next');
    await t.tapText('Next');
    expect(find.text('Step 4 of 7'), findsOneWidget);

    // The highlighted button is cut out of the dimming, but still not live.
    await tester.tap(find.byTooltip('Add transaction'), warnIfMissed: false);
    await t.settle();
    expect(find.text('Step 4 of 7'), findsOneWidget);
    expect(find.text('Payee (optional)'), findsNothing);
    await t.stop();
  });

  testWidgets('the back button ends the tour instead of closing the app', (
    tester,
  ) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);

    await tester.binding.handlePopRoute();
    await t.settle();
    expect(find.textContaining('Step '), findsNothing);
    await t.stop();
  });

  testWidgets('the card stays usable at 200% text on a small screen', (
    tester,
  ) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store, size: const Size(360, 640), textScale: 2);

    for (var i = 0; i < 6; i++) {
      expect(find.textContaining('Step ${i + 1} of 7'), findsOneWidget);
      await t.tapText('Next');
    }
    expect(find.text('Done'), findsOneWidget);
    await t.tapText('Done');
    expect(find.textContaining('Step '), findsNothing);
    await t.stop();
  });

  testWidgets('Settings can show the tour again', (tester) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);
    await t.tapText('Skip tour');

    await tester.tap(find.byTooltip('More'));
    await t.settle();
    await t.tapText('Settings');
    await t.tapText('Show the guided tour');

    // Back on Home, with the tour from its first step.
    expect(find.text('Step 1 of 7'), findsOneWidget);
    expect(find.text('Welcome to Penny Wise'), findsOneWidget);
    await t.stop();
  });

  testWidgets('the help button on Home shows the tour again', (tester) async {
    final t = _Tour(tester);
    final store = await t.newUser();
    await t.start(store);
    await t.tapText('Skip tour');
    expect(find.textContaining('Step '), findsNothing);

    await tester.tap(find.byTooltip('Guided tour'));
    await t.settle();
    expect(find.text('Step 1 of 7'), findsOneWidget);
    expect(find.text('Welcome to Penny Wise'), findsOneWidget);
    await t.stop();
  });
}
