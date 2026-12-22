import 'dart:math';

import 'package:drift/drift.dart';

import '../data/database.dart';
import '../domain/card_identity.dart';
import 'goal_service.dart';
import 'recurring_service.dart';
import 'transaction_service.dart';

enum AccountType { cash, bank, ewallet, creditCard, savings }

class AccountBalance {
  const AccountBalance({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalanceCentavos,
    required this.balanceCentavos,
    required this.archived,
    this.color,
    this.icon,
    this.excludeFromTotal = false,
    this.cardNumber,
    this.cardExpiry,
    this.cardCvv,
    this.cardHolder,
    this.cardBrand,
  });

  final int id;
  final String name;
  final AccountType type;
  final int openingBalanceCentavos;
  final int balanceCentavos;
  final bool archived;

  /// Card colour (ARGB) and icon key the user picked, or null for the
  /// defaults of the wallet's type.
  final int? color;
  final String? icon;

  /// Left out of the total balance on Home.
  final bool excludeFromTotal;

  /// The made-up card details, the name printed on the card and the network
  /// mark. Null on a wallet saved before cards had details.
  final String? cardNumber;
  final String? cardExpiry;
  final String? cardCvv;
  final String? cardHolder;
  final String? cardBrand;

  /// The details to print: the stored ones, or a fixed set derived from the
  /// id when the wallet has none yet.
  CardIdentity get card {
    final number = cardNumber, expiry = cardExpiry, cvv = cardCvv;
    if (number != null && expiry != null && cvv != null) {
      return CardIdentity(number: number, expiry: expiry, cvv: cvv);
    }
    return CardIdentity.fallback(id);
  }

  CardBrand get brand => CardBrand.fromKey(cardBrand);
}

/// The balance Home shows: every active wallet the user has not left out.
int totalBalance(Iterable<AccountBalance> wallets) => wallets
    .where((w) => !w.archived && !w.excludeFromTotal)
    .fold(0, (sum, w) => sum + w.balanceCentavos);

/// The account still has transactions.
class AccountInUse implements Exception {}

/// Owns `account`. A balance is always derived, never stored.
class AccountService {
  AccountService(this.db);

  final AppDatabase db;

  Future<int> create({
    required String name,
    required AccountType type,
    required int openingBalanceCentavos,
    int? color,
    String? icon,
    bool excludeFromTotal = false,
    String? cardHolder,
    CardBrand? cardBrand,
    CardIdentity? card,
  }) {
    final trimmed = _validate(name, type, openingBalanceCentavos);
    final identity = card ?? CardIdentity.random(Random.secure());
    return db.runMutation('create', 'account', () async {
      final id = await db
          .into(db.accounts)
          .insert(
            AccountsCompanion.insert(
              name: trimmed,
              type: type.name,
              openingBalanceCentavos: openingBalanceCentavos,
              color: Value(color),
              icon: Value(icon),
              excludeFromTotal: Value(excludeFromTotal),
              cardNumber: Value(identity.number),
              cardExpiry: Value(identity.expiry),
              cardCvv: Value(identity.cvv),
              cardHolder: Value(_holder(cardHolder)),
              cardBrand: Value(cardBrand?.name),
            ),
          );
      return Change(id, entityId: id, after: _values(await _get(id)));
    });
  }

  Future<void> update(
    int id, {
    required String name,
    required AccountType type,
    required int openingBalanceCentavos,
    int? color,
    String? icon,
    bool excludeFromTotal = false,
    String? cardHolder,
    CardBrand? cardBrand,
  }) {
    final trimmed = _validate(name, type, openingBalanceCentavos);
    return _change(
      id,
      AccountsCompanion(
        name: Value(trimmed),
        type: Value(type.name),
        openingBalanceCentavos: Value(openingBalanceCentavos),
        color: Value(color),
        icon: Value(icon),
        excludeFromTotal: Value(excludeFromTotal),
        cardHolder: Value(_holder(cardHolder)),
        cardBrand: Value(cardBrand?.name),
      ),
    );
  }

  /// Archived accounts leave pickers and totals. Their history stays.
  Future<void> setArchived(int id, bool archived) => _change(
    id,
    AccountsCompanion(
      archivedAt: Value(
        archived ? db.now().toUtc().millisecondsSinceEpoch : null,
      ),
    ),
  );

