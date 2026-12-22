import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/app.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/profile_service.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/data/database_store.dart';

import 'support.dart';

AccountBalance _wallet(
  int centavos, {
  bool archived = false,
  bool exclude = false,
}) => AccountBalance(
  id: 1,
  name: 'w',
  type: AccountType.cash,
  openingBalanceCentavos: 0,
  balanceCentavos: centavos,
  archived: archived,
  excludeFromTotal: exclude,
);

void main() {
  test('the total leaves out archived wallets and those set aside', () {
    expect(totalBalance([_wallet(1000), _wallet(500)]), 1500);
    expect(totalBalance([_wallet(1000), _wallet(500, exclude: true)]), 1000);
    expect(totalBalance([_wallet(1000), _wallet(500, archived: true)]), 1000);
    expect(totalBalance(const []), 0);
    // A credit card below zero lowers the total.
    expect(totalBalance([_wallet(1000), _wallet(-300)]), 700);
  });

  test('a wallet keeps its colour, icon and total setting', () async {
    final store = temporaryStore();
    final db = await store.open();
    addTearDown(() async {
      await db.close();
      await store.erase();
    });
    final service = AccountService(db);

    final maya = await service.create(
      name: 'Maya',
      type: AccountType.ewallet,
      openingBalanceCentavos: 20000,
      color: 0xFF0B7A4B,
      icon: 'phone',
    );
    final plain = await service.create(
      name: 'Cash',
      type: AccountType.cash,
      openingBalanceCentavos: 0,
    );

    var wallets = await service.watchBalances().first;
    final saved = wallets.firstWhere((w) => w.id == maya);
    expect(
      (saved.color, saved.icon, saved.excludeFromTotal),
      (0xFF0B7A4B, 'phone', false),
    );
    final other = wallets.firstWhere((w) => w.id == plain);
    expect((other.color, other.icon), (null, null));

    await service.update(
      maya,
      name: 'Maya',
      type: AccountType.ewallet,
      openingBalanceCentavos: 20000,
      color: 0xFF7B1FA2,
      icon: 'star',
      excludeFromTotal: true,
    );
    wallets = await service.watchBalances().first;
    expect(totalBalance(wallets), 0);
    final changed = wallets.firstWhere((w) => w.id == maya);
    expect(
      (changed.color, changed.icon, changed.excludeFromTotal),
      (0xFF7B1FA2, 'star', true),
    );

    // The change is in the audit log, old and new.
    final audit = await db.select(db.auditLogs).get();
    final update = audit.lastWhere((a) => a.action == 'update');
    expect(update.oldJson, contains('"exclude_from_total":false'));
    expect(update.newJson, contains('"exclude_from_total":true'));
  });

  group('on Home', () {
    late _Home h;
    late DatabaseStore store;

    setUp(() => store = temporaryStore());

    testWidgets('shows a card per wallet and adds one from a preset', (
      tester,
    ) async {
      h = _Home(tester);
      await h.prepare(store);
      await h.start(store);

      expect(find.text('Wallet'), findsWidgets);
      expect(find.text('Add wallet'), findsOneWidget);

      await h.tapText('Add wallet');
      await h.tapText('Maya');
      // The preset fills in the name.
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .controller
            .text,
        'Maya',
      );
      await tester.enterText(find.byType(TextField).at(2), '2000');
      // The amount is written with its thousands separator as it is typed.
      expect(find.text('2,000'), findsOneWidget);
      // The card preview follows the balance too.
      await tester.pump();
      expect(find.text('₱2,000.00'), findsOneWidget);
      await h.tapText('Save wallet');

      expect(find.text('Maya'), findsWidgets);
      // Both wallets count: 1,000.00 + 2,000.00.
      expect(find.textContaining('3,000', findRichText: true), findsWidgets);
      await h.stop();
    });

    testWidgets('a wallet left out of the total is tagged and not counted', (
      tester,
    ) async {
      h = _Home(tester);
      await h.prepare(store);
      await h.start(store);

      await h.tapText('Add wallet');
      await tester.enterText(find.byType(TextField).first, 'Rainy day');
      await tester.enterText(find.byType(TextField).at(2), '500');
      await h.tapText('Leave out of total balance');
      await h.tapText('Save wallet');

      expect(find.text('Rainy day'), findsWidgets);
      expect(find.text('Not in total'), findsWidgets);
      // The total is still the first wallet's 1,000.00 only.
      expect(find.textContaining('1,000', findRichText: true), findsWidgets);
      expect(find.textContaining('1,500', findRichText: true), findsNothing);
      await h.stop();
    });
  });
}

class _Home {
  _Home(this.tester);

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

  /// A finished setup with one wallet holding 1,000.00, tour already seen.
  Future<void> prepare(DatabaseStore store) async {
    await tester.runAsync(() async {
      final db = await store.open();
      final profiles = ProfileService(db);
      await profiles.createProfile('Alex');
      await profiles.completeSetup();
      await SettingsService(db).setState('tour_done', '1');
      await AccountService(db).create(
        name: 'Wallet',
        type: AccountType.cash,
        openingBalanceCentavos: 100000,
      );
      await db.close();
    });
  }

  Future<void> start(DatabaseStore store) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(PennyWiseApp(store: store));
    await settle();
  }

  Future<void> stop() async {
    await tester.pumpWidget(const SizedBox());
    await settle();
  }

  Future<void> tapText(String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
    await settle();
  }
}
