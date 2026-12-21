import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'budget_alerts_host.dart';
import 'screens/budgets_screen.dart';
import 'screens/goals_screens.dart';
import 'recurring_startup.dart';
import 'screens/home_screen.dart';
import 'screens/more_screen.dart';
import 'screens/transactions_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Floating pill navigation over the five main sections.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) =>
      RecurringStartup(child: _shell(context));

  Widget _shell(BuildContext context) {
    final l10n = context.l10n;
    final items = [
      (Icons.home_rounded, l10n.pwHome),
      (Icons.receipt_long_rounded, l10n.pwTransactions),
      (Icons.pie_chart_rounded, l10n.pwBudgets),
      (Icons.flag_rounded, l10n.pwGoals),
      (Icons.more_horiz_rounded, l10n.pwMore),
    ];
    return BudgetAlertsHost(
      onOpenBudgets: () => setState(() => _index = 2),
      child: PopScope(
        // Back returns to Home before leaving the app.
        canPop: _index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _index = 0);
        },
        child: PwScreen(
          bottomBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.pw.navBar,
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: context.pw.panelLine),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final (index, (icon, label)) in items.indexed)
                    Semantics(
                      label: label,
                      button: true,
                      selected: index == _index,
                      excludeSemantics: true,
                      onTap: () => setState(() => _index = index),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: index == _index ? pwActiveGradient : null,
                        ),
                        child: IconButton(
                          tooltip: label,
                          constraints: const BoxConstraints(
                            minWidth: 52,
                            minHeight: 52,
                          ),
                          color: index == _index
                              ? Colors.white
                              : context.pw.dim,
                          onPressed: () => setState(() => _index = index),
                          icon: Icon(icon),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          child: switch (_index) {
            0 => HomeScreen(onSeeAll: () => setState(() => _index = 1)),
            1 => const TransactionsScreen(),
            2 => const BudgetsScreen(),
            3 => const GoalsScreen(),
            _ => const MoreScreen(),
          },
        ),
      ),
    );
  }
}
