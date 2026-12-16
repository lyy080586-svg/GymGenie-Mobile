import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Horizontally scrollable day/workout selector replacing nested accordions.
/// Highlights today's workout with a clear badge and supports RTL + >=48dp
/// touch targets.
class WorkoutDaySelector extends StatelessWidget {
  const WorkoutDaySelector({
    required this.days,
    required this.selectedIndex,
    required this.onSelectDay,
    super.key,
  });

  final List<WorkoutDayDisplaySummary> days;
  final int selectedIndex;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();

    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            for (var i = 0; i < days.length; i++) ...[
              if (i > 0) SizedBox(width: tokens.spacingSm),
              _DayTabChip(
                day: days[i],
                isSelected: i == selectedIndex,
                textTheme: textTheme,
                l10n: l10n,
                onTap: () => onSelectDay(i),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayTabChip extends StatelessWidget {
  const _DayTabChip({
    required this.day,
    required this.isSelected,
    required this.textTheme,
    required this.l10n,
    required this.onTap,
  });

  final WorkoutDayDisplaySummary day;
  final bool isSelected;
  final TextTheme textTheme;
  final AppLocalizations l10n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final title = day.resolvedTitle(l10n);
    final weekdayShort = day.dayOfWeek != null &&
            day.dayOfWeek! >= 0 &&
            day.dayOfWeek! < 7
        ? WorkoutPlanDisplayHelper.weekdayShort(day.dayOfWeek!, l10n)
        : null;

    final backgroundColor = isSelected
        ? tokens.primary
        : day.isToday
            ? tokens.energyContainer.withValues(alpha: 0.65)
            : tokens.surface;
    final foregroundColor = isSelected
        ? tokens.onPrimary
        : day.isToday
            ? tokens.onEnergyContainer
            : tokens.onSurface;
    final subColor = isSelected
        ? tokens.onPrimary.withValues(alpha: 0.85)
        : day.isToday
            ? tokens.onEnergyContainer.withValues(alpha: 0.85)
            : tokens.onSurfaceMuted;
    final borderColor = isSelected
        ? tokens.primary
        : day.isToday
            ? tokens.energy.withValues(alpha: 0.55)
            : tokens.outline;

    final semanticLabel = [
      title,
      if (weekdayShort != null) weekdayShort,
      if (day.isToday) l10n.text('Today'),
      l10n.exerciseCount(day.exerciseCount),
    ].join(', ');

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticLabel,
      child: Material(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: tokens.animationFast,
            curve: Curves.easeOut,
            constraints: const BoxConstraints(
              minHeight: 48,
              minWidth: 84,
              maxWidth: 200,
            ),
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingSmMd,
              vertical: tokens.spacingXs + 2,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: borderColor,
                width: isSelected || day.isToday ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (weekdayShort != null)
                      Text(
                        weekdayShort,
                        style: textTheme.labelSmall?.copyWith(
                          color: subColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (day.isToday) ...[
                      if (weekdayShort != null)
                        SizedBox(width: tokens.spacingXs),
                      Container(
                        padding: EdgeInsetsDirectional.symmetric(
                          horizontal: tokens.spacingXs,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? tokens.onPrimary.withValues(alpha: 0.2)
                              : tokens.energy,
                          borderRadius:
                              BorderRadius.circular(tokens.radiusFull),
                        ),
                        child: Text(
                          l10n.text('Today'),
                          style: textTheme.labelSmall?.copyWith(
                            color: isSelected
                                ? tokens.onPrimary
                                : tokens.onEnergy,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: tokens.spacingXs),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
