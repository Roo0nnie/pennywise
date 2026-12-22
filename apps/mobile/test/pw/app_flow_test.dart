import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';

import 'support.dart';

void main() {
  testWidgets('first launch to a recorded expense', (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = temporaryStore();

    // The database runs on real async work, outside the test's fake clock.
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String text) async {
      final target = find.text(text).last;
      await tester.ensureVisible(target);
      await tester.pump();
      await tester.tap(target);
      await settle();
    }

    await tester.pumpWidget(PennyWiseApp(store: store));
    await settle();

    await tester.enterText(find.byType(TextField), 'A');
    await tap('Get started');
    expect(find.text('Use 2 to 30 characters.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Alex');
    await tap('Get started');
    await tap('I understand');

    await tester.enterText(find.byType(TextField).first, 'Wallet');
    await tester.enterText(find.byType(TextField).last, '1000');
    await tap('Save wallet');
    await tap('Finish');

    // A new user meets the guided tour first.
    expect(find.text('Step 1 of 7'), findsOneWidget);
    await tap('Skip tour');

    expect(find.text('Alex'), findsOneWidget);
    await tester.tap(find.byTooltip('Add transaction'));
    await settle();
    await tap('2');
    await tap('5');
    await tap('Save');

    // 1,000.00 opening balance less the 25.00 expense.
    // On the balance card and on the wallet's own card.
    expect(find.textContaining('975', findRichText: true), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
