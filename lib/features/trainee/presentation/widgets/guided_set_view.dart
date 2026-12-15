import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Scrollable performing-set body for the guided workout screen.
///
/// The primary "Complete set" button and "Undo last set" button are pinned in
/// [GuidedSetBottomBar] via `GgScaffold.bottomAction` so they remain visible
/// at 320 dp width and 1.3x text scale even when media is shown.
class GuidedSetView extends StatefulWidget {
  const GuidedSetView({
    required this.workout,
    super.key,
  });

  final GuidedWorkoutState workout;

  @override
  State<GuidedSetView> createState() => _GuidedSetViewState();
}

class _GuidedSetViewState extends State<GuidedSetView> {
  bool _descriptionExpanded = false;

  @override
  void didUpdateWidget(covariant GuidedSetView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workout.currentExercise != widget.workout.currentExercise) {
      _descriptionExpanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final workout = widget.workout;
    final exercise = workout.exercises[workout.currentExercise];
    final exercisePos = workout.runnablePosition(workout.currentExercise);
    final totalExercises = workout.runnableIndices.length;
    final currentSet = workout.currentSetNumber;
    final totalSetsForEx = exercise.sets;
    final overallProgress = workout.totalSets == 0
        ? 0.0
        : (workout.completedSetCount / workout.totalSets).clamp(0.0, 1.0);

    final screenHeight = MediaQuery.sizeOf(context).height;
    final mediaHeight = math.min(220.0, screenHeight * 0.28);
    final exerciseName = exercise.name.isEmpty
        ? l10n.text('Exercise unavailable')
        : exercise.name;

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        tokens.spacingSmMd,
        0,
        tokens.spacingLg,
      ),
      child: GgConstrainedContent(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: tokens.spacingSm,
              runSpacing: tokens.spacingXs,
              children: [
                GgStatusChip(
                  label: l10n.text(
                    'Exercise {current} of {total}',
                    values: {'current': exercisePos, 'total': totalExercises},
                  ),
                  tone: GgStatusTone.info,
                  icon: Icons.fitness_center_rounded,
                ),
                GgStatusChip(
                  label: l10n.text(
                    'Set {current} of {total}',
                    values: {'current': currentSet, 'total': totalSetsForEx},
                  ),
                  tone: GgStatusTone.energy,
                  icon: Icons.repeat_rounded,
                ),
              ],
            ),
            SizedBox(height: tokens.spacingSm),
            ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusFull),
              child: LinearProgressIndicator(
                value: overallProgress,
                minHeight: 6,
                backgroundColor: tokens.surfaceVariant,
                color: tokens.primary,
              ),
            ),
            SizedBox(height: tokens.spacingMd),
            ExerciseMediaStage(
              imageUrl: exercise.imageUrl,
              semanticLabel: exerciseName,
              height: mediaHeight,
            ),
            SizedBox(height: tokens.spacingMd),
            Text(
              exerciseName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
            ),
            SizedBox(height: tokens.spacingSm),
            GgCard(
              variant: GgCardVariant.highlighted,
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: tokens.spacingMd,
                vertical: tokens.spacingSmMd,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    color: tokens.onPrimaryContainer,
                    size: 22,
                  ),
                  SizedBox(width: tokens.spacingSm),
                  Expanded(
                    child: Text(
                      exercise.targetReps != null
                          ? l10n.targetReps(exercise.targetReps!)
                          : l10n.text('Target reps not set'),
                      style: textTheme.titleLarge?.copyWith(
                        color: tokens.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (exercise.notes?.isNotEmpty == true) ...[
              SizedBox(height: tokens.spacingMd),
              GgCard(
                variant: GgCardVariant.muted,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Trainer notes'),
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      exercise.notes!,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (exercise.description?.isNotEmpty == true) ...[
              SizedBox(height: tokens.spacingMd),
              GgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Description'),
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.onSurface,
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      exercise.description!,
                      maxLines: _descriptionExpanded ? null : 3,
                      overflow: _descriptionExpanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                    if (exercise.description!.length > 110) ...[
                      SizedBox(height: tokens.spacingXs),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: GgButton(
                          label: l10n.text(
                            _descriptionExpanded ? 'Show less' : 'Show more',
                          ),
                          variant: GgButtonVariant.ghost,
                          onPressed: () => setState(
                            () => _descriptionExpanded = !_descriptionExpanded,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (exercise.videoUrl?.trim().isNotEmpty == true) ...[
              SizedBox(height: tokens.spacingMd),
              ExerciseVideoPanel(
                videoUrl: exercise.videoUrl,
                initiallyExpanded: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pinned bottom actions for [GuidedSetView] (>= 56 dp tall).
class GuidedSetBottomBar extends StatelessWidget {
  const GuidedSetBottomBar({
    required this.onCompleteSet,
    required this.onUndo,
    required this.canUndo,
    super.key,
  });

  final VoidCallback onCompleteSet;
  final VoidCallback onUndo;
  final bool canUndo;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GgButton(
          key: const ValueKey('guided-complete-set-button'),
          label: l10n.text('Complete set'),
          icon: Icons.check_rounded,
          minHeight: 56,
          expand: true,
          onPressed: onCompleteSet,
        ),
        SizedBox(height: tokens.spacingXs),
        GgButton(
          key: const ValueKey('guided-undo-button'),
          label: l10n.text('Undo last set'),
          icon: Icons.undo_rounded,
          variant: GgButtonVariant.ghost,
          minHeight: 56,
          expand: true,
          onPressed: canUndo ? onUndo : null,
        ),
      ],
    );
  }
}
