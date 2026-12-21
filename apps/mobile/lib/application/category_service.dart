import 'package:drift/drift.dart';

import '../data/database.dart';
import 'recurring_service.dart';
import 'transaction_service.dart';

enum CategoryKind { expense, income }

/// Default categories, keyed by a stable slug.
const defaultCategories = <(String, CategoryKind, String, int)>[
  ('food', CategoryKind.expense, 'Food', 0xFF5CC2FF),
  ('transport', CategoryKind.expense, 'Transport', 0xFF7FD7C4),
  ('utilities', CategoryKind.expense, 'Utilities', 0xFFFFC55C),
  ('rent', CategoryKind.expense, 'Rent', 0xFFB59CFF),
  ('health', CategoryKind.expense, 'Health', 0xFFFF8A8A),
  ('education', CategoryKind.expense, 'Education', 0xFF8FA8FF),
  ('entertainment', CategoryKind.expense, 'Entertainment', 0xFFFF9FD0),
  ('salary', CategoryKind.income, 'Salary', 0xFF4FE0A0),
  ('freelance', CategoryKind.income, 'Freelance', 0xFF6FD3FF),
  ('gifts', CategoryKind.income, 'Gifts', 0xFFFFB27A),
  ('other-income', CategoryKind.income, 'Other Income', 0xFFC3D2F0),
];

/// The category is used by transactions or splits.
class CategoryInUse implements Exception {}

/// The category still has subcategories.
class CategoryHasChildren implements Exception {}

/// A budget still points at this category.
class CategoryHasBudgets implements Exception {}

/// A category with this name already exists beside this one.
class DuplicateCategory implements Exception {}

/// Owns `category`.
class CategoryService {
  CategoryService(this.db);

  final AppDatabase db;

  /// Every category in the user's order, archived ones included.
  Stream<List<CategoryRow>> watchAll() =>
      (db.select(db.categories)..orderBy([
            (c) => OrderingTerm(expression: c.sortOrder),
            (c) => OrderingTerm(expression: c.id),
          ]))
          .watch();

