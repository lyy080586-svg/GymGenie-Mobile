import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/exercise_thumbnail.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/muscle_chip.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Card-style exercise item with a rounded leading thumbnail (RTL-aware,
/// play-icon overlay when video exists), exercise name, optional muscle group
/// chip, compact sets x reps + optional rest line, and unchanged tap navigation
/// via [onTap].
class WorkoutExerciseTile extends StatelessWidget {
  const WorkoutExerciseTile({
    required this.item,
    required this.onTap,
    super.key,
  });

  final WorkoutExerciseDisplayItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final prescription = item.prescription;
    final title = item.displayName.isEmpty
        ? l10n.text('Exercise unavailable')
        : item.displayName;
    final setsReps = WorkoutPlanDisplayHelper.formatSetsAndReps(
      prescription.sets,
      prescription.repetitions,
      l10n,
    );
    final restLabel =
        WorkoutPlanDisplayHelper.formatRestDuration(item.restSeconds, l10n);
    final notes = prescription.notes?.trim();

    return Semantics(
      button: true,
      hint: l10n.text('View exercise details'),
      child: Material(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              border: Border.all(color: tokens.outline),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                WorkoutExerciseThumbnail(
                  media: item.media,
                  size: 64,
                  semanticLabel: title,
                ),
                SizedBox(width: tokens.spacingSmMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: tokens.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: tokens.spacingXs),
                      Wrap(
                        spacing: tokens.spacingXs,
                        runSpacing: tokens.spacingXs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (setsReps != null)
                            WorkoutMetaBadge(
                              label: setsReps,
                              tone: WorkoutBadgeTone.primary,
                              icon: Icons.repeat_rounded,
                            ),
                          if (restLabel != null)
                            WorkoutMetaBadge(
                              label: restLabel,
                              tone: WorkoutBadgeTone.neutral,
                              icon: Icons.timer_outlined,
                            ),
                          if (item.muscleGroup != null)
                            MuscleChip(muscleGroup: item.muscleGroup!),
                          if (item.media.hasVideo)
                            WorkoutMetaBadge(
                              label: l10n.text('Video'),
                              tone: WorkoutBadgeTone.energy,
                              icon: Icons.videocam_rounded,
                            ),
                        ],
                      ),
                      if (notes != null && notes.isNotEmpty) ...[
                        SizedBox(height: tokens.spacingXs),
                        Text(
                          notes,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: tokens.spacingXs),
                Icon(
                  Icons.chevron_right_rounded,
                  color: tokens.onSurfaceMuted,
                  size: 22,
                  semanticLabel: l10n.text('View exercise details'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
