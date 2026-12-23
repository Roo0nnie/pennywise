import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/category_service.dart';
import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../data/database.dart';
import '../../l10n/l10n.dart';
import '../theme.dart';
import '../widgets.dart';

const _colors = [
  0xFF5CC2FF, 0xFF7FD7C4, 0xFF4FE0A0, 0xFFFFC55C, 0xFFFFB27A, //
  0xFFFF8A8A, 0xFFFF9FD0, 0xFFB59CFF, 0xFF8FA8FF, 0xFFC3D2F0,
];

/// Categories by kind, subcategories nested. Drag to reorder.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(categoriesProvider).value ?? const <CategoryRow>[];
    final service = ref.read(categoryServiceProvider);
    final active = all.where((c) => c.archivedAt == null).toList();

    Widget tile(CategoryRow c, {Widget? handle, bool child = false}) =>
        ListTile(
          key: ValueKey(c.id),
          contentPadding: EdgeInsets.only(left: child ? 32 : 0),
          leading: Icon(
            categoryIcons[c.icon] ?? Icons.category_rounded,
            color: Color(c.color),
          ),
          title: Text(c.name),
          trailing: handle,
          onTap: () => pwPush(context, CategoryEditScreen(category: c)),
        );

    Widget siblings(List<CategoryRow> list, {bool child = false}) =>
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: (from, to) {
            final ids = [for (final c in list) c.id];
            ids.insert(to, ids.removeAt(from));
            service.reorder(ids);
          },
          children: [
            for (final (index, c) in list.indexed)
              Column(
                key: ValueKey(c.id),
                children: [
                  tile(
                    c,
                    child: child,
                    handle: ReorderableDragStartListener(
                      index: index,
                      child: const Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                  if (!child)
                    if (active.where((s) => s.parentId == c.id).toList()
                        case final subs when subs.isNotEmpty)
                      siblings(subs, child: true),
                ],
              ),
          ],
        );

    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwCategories),
          if (all.isEmpty)
            PwButton(
              label: l10n.pwAddDefaultCategories,
              onPressed: service.seedDefaults,
            ),
          PwButton(
            label: l10n.pwNewCategory,
            icon: Icons.add_rounded,
            onPressed: () => pwPush(context, const CategoryEditScreen()),
          ),
          for (final kind in CategoryKind.values)
            if (active.any((c) => c.kind == kind.name))
              PwPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kind == CategoryKind.expense
                          ? l10n.pwExpenses
                          : l10n.pwIncome,
                      style: TextStyle(color: context.pw.muted),
                    ),
                    siblings([
                      for (final c in active)
                        if (c.kind == kind.name && c.parentId == null) c,
                    ]),
                  ],
                ),
              ),
          if (all.any((c) => c.archivedAt != null))
            PwPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.pwArchived,
                    style: TextStyle(color: context.pw.muted),
                  ),
                  for (final c in all.where((c) => c.archivedAt != null))
                    tile(c),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class CategoryEditScreen extends ConsumerStatefulWidget {
  const CategoryEditScreen({super.key, this.category, this.kind});

  final CategoryRow? category;

  /// Fixes the kind of a new category; it then pops with the new id.
  final CategoryKind? kind;

  @override
  ConsumerState<CategoryEditScreen> createState() => _CategoryEditState();
}

