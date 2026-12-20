import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/period.dart';
import 'insights_service.dart';
import 'providers.dart';
import 'settings_service.dart';

final insightsServiceProvider = Provider(
  (ref) => InsightsService(ref.watch(databaseProvider)),
);

/// Weekly, monthly and payday periods under the user's settings.
final periodResolverProvider = Provider((ref) {
  final preferences =
      ref.watch(preferencesProvider).value ?? const Preferences();
  return PeriodResolver(
    monthStartDay: preferences.monthStartDay,
    firstDayOfWeek: preferences.formats.firstDayOfWeek,
  );
});

final categorySpendProvider = StreamProvider.autoDispose
    .family<List<CategorySpend>, Period>((ref, period) {
      final service = ref.watch(insightsServiceProvider);
      return service.watching(() => service.spendByCategory(period));
    });

/// What to chart and under which settings. A record, so that equal requests
/// share one query.
typedef TrendRequest = ({
  TrendRange range,
  PeriodResolver resolver,
  DateTime today,
});

final trendProvider = StreamProvider.autoDispose
    .family<List<TrendBucket>, TrendRequest>((ref, request) {
      final service = ref.watch(insightsServiceProvider);
      final periods = trendPeriods(
        request.resolver,
        request.range,
        request.today,
      );
      return service.watching(() => service.trend(periods));
    });

/// The argument says whether to show the previous month.
final savingsProvider = StreamProvider.autoDispose.family<SavingsSummary, bool>(
  (ref, previous) {
    final service = ref.watch(insightsServiceProvider);
    return service.watching(() => service.savings(previous: previous));
  },
);

final dashboardInsightsProvider = StreamProvider.autoDispose<List<Insight>>((
  ref,
) {
  final service = ref.watch(insightsServiceProvider);
  return service.watching(service.insights);
});
