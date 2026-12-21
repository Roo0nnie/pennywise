import 'dart:io';

import 'package:mobile/application/account_service.dart';
import 'package:mobile/application/category_service.dart';
import 'package:mobile/application/profile_service.dart';
import 'package:mobile/application/settings_service.dart';
import 'package:mobile/application/transaction_service.dart';
import 'package:mobile/data/database.dart';
import 'package:mobile/data/database_store.dart';
import 'package:path/path.dart' as p;

class MemoryKeyStore implements KeyStore {
  String? key;

  @override
  Future<String?> read() async => key;

  @override
  Future<void> write(String value) async => key = value;

  @override
  Future<void> delete() async => key = null;
}

/// A real encrypted database in a temporary folder.
DatabaseStore temporaryStore() {
  final dir = Directory.systemTemp.createTempSync('pw_test');
  return DatabaseStore(
    file: File(p.join(dir.path, 'pennywise.db')),
    keys: MemoryKeyStore(),
  );
}

/// One account and the default categories.
class Fixture {
  Fixture(this.db, this.wallet, this._categories);

  static Future<Fixture> create(AppDatabase db, {bool profile = false}) async {
    if (profile) {
      final profiles = ProfileService(db);
      await profiles.createProfile('Alex');
      await profiles.completeSetup();
      // The first-run tour would cover the screen under test.
      await SettingsService(db).setState('tour_done', '1');
    }
    final wallet = await AccountService(db).create(
      name: 'Wallet',
      type: AccountType.cash,
      openingBalanceCentavos: 10000,
    );
    await CategoryService(db).seedDefaults();
    final rows = await db.select(db.categories).get();
    return Fixture(db, wallet, {for (final c in rows) c.slug!: c.id});
  }

  final AppDatabase db;
  final int wallet;
  final Map<String, int> _categories;

  int category(String slug) => _categories[slug]!;

  Future<int> bank() => AccountService(
    db,
  ).create(name: 'Bank', type: AccountType.bank, openingBalanceCentavos: 0);

  TxnDraft expense({
    int amount = 2500,
    String slug = 'food',
    int? account,
    DateTime? at,
    String? payee,
    List<String> tags = const [],
    List<SplitLine> splits = const [],
  }) => TxnDraft(
    kind: CategoryKind.expense,
    amountCentavos: amount,
    accountId: account ?? wallet,
    categoryId: splits.isEmpty ? category(slug) : null,
    splits: splits,
    occurredAt: at ?? DateTime.now(),
    payee: payee,
    tags: tags,
  );
}