  /// Deletes an account. One with transactions needs [reassignTo].
  Future<void> delete(int id, {int? reassignTo}) => db.transaction(() async {
    final transactions = TransactionService(db);
    if (await transactions.countForAccount(id) > 0) {
      if (reassignTo == null) throw AccountInUse();
      if (reassignTo == id || (await _get(reassignTo)).archivedAt != null) {
        throw ArgumentError('choose another active account');
      }
      await transactions.reassignAccount(id, reassignTo);
    }
    await GoalService(db).moveAccountLink(id, reassignTo);
    final recurring = RecurringService(db);
    if (await recurring.countForAccount(id) > 0) {
      if (reassignTo == null) throw AccountInUse();
      if (reassignTo == id || (await _get(reassignTo)).archivedAt != null) {
        throw ArgumentError('choose another active account');
      }
      await recurring.reassignAccount(id, reassignTo);
    }
    await db.runMutation('delete', 'account', () async {
      final old = await _get(id);
      await (db.delete(db.accounts)..where((a) => a.id.equals(id))).go();
      return Change(null, entityId: id, before: _values(old));
    });
  });

  /// Every account, archived ones included.
  Stream<List<AccountBalance>> watchBalances() => db
      .customSelect(
        'SELECT a.id, a.name, a.type, a.opening_balance_centavos AS opening, '
        'a.archived_at, a.color, a.icon, a.exclude_from_total, '
        'a.card_number, a.card_expiry, a.card_cvv, a.card_holder, '
        'a.card_brand, '
        'a.opening_balance_centavos + '
        "COALESCE(SUM(CASE t.flow WHEN 'in' THEN t.amount_centavos "
        'ELSE -t.amount_centavos END), 0) AS balance '
        'FROM account a LEFT JOIN txn t ON t.account_id = a.id '
        'GROUP BY a.id ORDER BY a.id',
        readsFrom: {db.accounts, db.txns},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            AccountBalance(
              id: row.read<int>('id'),
              name: row.read<String>('name'),
              type: AccountType.values.byName(row.read<String>('type')),
              openingBalanceCentavos: row.read<int>('opening'),
              balanceCentavos: row.read<int>('balance'),
              archived: row.readNullable<int>('archived_at') != null,
              color: row.readNullable<int>('color'),
              icon: row.readNullable<String>('icon'),
              excludeFromTotal: row.read<int>('exclude_from_total') != 0,
              cardNumber: row.readNullable<String>('card_number'),
              cardExpiry: row.readNullable<String>('card_expiry'),
              cardCvv: row.readNullable<String>('card_cvv'),
              cardHolder: row.readNullable<String>('card_holder'),
              cardBrand: row.readNullable<String>('card_brand'),
            ),
        ],
      );

  /// The name on the card, trimmed; null when left empty.
  String? _holder(String? name) {
    final trimmed = name?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String _validate(String name, AccountType type, int opening) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('account name is empty');
    if (opening < 0 && type != AccountType.creditCard) {
      throw ArgumentError('only a credit card may start below zero');
    }
    return trimmed;
  }

  Future<void> _change(int id, AccountsCompanion changes) =>
      db.runMutation('update', 'account', () async {
        final old = await _get(id);
        await (db.update(
          db.accounts,
        )..where((a) => a.id.equals(id))).write(changes);
        return Change(
          null,
          entityId: id,
          before: _values(old),
          after: _values(await _get(id)),
        );
      });

  Future<AccountRow> _get(int id) =>
      (db.select(db.accounts)..where((a) => a.id.equals(id))).getSingle();

  static Map<String, Object?> _values(AccountRow row) => {
    'name': row.name,
    'type': row.type,
    'opening_balance_centavos': row.openingBalanceCentavos,
    'archived_at': row.archivedAt,
    'color': row.color,
    'icon': row.icon,
    'exclude_from_total': row.excludeFromTotal,
    // The card number, expiry and code stay out of the audit trail, which can
    // be exported. The name and network are the user's own choices.
    'card_holder': row.cardHolder,
    'card_brand': row.cardBrand,
  };
}
