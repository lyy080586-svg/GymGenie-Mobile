import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/muscle_chip.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Selected workout day summary showing contextual day header, exercise & set
/// totals, optional muscle group chips, and the primary "Start workout" button
/// wired directly to the unchanged [onOpenWorkout] callback.
class WorkoutDaySummary extends StatelessWidget {
  const WorkoutDaySummary({
    required this.day,
    required this.onOpenWorkout,
    super.key,
  });

  final WorkoutDayDisplaySummary day;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final dayTitle = day.resolvedTitle(l10n);
    final weekdayFull = day.dayOfWeek != null &&
            day.dayOfWeek! >= 0 &&
            day.dayOfWeek! < 7
        ? WorkoutPlanDisplayHelper.weekdayFull(day.dayOfWeek!, l10n)
        : null;
    final showWeekdayHeader = weekdayFull != null &&
        weekdayFull.toLowerCase() != dayTitle.toLowerCase();
    final headerLabel = day.isToday
        ? l10n.text('Today’s workout')
        : showWeekdayHeader
            ? weekdayFull
            : l10n.text('Day summary');

    return GgCard(
      variant: day.isToday ? GgCardVariant.highlighted : GgCardVariant.standard,
      padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  headerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge?.copyWith(
                    color: tokens.onSurfaceMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (day.isToday)
                WorkoutMetaBadge(
                  label: l10n.text('Today'),
                  tone: WorkoutBadgeTone.energy,
                  icon: Icons.bolt_rounded,
                ),
            ],
          ),
          SizedBox(height: tokens.spacingSm),
          Wrap(
            spacing: tokens.spacingSm,
            runSpacing: tokens.spacingXs,
            children: [
              WorkoutMetaBadge(
                label: l10n.exerciseCount(day.exerciseCount),
                icon: Icons.fitness_center_rounded,
                tone: WorkoutBadgeTone.primary,
              ),
              if (day.totalSets > 0)
                WorkoutMetaBadge(
                  label: WorkoutPlanDisplayHelper.formatSetCount(
                    day.totalSets,
                    l10n,
                  ),
                  icon: Icons.repeat_rounded,
                  tone: WorkoutBadgeTone.neutral,
                ),
              for (final muscle in day.muscleGroups)
                MuscleChip(muscleGroup: muscle),
            ],
          ),
          if (day.hasExercises) ...[
            SizedBox(height: tokens.spacingSm),
            GgButton(
              label: l10n.text('Start workout'),
              icon: Icons.play_arrow_rounded,
              variant: GgButtonVariant.primary,
              expand: true,
              onPressed: () => onOpenWorkout(day.selection),
            ),
          ],
        ],
      ),
    );
  }
}
