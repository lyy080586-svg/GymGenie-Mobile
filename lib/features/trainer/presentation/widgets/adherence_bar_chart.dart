/// GymGenie — Trainer Monthly Schedule Adherence Bar Chart
library;

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class AdherenceBarChart extends StatelessWidget {
  const AdherenceBarChart({
    required this.summaries,
    required this.year,
    super.key,
  });

  final List<MonthlyAdherencePoint> summaries;
  final int year;

  String _shortMonthLabel(int month, String locale) {
    final safeMonth = month.clamp(1, 12);
    return DateFormat.MMM(locale).format(DateTime(year, safeMonth, 1));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final locale = Localizations.localeOf(context).toLanguageTag();

    final summaryDescription = summaries.isEmpty
        ? l10n.text('No monthly summaries yet.')
        : summaries
            .map(
              (m) =>
                  '${_shortMonthLabel(m.month, locale)}: ${m.adherencePercentage.round()}%',
            )
            .join(', ');

    return GgCard(
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text('Monthly schedule adherence rate (%)'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            l10n.text(
              'Monthly summary history for {year}',
              values: {'year': year},
            ),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
          ),
          SizedBox(height: tokens.spacingMd),
          if (summaries.isEmpty)
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                vertical: tokens.spacingLg,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 36,
                      color: tokens.onSurfaceMuted,
                    ),
                    SizedBox(height: tokens.spacingSm),
                    Text(
                      l10n.text('No monthly summaries yet.'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                    ),
                  ],
                ),
              ),
            )
          else
            Semantics(
              label:
                  '${l10n.text('Monthly schedule adherence rate (%)')}. $summaryDescription',
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final chartWidth = math.max(
                    constraints.maxWidth,
                    summaries.length * 56.0,
                  );
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: chartWidth,
                      height: 220,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          top: tokens.spacingSm,
                          end: tokens.spacingSm,
                        ),
                        child: BarChart(
                          BarChartData(
                            maxY: 100,
                            minY: 0,
                            alignment: BarChartAlignment.spaceAround,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              horizontalInterval: 25,
                              getDrawingHorizontalLine: (_) => FlLine(
                                color: tokens.outline.withValues(alpha: 0.45),
                                strokeWidth: 1,
                              ),
                            ),
                            extraLinesData: ExtraLinesData(
                              horizontalLines: [
                                HorizontalLine(
                                  y: 85,
                                  color: tokens.success.withValues(alpha: 0.7),
                                  strokeWidth: 1.5,
                                  dashArray: const [5, 5],
                                ),
                              ],
                            ),
                            borderData: FlBorderData(show: false),
                            barTouchData: BarTouchData(
                              enabled: true,
                              touchTooltipData: BarTouchTooltipData(
                                getTooltipColor: (_) => tokens.surfaceVariant,
                                getTooltipItem: (group, _, rod, __) {
                                  final idx = group.x;
                                  final point = (idx >= 0 &&
                                          idx < summaries.length)
                                      ? summaries[idx]
                                      : null;
                                  final label = point != null
                                      ? _shortMonthLabel(point.month, locale)
                                      : '';
                                  return BarTooltipItem(
                                    '$label\n${rod.toY.round()}%',
                                    TextStyle(
                                      color: tokens.onSurface,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  );
                                },
                              ),
                            ),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 38,
                                  interval: 25,
                                  getTitlesWidget: (value, meta) => Text(
                                    '${value.toInt()}%',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: tokens.onSurfaceMuted,
                                        ),
                                  ),
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 28,
                                  getTitlesWidget: (value, meta) {
                                    final idx = value.toInt();
                                    if (idx < 0 || idx >= summaries.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        _shortMonthLabel(
                                          summaries[idx].month,
                                          locale,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: tokens.onSurfaceMuted,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (var i = 0; i < summaries.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: summaries[i]
                                          .adherencePercentage
                                          .clamp(0, 100),
                                      width: 22,
                                      color: summaries[i].adherencePercentage >=
                                              85
                                          ? tokens.success
                                          : tokens.primary,
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(tokens.radiusSm),
                                      ),
                                      backDrawRodData:
                                          BackgroundBarChartRodData(
                                        show: true,
                                        toY: 100,
                                        color: tokens.surfaceVariant
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
