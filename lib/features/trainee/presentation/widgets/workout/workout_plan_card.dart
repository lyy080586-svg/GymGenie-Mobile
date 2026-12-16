import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/exercise_thumbnail.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/muscle_chip.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Selectable workout plan card showing plan title, colored weekly/monthly
/// badge, Active / Today indicators, workout day and exercise totals, optional
/// estimated duration, and a preview strip of up to 4 exercise thumbnails.
class WorkoutPlanCard extends StatelessWidget {
  const WorkoutPlanCard({
    required this.plan,
    required this.isSelected,
    required this.onSelect,
    super.key,
  });

  final WorkoutPlanDisplaySummary plan;
  final bool isSelected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final title =
        plan.name.isNotEmpty ? plan.name : l10n.text('Workout plan');
    final durationLabel =
        WorkoutPlanDisplayHelper.localizeDurationType(plan.durationType, l10n);
    final durationTone = plan.durationType == 'monthly'
        ? WorkoutBadgeTone.energy
        : WorkoutBadgeTone.primary;
    final estimatedLabel = WorkoutPlanDisplayHelper.formatEstimatedDuration(
      plan.estimatedDurationMinutes,
      l10n,
    );

    final dayCountLabel =
        WorkoutPlanDisplayHelper.formatDayCount(plan.days.length, l10n);
    final exerciseCountLabel = l10n.exerciseCount(plan.totalExercises);

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$title, $dayCountLabel, $exerciseCountLabel',
      child: Material(
        color: isSelected
            ? tokens.primaryContainer.withValues(alpha: 0.28)
            : tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect,
          child: AnimatedContainer(
            duration: tokens.animationFast,
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              border: Border.all(
                color: isSelected ? tokens.primary : tokens.outline,
                width: isSelected ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top row: Plan icon, title, and status/type badges
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? tokens.primary
                            : tokens.primaryContainer,
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.fitness_center_rounded,
                        size: 20,
                        color: isSelected
                            ? tokens.onPrimary
                            : tokens.onPrimaryContainer,
                      ),
                    ),
                    SizedBox(width: tokens.spacingSmMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: tokens.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: tokens.spacingXs),
                          Wrap(
                            spacing: tokens.spacingXs,
                            runSpacing: tokens.spacingXs,
                            children: [
                              if (durationLabel != null)
                                WorkoutMetaBadge(
                                  label: durationLabel,
                                  tone: durationTone,
                                  icon: Icons.calendar_today_rounded,
                                ),
                              if (plan.hasTodayWorkout)
                                WorkoutMetaBadge(
                                  label: l10n.text('Today'),
                                  tone: WorkoutBadgeTone.energy,
                                  icon: Icons.bolt_rounded,
                                )
                              else if (plan.isCurrent)
                                WorkoutMetaBadge(
                                  label: l10n.text('Active'),
                                  tone: WorkoutBadgeTone.success,
                                  icon: Icons.check_circle_outline_rounded,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spacingSm),

                // Plan stats strip (days, exercises, optional estimated duration)
                Wrap(
                  spacing: tokens.spacingMd,
                  runSpacing: tokens.spacingXs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _InlineStat(
                      icon: Icons.event_note_rounded,
                      label: dayCountLabel,
                    ),
                    _InlineStat(
                      icon: Icons.format_list_bulleted_rounded,
                      label: exerciseCountLabel,
                    ),
                    if (estimatedLabel != null)
                      _InlineStat(
                        icon: Icons.schedule_rounded,
                        label: estimatedLabel,
                      ),
                  ],
                ),

                // Exercise thumbnail preview strip (up to 4 items)
                if (plan.previewMedia.isNotEmpty) ...[
                  SizedBox(height: tokens.spacingSm),
                  WorkoutPreviewThumbnailStrip(
                    mediaList: plan.previewMedia,
                    totalExercises: plan.totalExercises,
                    thumbnailSize: 32,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineStat extends StatelessWidget {
  const _InlineStat({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: tokens.onSurfaceMuted),
        SizedBox(width: tokens.spacingXs),
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(
            color: tokens.onSurfaceMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
