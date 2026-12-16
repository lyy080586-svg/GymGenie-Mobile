import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Horizontally scrollable 7-day selector with today's day highlighted,
/// per-day meal dot indicators, RTL support, and >= 48 dp touch targets.
class DaySelector extends StatelessWidget {
  const DaySelector({
    required this.selectedDay,
    required this.todayDay,
    required this.mealCountForDay,
    required this.onSelectDay,
    super.key,
  });

  /// Selected weekday (`0 = Sunday .. 6 = Saturday`).
  final int selectedDay;

  /// Today's weekday (`0 = Sunday .. 6 = Saturday`).
  final int todayDay;

  /// Returns the number of meals scheduled for a given weekday.
  final int Function(int dayOfWeek) mealCountForDay;

  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsetsDirectional.symmetric(horizontal: tokens.spacingMd),
        itemCount: 7,
        separatorBuilder: (_, __) => SizedBox(width: tokens.spacingSm),
        itemBuilder: (context, dayIndex) {
          final isSelected = dayIndex == selectedDay;
          final isToday = dayIndex == todayDay;
          final hasMeals = mealCountForDay(dayIndex) > 0;
          final fullLabel =
              l10n.text(NutritionPlanCalculator.weekdayKeys[dayIndex]);
          final shortLabel =
              l10n.text(NutritionPlanCalculator.shortWeekdayKeys[dayIndex]);

          final bgColor = isSelected
              ? tokens.primary
              : isToday
                  ? tokens.primaryContainer
                  : tokens.surface;
          final fgColor = isSelected
              ? tokens.onPrimary
              : isToday
                  ? tokens.onPrimaryContainer
                  : tokens.onSurface;
          final borderColor = isSelected
              ? tokens.primary
              : isToday
                  ? tokens.primary.withValues(alpha: 0.45)
                  : tokens.outline;

          return Semantics(
            selected: isSelected,
            button: true,
            label: isToday
                ? '$fullLabel (${l10n.text('Today')})'
                : fullLabel,
            child: Material(
              color: bgColor,
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              child: InkWell(
                key: ValueKey('nutrition-day-chip-$dayIndex'),
                onTap: () => onSelectDay(dayIndex),
                borderRadius: BorderRadius.circular(tokens.radiusLg),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 48,
                  ),
                  child: Container(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: tokens.spacingSmMd,
                      vertical: tokens.spacingXs,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(tokens.radiusLg),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          shortLabel,
                          maxLines: 1,
                          style: textTheme.labelLarge?.copyWith(
                            color: fgColor,
                            fontWeight: isSelected || isToday
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isToday)
                              Text(
                                l10n.text('Today'),
                                maxLines: 1,
                                style: textTheme.labelSmall?.copyWith(
                                  color: fgColor.withValues(
                                    alpha: isSelected ? 0.9 : 0.85,
                                  ),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: hasMeals
                                      ? (isSelected
                                          ? tokens.onPrimary
                                          : tokens.primary)
                                      : Colors.transparent,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
