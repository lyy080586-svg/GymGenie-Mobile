import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Modal bottom sheet displaying all exercises in the current workout with
/// completion badges and tap-to-jump navigation to unfinished exercises.
class GuidedOverviewSheet extends StatelessWidget {
  const GuidedOverviewSheet({
    required this.workout,
    required this.onJumpTo,
    super.key,
  });

  final GuidedWorkoutState workout;
  final ValueChanged<int> onJumpTo;

  static Future<void> show(
    BuildContext context, {
    required GuidedWorkoutState workout,
    required ValueChanged<int> onJumpTo,
  }) {
    final l10n = context.l10n;
    return GgBottomSheet.show<void>(
      context: context,
      title: l10n.text('Workout overview'),
      subtitle: l10n.setsProgress(workout.completedSetCount, workout.totalSets),
      child: GuidedOverviewSheet(
        workout: workout,
        onJumpTo: (index) {
          Navigator.of(context).pop();
          onJumpTo(index);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: workout.exercises.length,
      separatorBuilder: (_, __) => SizedBox(height: tokens.spacingSm),
      itemBuilder: (context, index) {
        final exercise = workout.exercises[index];
        final isRunnable = exercise.isRunnable;
        final isDone = workout.isExerciseDone(index);
        final isCurrent = index == workout.currentExercise &&
            workout.phase != GuidedPhase.summary;
        final canJump = isRunnable && !isDone && !isCurrent;
        final title = exercise.name.isEmpty
            ? l10n.text('Exercise unavailable')
            : exercise.name;

        final GgCardVariant variant = isCurrent
            ? GgCardVariant.highlighted
            : (isRunnable ? GgCardVariant.standard : GgCardVariant.muted);

        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: GgCard(
            key: ValueKey('guided-overview-row-$index'),
            variant: variant,
            onTap: canJump ? () => onJumpTo(index) : null,
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingSmMd,
              vertical: tokens.spacingSm,
            ),
            child: Row(
              children: [
                ExerciseThumbnail(
                  imageUrl: exercise.imageUrl,
                  size: 44,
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
                          color: isRunnable
                              ? tokens.onSurface
                              : tokens.onSurfaceMuted,
                        ),
                      ),
                      SizedBox(height: tokens.spacingXs),
                      Wrap(
                        spacing: tokens.spacingXs,
                        runSpacing: tokens.spacingXs,
                        children: [
                          if (!isRunnable)
                            GgStatusChip(
                              label: l10n.text('No sets prescribed'),
                              tone: GgStatusTone.neutral,
                            )
                          else
                            GgStatusChip(
                              label: l10n.setsProgress(
                                workout.completedSets[index],
                                exercise.sets,
                              ),
                              tone: isDone
                                  ? GgStatusTone.success
                                  : GgStatusTone.info,
                            ),
                          if (isCurrent)
                            GgStatusChip(
                              label: l10n.text('Current'),
                              tone: GgStatusTone.energy,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(width: tokens.spacingXs),
                if (isDone)
                  Semantics(
                    label: l10n.text('Completed'),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: tokens.success,
                    ),
                  )
                else if (canJump)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: tokens.onSurfaceMuted,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