class _CategoryEditState extends ConsumerState<CategoryEditScreen> {
  late final _name = TextEditingController(text: widget.category?.name);
  late var _kind = widget.category == null
      ? widget.kind ?? CategoryKind.expense
      : CategoryKind.values.byName(widget.category!.kind);
  late int _color = widget.category?.color ?? _colors.first;
  late String _icon = widget.category?.icon ?? categoryIcons.keys.first;
  int? _parent;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = l10n.pwRequired);
      return;
    }
    final service = ref.read(categoryServiceProvider);
    int? created;
    try {
      if (widget.category case final c?) {
        await service.update(
          c.id,
          name: _name.text,
          color: _color,
          icon: _icon,
        );
      } else {
        created = await service.create(
          name: _name.text,
          kind: _kind,
          color: _color,
          icon: _icon,
          parentId: _parent,
        );
      }
    } on DuplicateCategory {
      if (mounted) setState(() => _error = l10n.pwDuplicateCategory);
      return;
    }
    if (mounted) Navigator.of(context).pop(created);
  }

  Future<void> _delete(CategoryRow category, List<CategoryRow> all) async {
    final l10n = context.l10n;
    final service = ref.read(categoryServiceProvider);
    final used =
        await ref
            .read(transactionServiceProvider)
            .countForCategory(category.id) +
        await ref.read(recurringServiceProvider).countForCategory(category.id);
    if (!mounted) return;
    if (all.any((c) => c.parentId == category.id)) {
      pwMessage(context, l10n.pwHasSubcategories);
      return;
    }
    if (await service.hasBudgets(category.id)) {
      if (mounted) pwMessage(context, l10n.pwBgtCategoryHasBudgets);
      return;
    }
    if (!mounted) return;
    int? target;
    if (used == 0) {
      if (!await pwConfirm(
        context,
        title: l10n.pwDeleteCategoryTitle,
        body: l10n.pwCannotUndo,
        action: l10n.pwDelete,
      )) {
        return;
      }
    } else {
      final choice = await showDialog<Object>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(l10n.pwCategoryInUse(used)),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop('archive'),
              child: Text(l10n.pwArchive),
            ),
            for (final other in all)
              if (other.id != category.id &&
                  other.kind == category.kind &&
                  other.archivedAt == null)
                SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(other.id),
                  child: Text(l10n.pwMoveTo(other.name)),
                ),
          ],
        ),
      );
      if (choice == 'archive') {
        await service.setArchived(category.id, true);
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (choice is! int) return;
      target = choice;
    }
    await service.delete(category.id, reassignTo: target);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = ref.watch(categoriesProvider).value ?? const <CategoryRow>[];
    final category = widget.category;
    final parents = [
      for (final c in all)
        if (c.parentId == null && c.archivedAt == null && c.kind == _kind.name)
          c,
    ];
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(category == null ? l10n.pwNewCategory : l10n.pwEditCategory),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: l10n.pwCategoryName,
              errorText: _error,
            ),
          ),
          if (category == null) ...[
            if (widget.kind == null)
              Row(
                spacing: 8,
                children: [
                  for (final kind in CategoryKind.values)
                    Expanded(
                      child: PwSurface(
                        selected: kind == _kind,
                        onTap: () => setState(() {
                          _kind = kind;
                          _parent = null;
                        }),
                        child: Text(
                          kind == CategoryKind.expense
                              ? l10n.pwExpense
                              : l10n.pwIncome,
                        ),
                      ),
                    ),
                ],
              ),
            DropdownButtonFormField<int?>(
              key: ValueKey(_kind),
              initialValue: _parent,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.pwParent),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.pwNone)),
                for (final p in parents)
                  DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (v) => _parent = v,
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (index, value) in _colors.indexed)
                IconButton(
                  tooltip: l10n.pwColorNumber(index + 1),
                  isSelected: value == _color,
                  onPressed: () => setState(() => _color = value),
                  icon: Icon(
                    value == _color ? Icons.check_circle_rounded : Icons.circle,
                    color: Color(value),
                    size: 32,
                  ),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final MapEntry(:key, :value) in categoryIcons.entries)
                PwSurface(
                  label: key,
                  selected: key == _icon,
                  onTap: () => setState(() => _icon = key),
                  padding: EdgeInsets.zero,
                  child: Icon(value),
                ),
            ],
          ),
          PwButton(label: l10n.pwSave, onPressed: _save),
          if (category != null) ...[
            PwSurface(
              onTap: () async {
                await ref
                    .read(categoryServiceProvider)
                    .setArchived(category.id, category.archivedAt == null);
                if (context.mounted) Navigator.of(context).pop();
              },
              child: Text(
                category.archivedAt == null ? l10n.pwArchive : l10n.pwUnarchive,
              ),
            ),
            PwSurface(
              onTap: () => _delete(category, all),
              child: Text(l10n.pwDelete),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tags with how many transactions use each. Tap one to see them.
class TagsScreen extends ConsumerWidget {
  const TagsScreen({super.key, required this.onOpen});

  /// Opens the transaction list filtered to a tag.
  final void Function(BuildContext context, TransactionQuery query) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final tags = ref.watch(tagsProvider).value ?? const <TagUsage>[];
    return PwScreen(
      child: PwList(
        children: [
          PwHeader(l10n.pwTags),
          if (tags.isEmpty) PwPanel(child: Text(l10n.pwNoTags)),
          for (final tag in tags)
            PwPanel(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('#${tag.name}'),
                subtitle: Text(l10n.pwTagCount(tag.count)),
                onTap: () => onOpen(context, TransactionQuery(tagId: tag.id)),
                trailing: tag.count == 0
                    ? IconButton(
                        tooltip: l10n.pwDelete,
                        onPressed: () => ref
                            .read(transactionServiceProvider)
                            .deleteTag(tag.id),
                        icon: const Icon(Icons.delete_outline_rounded),
                      )
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}
