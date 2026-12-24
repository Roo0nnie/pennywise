import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../application/insights_service.dart';

/// How much thicker the picked slice is drawn.
const donutGrowth = 8.0;

/// The slices of a spending donut. With one [selected] category, its slice is
/// thicker and the others fade.
List<PieChartSectionData> donutSections(
  List<CategorySpend> spend, {
  required CategorySpend? selected,
  required double radius,
}) => [
  for (final c in spend)
    PieChartSectionData(
      value: c.centavos.toDouble(),
      color: selected == null || selected.categoryId == c.categoryId
          ? Color(c.color)
          : Color(c.color).withAlpha(70),
      radius: selected?.categoryId == c.categoryId
          ? radius + donutGrowth
          : radius,
      showTitle: false,
    ),
];

/// Reports the category under a tap, or null for a tap beside the slices.
PieTouchData donutTouch(List<CategorySpend> spend, ValueChanged<int?> onTap) =>
    PieTouchData(
      touchCallback: (event, response) {
        if (event is! FlTapUpEvent) return;
        final index = response?.touchedSection?.touchedSectionIndex ?? -1;
        onTap(index < 0 ? null : spend[index].categoryId);
      },
    );

/// How long a slice takes to grow, or no time when motion is turned off.
Duration donutDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 200);
