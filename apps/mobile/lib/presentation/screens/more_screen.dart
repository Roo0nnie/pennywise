import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../widgets.dart';
import 'accounts_screens.dart';
import 'categories_screens.dart';
import 'recurring_screens.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'transactions_screen.dart';

/// Features whose tickets are not built yet say so.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => PwList(
    children: [
      Text(title, style: Theme.of(context).textTheme.headlineSmall),
      PwPanel(child: Text(context.l10n.pwNotBuiltYet)),
    ],
  );
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget entry(String label, Widget screen) =>
        PwButton(label: label, onPressed: () => pwPush(context, screen));
    return PwList(
      children: [
        Text(l10n.pwMore, style: Theme.of(context).textTheme.headlineSmall),
        entry(l10n.pwAccounts, const AccountsScreen()),
        entry(l10n.pwCategories, const CategoriesScreen()),
        entry(
          l10n.pwTags,
          TagsScreen(
            onOpen: (context, query) =>
                pwPush(context, TransactionsScreen(initial: query)),
          ),
        ),
        entry(l10n.pwRecTitle, const RecurringScreen()),
        entry(l10n.pwReports, const ReportsScreen()),
        entry(l10n.pwSettings, const SettingsScreen()),
        PwPanel(child: Text(l10n.pwDataLossNotice)),
      ],
    );
  }
}
