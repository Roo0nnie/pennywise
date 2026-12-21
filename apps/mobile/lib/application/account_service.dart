import 'package:drift/drift.dart';

import '../data/database.dart';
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
  }) {
    final trimmed = _validate(name, type, openingBalanceCentavos);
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
            ),
        ],
      );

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
  };
}
