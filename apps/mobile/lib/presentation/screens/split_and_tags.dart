import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers.dart';
import '../../application/transaction_service.dart';
import '../../data/database.dart';
import '../../domain/formats.dart';
import '../../l10n/l10n.dart';
import '../formats_scope.dart';
import '../theme.dart';
import '../widgets.dart';
import '../amount_input.dart';

class _Line {
  _Line([this.categoryId, String text = ''])
    : amount = TextEditingController(text: text);

  int? categoryId;
  final TextEditingController amount;
}

/// State of the split lines, owned by the transaction form.
class SplitController {
  bool enabled = false;
  final _lines = <_Line>[];

  void toggle(bool on) {
    enabled = on;
    while (on && _lines.length < 2) {
      _lines.add(_Line());
    }
  }

  void load(List<SplitRow> rows, AppFormats formats) {
    enabled = true;
    _lines
      ..clear()
      ..addAll([
        for (final r in rows)
          _Line(r.categoryId, formats.number(r.amountCentavos)),
      ]);
  }

  /// The lines, or null while any of them is incomplete.
  List<SplitLine>? lines(AppFormats formats) {
    final result = <SplitLine>[];
    for (final line in _lines) {
      final amount = formats.parse(line.amount.text);
      if (line.categoryId == null || amount == null || amount <= 0) return null;
      result.add(SplitLine(line.categoryId!, amount));
    }
    return result;
  }

  int entered(AppFormats formats) => _lines.fold(
    0,
    (sum, line) => sum + (formats.parse(line.amount.text) ?? 0),
  );

  void dispose() {
    for (final line in _lines) {
      line.amount.dispose();
    }
  }
}

class SplitEditor extends StatelessWidget {
  const SplitEditor({
    super.key,
    required this.controller,
    required this.categories,
    required this.totalCentavos,
    required this.onChanged,
  });

  final SplitController controller;
  final List<CategoryRow> categories;
  final int totalCentavos;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formats = context.formats;
    final remaining = totalCentavos - controller.entered(formats);
    return PwPanel(
      child: Column(
        spacing: 12,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pwSplitAcross),
            value: controller.enabled,
            onChanged: (on) {
              controller.toggle(on);
              onChanged();
            },
          ),
          if (controller.enabled) ...[
            for (final line in controller._lines)
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      key: ObjectKey(line),
                      initialValue:
                          categories.any((c) => c.id == line.categoryId)
                          ? line.categoryId
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l10n.pwCategory),
                      items: [
                        for (final c in categories)
                          DropdownMenuItem(value: c.id, child: Text(c.name)),
                      ],
                      onChanged: (v) {
                        line.categoryId = v;
                        onChanged();
                      },
                    ),
                  ),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: line.amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: amountFormatters(context),
                      decoration: InputDecoration(labelText: l10n.pwAmount),
                      onChanged: (_) => onChanged(),
                    ),
                  ),
                ],
              ),
            TextButton.icon(
              onPressed: () {
                controller._lines.add(_Line());
                onChanged();
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.pwAddLine),
            ),
            Text(
              l10n.pwRemaining(formats.money(remaining)),
              style: TextStyle(
                color: remaining == 0 ? context.pw.up : context.pw.over,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Free-form tags with suggestions from the ones already used.
class TagInput extends ConsumerStatefulWidget {
  const TagInput({
    super.key,
    required this.controller,
    required this.tags,
    required this.onChanged,
  });

  /// Owned by the form, so text not yet added is still saved.
  final TextEditingController controller;
  final List<String> tags;
  final ValueChanged<List<String>> onChanged;

  @override
  ConsumerState<TagInput> createState() => _TagInputState();
}

class _TagInputState extends ConsumerState<TagInput> {
  TextEditingController get _text => widget.controller;

  void _add(String raw) {
    final name = raw.trim();
    final lower = name.toLowerCase();
    _text.clear();
    if (name.isEmpty || widget.tags.any((t) => t.toLowerCase() == lower)) {
      setState(() {});
      return;
    }
    widget.onChanged([...widget.tags, name]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final typed = _text.text.trim().toLowerCase();
    final suggestions = typed.isEmpty
        ? const <TagUsage>[]
        : [
            for (final t in ref.watch(tagsProvider).value ?? const <TagUsage>[])
              if (t.name.toLowerCase().contains(typed) &&
                  !widget.tags.contains(t.name))
                t,
          ].take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        TextField(
          controller: _text,
          onChanged: (_) => setState(() {}),
          onSubmitted: _add,
          decoration: InputDecoration(
            labelText: l10n.pwTags,
            suffixIcon: IconButton(
              tooltip: l10n.pwAddTag,
              onPressed: () => _add(_text.text),
              icon: const Icon(Icons.add_rounded),
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in widget.tags)
              InputChip(
                label: Text('#$tag'),
                onDeleted: () =>
                    widget.onChanged([...widget.tags]..remove(tag)),
              ),
            for (final s in suggestions)
              ActionChip(label: Text(s.name), onPressed: () => _add(s.name)),
          ],
        ),
      ],
    );
  }
}
