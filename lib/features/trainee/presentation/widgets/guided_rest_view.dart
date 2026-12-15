import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Rest countdown view derived from [GuidedWorkoutState.restDeadlineUtc].
class GuidedRestView extends StatelessWidget {
  const GuidedRestView({
    required this.workout,
    required this.remaining,
    super.key,
  });

  final GuidedWorkoutState workout;
  final Duration remaining;

  static String formatCountdown(Duration duration) {
    final totalSeconds = (duration.inMilliseconds / 1000).ceil().clamp(0, 86400);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final totalSeconds =
        workout.restTotalSeconds > 0 ? workout.restTotalSeconds : kDefaultRestSeconds;
    final progress =
        (remaining.inMilliseconds / (totalSeconds * 1000)).clamp(0.0, 1.0);
    final formatted = formatCountdown(remaining);
    final spokenDuration = Duration(
      seconds: (remaining.inMilliseconds / 1000).ceil().clamp(0, 86400),
    );
    final timerSemanticsLabel = l10n.restRemainingLabel(spokenDuration);

    final nextIndex = GuidedWorkoutEngine.nextTargetIndex(workout);
    final nextExercise =
        nextIndex != null ? workout.exercises[nextIndex] : null;
    final nextExercisePos =
        nextIndex != null ? workout.runnablePosition(nextIndex) : 0;
    final nextSetNumber = nextIndex != null
        ? (workout.completedSets[nextIndex] + 1)
            .clamp(1, workout.exercises[nextIndex].sets)
        : 0;

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        tokens.spacingLg,
        0,
        tokens.spacingLg,
      ),
      child: GgConstrainedContent(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Semantics(
                key: const ValueKey('guided-rest-timer-semantics'),
                label: timerSemanticsLabel,
                liveRegion: true,
                excludeSemantics: true,
                child: SizedBox(
                  width: 196,
                  height: 196,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 10,
                          strokeCap: StrokeCap.round,
                          backgroundColor: tokens.surfaceVariant,
                          color: tokens.primary,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.text('Rest timer'),
                            style: textTheme.labelMedium?.copyWith(
                              color: tokens.onSurfaceMuted,
                            ),
                          ),
                          SizedBox(height: tokens.spacingXs),
                          Text(
                            formatted,
                            key: const ValueKey('guided-rest-countdown-text'),
                            style: textTheme.displaySmall?.copyWith(
                              color: tokens.onSurface,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (nextExercise != null && nextIndex != null) ...[
              SizedBox(height: tokens.spacingXl),
              Text(
                l10n.text('Up next'),
                style: textTheme.labelLarge?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
              ),
              SizedBox(height: tokens.spacingSm),
              GgCard(
                padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                child: Row(
                  children: [
                    ExerciseThumbnail(
                      imageUrl: nextExercise.imageUrl,
                      size: 52,
                      semanticLabel: nextExercise.name.isEmpty
                          ? l10n.text('Exercise unavailable')
                          : nextExercise.name,
                    ),
                    SizedBox(width: tokens.spacingSmMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nextExercise.name.isEmpty
                                ? l10n.text('Exercise unavailable')
                                : nextExercise.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              color: tokens.onSurface,
                            ),
                          ),
                          SizedBox(height: tokens.spacingXs),
                          Text(
                            '${l10n.text('Exercise {current} of {total}', values: {
                                  'current': nextExercisePos,
                                  'total': workout.runnableIndices.length,
                                })} · ${l10n.text('Set {current} of {total}', values: {
                                  'current': nextSetNumber,
                                  'total': nextExercise.sets,
                                })}',
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.onSurfaceMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pinned bottom controls for the rest screen (>= 56 dp tall).
class GuidedRestBottomBar extends StatelessWidget {
  const GuidedRestBottomBar({
    required this.onDecrease30,
    required this.onIncrease30,
    required this.onSkip,
    required this.onUndo,
    required this.canUndo,
    super.key,
  });

  final VoidCallback onDecrease30;
  final VoidCallback onIncrease30;
  final VoidCallback onSkip;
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
        Row(
          children: [
            Expanded(
              child: Semantics(
                label: l10n.text('Decrease rest by 30 seconds'),
                excludeSemantics: true,
                button: true,
                child: GgButton(
                  key: const ValueKey('guided-rest-minus30-button'),
                  label: l10n.text('−30s'),
                  variant: GgButtonVariant.outlined,
                  minHeight: 56,
                  expand: true,
                  onPressed: onDecrease30,
                ),
              ),
            ),
            SizedBox(width: tokens.spacingSm),
            Expanded(
              child: Semantics(
                label: l10n.text('Increase rest by 30 seconds'),
                excludeSemantics: true,
                button: true,
                child: GgButton(
                  key: const ValueKey('guided-rest-plus30-button'),
                  label: l10n.text('+30s'),
                  variant: GgButtonVariant.outlined,
                  minHeight: 56,
                  expand: true,
                  onPressed: onIncrease30,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spacingSm),
        GgButton(
          key: const ValueKey('guided-skip-rest-button'),
          label: l10n.text('Skip rest'),
          icon: Icons.skip_next_rounded,
          minHeight: 56,
          expand: true,
          onPressed: onSkip,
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