  Future<int> create({
    required String name,
    required CategoryKind kind,
    required int color,
    required String icon,
    int? parentId,
  }) => db.runMutation('create', 'category', () async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('category name is empty');
    if (parentId != null) {
      final parent = await _get(parentId);
      // One level only, and a subcategory keeps its parent's kind.
      if (parent.parentId != null || parent.kind != kind.name) {
        throw ArgumentError('not a possible parent');
      }
    }
    await _checkUnique(trimmed, kind.name, parentId);
    final order = db.categories.sortOrder.max();
    final last = await (db.selectOnly(
      db.categories,
    )..addColumns([order])).map((r) => r.read(order)).getSingle();
    final id = await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            name: trimmed,
            kind: kind.name,
            parentId: Value(parentId),
            color: color,
            icon: icon,
            sortOrder: (last ?? 0) + 1,
          ),
        );
    return Change(id, entityId: id, after: _values(await _get(id)));
  });

  /// Rename, recolor or change the icon. Kind and parent are fixed.
  Future<void> update(
    int id, {
    required String name,
    required int color,
    required String icon,
  }) => _change(id, (old) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('category name is empty');
    await _checkUnique(trimmed, old.kind, old.parentId, except: id);
    return CategoriesCompanion(
      name: Value(trimmed),
      color: Value(color),
      icon: Value(icon),
    );
  });

  /// Archived categories leave pickers and stay on past transactions.
  Future<void> setArchived(int id, bool archived) => _change(
    id,
    (_) async => CategoriesCompanion(
      archivedAt: Value(
        archived ? db.now().toUtc().millisecondsSinceEpoch : null,
      ),
    ),
  );

  /// Stores [ids] in the given order, all in one mutation.
  Future<void> reorder(List<int> ids) =>
      db.runMutation('update', 'category', () async {
        final slots = [for (final id in ids) (await _get(id)).sortOrder]
          ..sort();
        for (final (index, id) in ids.indexed) {
          await (db.update(db.categories)..where((c) => c.id.equals(id))).write(
            CategoriesCompanion(sortOrder: Value(slots[index])),
          );
        }
        return Change(null, entityId: 'order', after: {'order': ids});
      });

  /// Deletes a category. One in use needs [reassignTo] of the same kind.
  Future<void> delete(int id, {int? reassignTo}) => db.transaction(() async {
    final children = await (db.select(
      db.categories,
    )..where((c) => c.parentId.equals(id))).get();
    if (children.isNotEmpty) throw CategoryHasChildren();
    if (await hasBudgets(id)) throw CategoryHasBudgets();
    final transactions = TransactionService(db);
    if (await transactions.countForCategory(id) > 0) {
      if (reassignTo == null) throw CategoryInUse();
      if (reassignTo == id ||
          (await _get(reassignTo)).kind != (await _get(id)).kind) {
        throw ArgumentError('choose another category of the same kind');
      }
      await transactions.reassignCategory(id, reassignTo);
    }
    final recurring = RecurringService(db);
    if (await recurring.countForCategory(id) > 0) {
      if (reassignTo == null) throw CategoryInUse();
      if (reassignTo == id ||
          (await _get(reassignTo)).kind != (await _get(id)).kind) {
        throw ArgumentError('choose another category of the same kind');
      }
      await recurring.reassignCategory(id, reassignTo);
    }
    await db.runMutation('delete', 'category', () async {
      final old = await _get(id);
      await (db.delete(db.categories)..where((c) => c.id.equals(id))).go();
      return Change(null, entityId: id, before: _values(old));
    });
  });

  Future<bool> hasBudgets(int id) async {
    final rows =
        await (db.select(db.budgets)
              ..where((b) => b.categoryId.equals(id))
              ..limit(1))
            .get();
    return rows.isNotEmpty;
  }

  Future<void> _checkUnique(
    String name,
    String kind,
    int? parentId, {
    int? except,
  }) async {
    final siblings =
        await (db.select(db.categories)..where(
              (c) =>
                  c.kind.equals(kind) &
                  (parentId == null
                      ? c.parentId.isNull()
                      : c.parentId.equals(parentId)),
            ))
            .get();
    if (siblings.any(
      (c) => c.id != except && c.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw DuplicateCategory();
    }
  }

  Future<void> _change(
    int id,
    Future<CategoriesCompanion> Function(CategoryRow old) changes,
  ) => db.runMutation('update', 'category', () async {
    final old = await _get(id);
    final next = await changes(old);
    await (db.update(db.categories)..where((c) => c.id.equals(id))).write(next);
    return Change(
      null,
      entityId: id,
      before: _values(old),
      after: _values(await _get(id)),
    );
  });

  Future<CategoryRow> _get(int id) =>
      (db.select(db.categories)..where((c) => c.id.equals(id))).getSingle();

  static Map<String, Object?> _values(CategoryRow row) => {
    'name': row.name,
    'kind': row.kind,
    'parent_id': row.parentId,
    'color': row.color,
    'icon': row.icon,
    'archived_at': row.archivedAt,
  };

  /// Safe to run again: existing slugs are left alone.
  Future<void> seedDefaults() => db.runMutation('create', 'category', () async {
    final existing = {
      for (final c in await db.select(db.categories).get()) c.slug,
    };
    final added = <String>[];
    for (final (index, entry) in defaultCategories.indexed) {
      final (slug, kind, name, color) = entry;
      if (existing.contains(slug)) continue;
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              slug: Value(slug),
              name: name,
              kind: kind.name,
              color: color,
              icon: slug,
              sortOrder: index,
            ),
          );
      added.add(slug);
    }
    return Change(null, entityId: 'defaults', after: {'added': added});
  });
}
