import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/providers.dart';
import '../l10n/l10n.dart';
import 'budget_alerts_host.dart';
import 'screens/budgets_screen.dart';
import 'screens/goals_screens.dart';
import 'recurring_startup.dart';
import 'screens/home_screen.dart';
import 'screens/more_screen.dart';
import 'screens/transactions_screen.dart';
import 'theme.dart';
import 'tour/guided_tour.dart';
import 'widgets.dart';

/// Floating pill navigation over the five main sections.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  /// The setting that records the tour was seen. It is app bookkeeping, so
  /// it is not audited.
  static const _seenKey = 'tour_done';

  int _index = 0;
  int? _tourStep;
  final _tourKeys = TourKeys();

  @override
  void initState() {
    super.initState();
    // The first time the main screen shows, offer the tour.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final seen = await ref.read(settingsServiceProvider).state(_seenKey);
      if (mounted && seen == null) _startTour();
    });
  }

  void _startTour() => setState(() {
    _index = 0;
    _tourStep = 0;
  });

  Future<void> _endTour() async {
    setState(() => _tourStep = null);
    await ref.read(settingsServiceProvider).setState(_seenKey, '1');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tourRequestProvider, (_, _) => _startTour());
    return RecurringStartup(child: _shell(context));
  }

  Widget _shell(BuildContext context) {
    final l10n = context.l10n;
    final items = [
      (Icons.home_rounded, l10n.pwHome),
      (Icons.receipt_long_rounded, l10n.pwTransactions),
      (Icons.pie_chart_rounded, l10n.pwBudgets),
      (Icons.flag_rounded, l10n.pwGoals),
      (Icons.more_horiz_rounded, l10n.pwMore),
    ];
    final tour = _tourStep;
    final shell = BudgetAlertsHost(
      onOpenBudgets: () => setState(() => _index = 2),
      child: PopScope(
        // Back ends the tour, then returns to Home, then leaves the app.
        canPop: _index == 0 && tour == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (tour != null) {
            _endTour();
          } else {
            setState(() => _index = 0);
          }
        },
        child: PwScreen(
          bottomBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Container(
              key: _tourKeys.nav,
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
                        key: index == items.length - 1 ? _tourKeys.more : null,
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
            0 => HomeScreen(
              onSeeAll: () => setState(() => _index = 1),
              onTour: _startTour,
              tourKeys: _tourKeys,
            ),
            1 => const TransactionsScreen(),
            2 => const BudgetsScreen(),
            3 => const GoalsScreen(),
            _ => const MoreScreen(),
          },
        ),
      ),
    );
    if (tour == null) return shell;
    return Stack(
      children: [
        shell,
        Positioned.fill(
          child: GuidedTour(
            steps: tourSteps(l10n, _tourKeys),
            index: tour,
            onNext: () {
              if (tour >= tourSteps(l10n, _tourKeys).length - 1) {
                _endTour();
              } else {
                setState(() => _tourStep = tour + 1);
              }
            },
            onBack: () => setState(() => _tourStep = tour - 1),
            onSkip: _endTour,
          ),
        ),
      ],
    );
  }
}
