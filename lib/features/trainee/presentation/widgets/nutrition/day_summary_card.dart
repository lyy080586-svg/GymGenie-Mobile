import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/macro_chip.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/macro_progress_bar.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Plan header & selected-day nutrition summary card with an animated calorie
/// ring and horizontal macro progress bars.
class DaySummaryCard extends StatelessWidget {
  const DaySummaryCard({
    required this.plan,
    required this.daySummary,
    required this.isToday,
    super.key,
  });

  final NutritionPlanSummary plan;
  final NutritionDaySummary daySummary;
  final bool isToday;

  String? _formatDateRange(BuildContext context) {
    final start = plan.startDate;
    final end = plan.endDate;
    if (start == null && end == null) return null;
    final locale = Localizations.localeOf(context).languageCode;
    final fmt = DateFormat.yMMMd(locale);
    if (start != null && end != null) {
      return '${fmt.format(start)} – ${fmt.format(end)}';
    }
    return fmt.format(start ?? end!);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final planTitle =
        plan.name.isNotEmpty ? plan.name : l10n.text('Nutrition plan');
    final dateRange = _formatDateRange(context);
    final dayLabel = l10n.text(
      NutritionPlanCalculator.weekdayKeys[daySummary.dayOfWeek],
    );
    final showFat = daySummary.totals.hasFat || plan.hasFatTarget;

    return GgCard(
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Plan header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tokens.successContainer,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.restaurant_menu_rounded,
                  size: 22,
                  color: tokens.onSuccessContainer,
                ),
              ),
              SizedBox(width: tokens.spacingSmMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      planTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(
                        color: tokens.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (plan.description != null) ...[
                      SizedBox(height: tokens.spacingXs / 2),
                      Text(
                        plan.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.onSurfaceMuted,
                        ),
                      ),
                    ],
                    if (plan.trainerName != null || dateRange != null) ...[
                      SizedBox(height: tokens.spacingXs),
                      Wrap(
                        spacing: tokens.spacingSm,
                        runSpacing: tokens.spacingXs,
                        children: [
                          if (plan.trainerName != null)
                            _MetaPill(
                              icon: Icons.person_outline_rounded,
                              label: plan.trainerName!,
                            ),
                          if (dateRange != null)
                            _MetaPill(
                              icon: Icons.calendar_today_outlined,
                              label: dateRange,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          SizedBox(height: tokens.spacingMd),
          Divider(height: 1, color: tokens.outline),
          SizedBox(height: tokens.spacingMd),

          // Selected day label
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l10n.text('Day summary')} · $dayLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: tokens.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isToday)
                GgStatusChip(
                  label: l10n.text('Today'),
                  tone: GgStatusTone.info,
                ),
            ],
          ),
          SizedBox(height: tokens.spacingMd),

          // Calorie ring + horizontal macro progress bars (responsive)
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale =
                  MediaQuery.textScalerOf(context).scale(1.0);
              final stackVertically =
                  constraints.maxWidth < 310 || textScale >= 1.35;

              final ring = CalorieProgressRing(
                actualCalories: daySummary.totals.calories,
                targetCalories: plan.targetCalories,
                size: stackVertically ? 104 : 112,
              );

              final bars = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  MacroProgressBar(
                    kind: MacroChipKind.protein,
                    label: l10n.text('Protein'),
                    actualGrams: daySummary.totals.protein,
                    targetGrams: plan.targetProtein,
                  ),
                  SizedBox(height: tokens.spacingSmMd),
                  MacroProgressBar(
                    kind: MacroChipKind.carbs,
                    label: l10n.text('Carbs'),
                    actualGrams: daySummary.totals.carbs,
                    targetGrams: plan.targetCarbs,
                  ),
                  if (showFat) ...[
                    SizedBox(height: tokens.spacingSmMd),
                    MacroProgressBar(
                      kind: MacroChipKind.fat,
                      label: l10n.text('Fat'),
                      actualGrams: daySummary.totals.fat ?? 0,
                      targetGrams: plan.targetFat,
                    ),
                  ],
                ],
              );

              if (stackVertically) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: ring),
                    SizedBox(height: tokens.spacingMd),
                    bars,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ring,
                  SizedBox(width: tokens.spacingMd),
                  Expanded(child: bars),
                ],
              );
            },
          ),

          // At most one subtle incomplete-data note on the day summary, only
          // when an actual food row is missing nutrition values.
          if (daySummary.hasIncompleteItems) ...[
            SizedBox(height: tokens.spacingMd),
            Row(
              key: const ValueKey('nutrition-day-incomplete-hint'),
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: tokens.onSurfaceMuted,
                ),
                SizedBox(width: tokens.spacingXs),
                Expanded(
                  child: Text(
                    l10n.text('Some nutrition values are incomplete'),
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: tokens.onSurfaceMuted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: tokens.onSurfaceMuted,
            ),
          ),
        ),
      ],
    );
  }
}
