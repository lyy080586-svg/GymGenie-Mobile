/// GymGenie — Trainer Performance Execution Breakdown Donut Chart
library;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ExecutionDonut extends StatelessWidget {
  const ExecutionDonut({
    required this.model,
    super.key,
  });

  final BreakdownDonutModel model;

  Color _colorFor(BreakdownSliceKind kind, GymGenieTokens tokens) =>
      switch (kind) {
        BreakdownSliceKind.completed => tokens.success,
        BreakdownSliceKind.partialOrIncomplete => tokens.warning,
        BreakdownSliceKind.missedOrSkipped => tokens.error,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final numberFormat = NumberFormat.decimalPattern(locale);

    final summaryParts = model.slices
        .map(
          (s) =>
              '${l10n.text(s.labelKey)}: ${numberFormat.format(s.value)} (${s.percentage.round()}%)',
        )
        .join(', ');

    return GgCard(
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text('Execution breakdown (30 days)'),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          SizedBox(height: tokens.spacingMd),
          if (model.isEmpty)
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                vertical: tokens.spacingLg,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.pie_chart_outline_rounded,
                      size: 36,
                      color: tokens.onSurfaceMuted,
                    ),
                    SizedBox(height: tokens.spacingSm),
                    Text(
                      l10n.text('No data yet'),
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
                  '${l10n.text('Execution breakdown (30 days)')}. $summaryParts',
              child: Column(
                children: [
                  SizedBox(
                    height: 196,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PieChart(
                          PieChartData(
                            sectionsSpace: 3,
                            centerSpaceRadius: 54,
                            startDegreeOffset: -90,
                            sections: [
                              for (final slice in model.slices)
                                if (slice.value > 0)
                                  PieChartSectionData(
                                    value: slice.value.toDouble(),
                                    color: _colorFor(slice.kind, tokens),
                                    radius: 30,
                                    showTitle: false,
                                  ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              numberFormat.format(model.total),
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              l10n.text(
                                model.useSessionBreakdown
                                    ? 'Scheduled'
                                    : 'Exercises',
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: tokens.onSurfaceMuted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.spacingMd),
                  Column(
                    children: [
                      for (final slice in model.slices)
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            bottom: tokens.spacingXs,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _colorFor(slice.kind, tokens),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              SizedBox(width: tokens.spacingSm),
                              Expanded(
                                child: Text(
                                  l10n.text(slice.labelKey),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${numberFormat.format(slice.value)} (${slice.percentage.round()}%)',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: tokens.onSurface,
                                    ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
