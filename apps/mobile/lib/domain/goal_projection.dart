/// One contribution (positive) or withdrawal (negative) on a day.
typedef GoalMove = ({DateTime date, int centavos});

/// When a goal will be reached if saving continues at the average rate.
class GoalProjection {
  const GoalProjection._();

  /// The average monthly saving is the net of all entries over the months
  /// from the first entry to [today], counting both partial months. Null
  /// when the goal is reached, nothing was saved, or the net is not positive.
  static DateTime? completion({
    required int targetCentavos,
    required int balanceCentavos,
    required List<GoalMove> moves,
    required DateTime today,
  }) {
    final remaining = targetCentavos - balanceCentavos;
    if (remaining <= 0 || moves.isEmpty) return null;
    final net = moves.fold<int>(0, (sum, m) => sum + m.centavos);
    if (net <= 0) return null;
    final first = moves
        .map((m) => m.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    var months = (today.year - first.year) * 12 + today.month - first.month + 1;
    if (months < 1) months = 1;
    // remaining / (net / months), rounded up to whole months.
    final needed = (remaining * months + net - 1) ~/ net;
    return _addMonths(DateTime(today.year, today.month, today.day), needed);
  }

  /// The same day [months] later, clamped to the length of that month.
  static DateTime _addMonths(DateTime from, int months) {
    final first = DateTime(from.year, from.month + months);
    final last = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, from.day > last ? last : from.day);
  }
}
