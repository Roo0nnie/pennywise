import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/application/account_service.dart';
import 'package:mobile/domain/card_identity.dart';
import 'package:mobile/domain/formats.dart';
import 'package:mobile/l10n/gen/app_localizations.dart';
import 'package:mobile/presentation/bank_card.dart';
import 'package:mobile/presentation/formats_scope.dart';
import 'package:mobile/presentation/theme.dart';

import 'support.dart';

bool _luhn(String number) {
  var sum = 0;
  for (var i = 0; i < number.length; i++) {
    var d = int.parse(number[number.length - 1 - i]);
    if (i.isOdd) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 == 0;
}

void main() {
  group('card details', () {
    test('are 16 digits, MM/YY and 3 digits, and never a valid card', () {
      final random = Random(1);
      final now = DateTime(2026, 12, 22);
      for (var i = 0; i < 500; i++) {
        final card = CardIdentity.random(random, now: now);
        expect(card.number, matches(RegExp(r'^[45]\d{15}$')));
        expect(card.cvv, matches(RegExp(r'^\d{3}$')));
        expect(card.expiry, matches(RegExp(r'^(0[1-9]|1[0-2])/\d{2}$')));
        // Always in the future: 2 to 5 years ahead.
        final year = int.parse(card.expiry.substring(3));
        expect([28, 29, 30, 31], contains(year));
        expect(_luhn(card.number), isFalse);
      }
    });

    test('are grouped and masked for display', () {
      const card = CardIdentity(
        number: '4111222233334444',
        expiry: '08/29',
        cvv: '123',
      );
      expect(card.grouped, '4111 2222 3333 4444');
      expect(card.masked, '•••• •••• •••• 4444');
      expect(card.last4, '4444');
    });

    test('the fallback for one wallet never changes', () {
      final a = CardIdentity.fallback(7, now: DateTime(2026));
      final b = CardIdentity.fallback(7, now: DateTime(2026));
      expect(a.number, b.number);
      expect(
        a.number,
        isNot(CardIdentity.fallback(8, now: DateTime(2026)).number),
      );
    });

    test('an unknown network is none', () {
      expect(CardBrand.fromKey('visa'), CardBrand.visa);
      expect(CardBrand.fromKey('mastercard'), CardBrand.mastercard);
      expect(CardBrand.fromKey(null), CardBrand.none);
      expect(CardBrand.fromKey('amex'), CardBrand.none);
    });
  });

  group('a saved wallet', () {
    test(
      'keeps its card details, name and network, out of the audit',
      () async {
        final store = temporaryStore();
        final db = await store.open();
        addTearDown(() async {
          await db.close();
          await store.erase();
        });
        final service = AccountService(db);
        final id = await service.create(
          name: 'BPI',
          type: AccountType.bank,
          openingBalanceCentavos: 0,
          cardHolder: '  Ana Cruz ',
          cardBrand: CardBrand.visa,
        );
        var wallet = (await service.watchBalances().first).single;
        final first = wallet.card;
        expect(first.number, hasLength(16));
        expect((wallet.cardHolder, wallet.brand), ('Ana Cruz', CardBrand.visa));

        await service.update(
          id,
          name: 'BPI',
          type: AccountType.bank,
          openingBalanceCentavos: 0,
          cardHolder: '',
          cardBrand: CardBrand.mastercard,
        );
        wallet = (await service.watchBalances().first).single;
        // Editing never reissues the card.
        expect(wallet.card.number, first.number);
        expect(wallet.card.cvv, first.cvv);
        expect((wallet.cardHolder, wallet.brand), (null, CardBrand.mastercard));

        // The number and code are not written to the audit trail.
        final audit = await db.select(db.auditLogs).get();
        for (final entry in audit) {
          for (final json in [entry.oldJson, entry.newJson]) {
            expect(json ?? '', isNot(contains(first.number)));
            expect(json ?? '', isNot(contains('card_number')));
            expect(json ?? '', isNot(contains('card_cvv')));
          }
        }
      },
    );

    test('without details falls back to a fixed set', () {
      const wallet = AccountBalance(
        id: 3,
        name: 'Old',
        type: AccountType.cash,
        openingBalanceCentavos: 0,
        balanceCentavos: 0,
        archived: false,
      );
      expect(wallet.card.number, wallet.card.number);
      expect(wallet.card.number, CardIdentity.fallback(3).number);
      expect(wallet.brand, CardBrand.none);
    });
  });

  group('the card widget', () {
    Widget host(Widget child) => MaterialApp(
      theme: pwTheme(Brightness.dark),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: FormatsScope(
          formats: const AppFormats(),
          child: Center(child: SizedBox(width: 340, child: child)),
        ),
      ),
    );

    const identity = CardIdentity(
      number: '4111222233334444',
      expiry: '08/29',
      cvv: '123',
    );

    Widget card() => const BankCard(
      name: 'Maya',
      holder: 'Ana Cruz',
      identity: identity,
      balanceCentavos: 120050,
      color: Color(0xFF1559D6),
      brand: CardBrand.visa,
    );

    testWidgets('shows the front, then the back on tap, then the front', (
      tester,
    ) async {
      await tester.pumpWidget(host(card()));
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text('ANA CRUZ'), findsOneWidget);
      expect(find.text('•••• 4444'), findsOneWidget);
      expect(find.text('08/29'), findsOneWidget);
      // The code and the full number stay hidden on the front.
      expect(find.text('123'), findsNothing);
      expect(find.text('4111 2222 3333 4444'), findsNothing);

      await tester.tap(find.byType(BankCard));
      await tester.pumpAndSettle();
      expect(find.text('123'), findsOneWidget);
      expect(find.text('4111 2222 3333 4444'), findsOneWidget);
      expect(find.text('Maya'), findsNothing);

      await tester.tap(find.byType(BankCard));
      await tester.pumpAndSettle();
      expect(find.text('Maya'), findsOneWidget);
      expect(find.text('123'), findsNothing);
    });

    testWidgets('has the proportions of a real card at any width', (
      tester,
    ) async {
      await tester.pumpWidget(host(card()));
      final size = tester.getSize(find.byType(BankCard));
      expect(size.width / size.height, closeTo(cardAspect, 0.01));
    });

    testWidgets('can start on the back and is named for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const BankCard(
            name: 'Maya',
            holder: 'Ana Cruz',
            identity: identity,
            balanceCentavos: 0,
            color: Color(0xFF1559D6),
            flipped: true,
          ),
        ),
      );
      expect(find.text('123'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Back of Maya card')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
