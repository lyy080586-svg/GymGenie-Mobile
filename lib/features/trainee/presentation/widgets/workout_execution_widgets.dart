import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Header showing the labeled plan pill (when distinct from day name) and the
/// day heading.
class WorkoutSessionHeader extends StatelessWidget {
  const WorkoutSessionHeader({
    required this.planName,
    required this.dayName,
    super.key,
  });

  final String planName;
  final String dayName;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final trimmedDay = dayName.trim();
    final trimmedPlan = planName.trim();
    final heading = trimmedDay.isNotEmpty
        ? trimmedDay
        : (trimmedPlan.isNotEmpty ? trimmedPlan : l10n.text('Workout plan'));
    final showPlanLabel = trimmedPlan.isNotEmpty && trimmedPlan != heading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showPlanLabel) ...[
          Container(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingSmMd,
              vertical: tokens.spacingXs,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusFull),
              border: Border.all(color: tokens.outline),
            ),
            child: Text(
              '${l10n.text('Workout plan')}: $trimmedPlan',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
            ),
          ),
          SizedBox(height: tokens.spacingSm),
        ],
        Text(
          heading,
          style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
        ),
      ],
    );
  }
}

/// Exercise prescription card on the workout preview screen.
/// Displays sequential numbering, lightweight exercise thumbnail, sets/reps,
/// and opens [TraineeExerciseDetailPage] on tap.
class WorkoutPrescriptionCard extends StatelessWidget {
  const WorkoutPrescriptionCard({
    required this.exercise,
    required this.displayNumber,
    required this.onTap,
    super.key,
  });

  final WorkoutExercisePrescription exercise;
  final int displayNumber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final title = exercise.name.trim().isEmpty
        ? l10n.text('Exercise unavailable')
        : exercise.name.trim();
    final notes = exercise.notes?.trim();

    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: tokens.spacingSm),
      child: GgCard(
        onTap: onTap,
        padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ExerciseThumbnail(
                  imageUrl: exercise.imageUrl,
                  size: 52,
                  semanticLabel: title,
                ),
                PositionedDirectional(
                  top: -6,
                  start: -6,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 22,
                      minHeight: 22,
                    ),
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: tokens.spacingXs,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.primary,
                      borderRadius: BorderRadius.circular(tokens.radiusFull),
                      border: Border.all(color: tokens.surface, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$displayNumber',
                      style: textTheme.labelSmall?.copyWith(
                        color: tokens.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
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
                    style: textTheme.titleSmall?.copyWith(
                      color: tokens.onSurface,
                    ),
                  ),
                  SizedBox(height: tokens.spacingXs),
                  Text(
                    '${exercise.sets} ${l10n.text('sets')} · '
                    '${exercise.repetitions} ${l10n.text('repetitions')}'
                    '${notes?.isNotEmpty == true ? '\n${l10n.text('Trainer notes')}: $notes' : ''}',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: tokens.spacingXs),
            Icon(
              Icons.chevron_right_rounded,
              color: tokens.onSurfaceMuted,
              semanticLabel: l10n.text('View exercise details'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Accessible banner distinguishing honest backend-unavailable states (warning
/// container, no Retry) from recoverable errors (error container, with Retry).
class WorkoutErrorBanner extends StatelessWidget {
  const WorkoutErrorBanner({
    required this.error,
    required this.controller,
    super.key,
  });

  final Object error;
  final WorkoutExecutionController controller;

  @override
  Widget build(BuildContext context) {
    final blocked = error is WorkoutBackendUnavailable;
    final validation = error is StateError;
    final l10n = context.l10n;
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;

    final message = validation
        ? l10n.text(switch ((error as StateError).message) {
            'missingPlan' => 'The workout plan is incomplete.',
            'emptyWorkout' => 'This workout day has no exercises.',
            'invalidExercise' => 'An exercise prescription is incomplete.',
            'incompleteReasonRequired' => 'Enter a reason to continue.',
            'invalidSet' => 'Enter valid repetitions and weight.',
            'completeSetsFirst' => 'Complete every prescribed set first.',
            'finishEachExercise' =>
              'Mark each exercise before completing the workout.',
            _ =>
              'We could not save this workout change. Your entry has not been confirmed.',
          })
        : l10n.text(
            blocked
                ? 'Workout tracking needs a backend update before it can be used.'
                : 'We could not save this workout change. Your entry has not been confirmed.',
          );

    final containerColor =
        blocked ? tokens.warningContainer : tokens.errorContainer;
    final foregroundColor =
        blocked ? tokens.onWarningContainer : tokens.onErrorContainer;
    final borderColor = (blocked ? tokens.warning : tokens.error)
        .withValues(alpha: 0.35);

    return Container(
      key: ValueKey(
        blocked ? 'workout-unavailable-banner' : 'workout-error-banner',
      ),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(color: borderColor),
      ),
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                blocked
                    ? Icons.info_outline_rounded
                    : Icons.error_outline_rounded,
                color: foregroundColor,
                size: 20,
              ),
              SizedBox(width: tokens.spacingSm),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (!blocked && !validation) ...[
            SizedBox(height: tokens.spacingXs),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: foregroundColor),
                onPressed: controller.canRetryLastOperation
                    ? controller.retryLastOperation
                    : controller.checkForActiveSession,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(l10n.text('Retry')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Rest timer card shown during an active workout session.
class WorkoutRestTimerCard extends StatelessWidget {
  const WorkoutRestTimerCard({
    required this.state,
    required this.controller,
    super.key,
  });

  final WorkoutExecutionState state;
  final WorkoutExecutionController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final remaining = state.timer.remaining;
    final seconds = remaining.inSeconds;
    final time = '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';

    return Padding(
      padding: EdgeInsetsDirectional.only(top: tokens.spacingSm),
      child: GgCard(
        variant: GgCardVariant.highlighted,
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tokens.spacingSmMd,
          vertical: tokens.spacingXs,
        ),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.timer_outlined,
            color: tokens.onPrimaryContainer,
          ),
          title: Text('${l10n.text('Rest timer')}: $time'),
          subtitle: Text(
            state.timer.isPaused
                ? l10n.text('Timer paused')
                : l10n.text('Time to recover'),
          ),
          trailing: Wrap(
            children: [
              IconButton(
                tooltip: l10n.text(
                  state.timer.isPaused ? 'Resume timer' : 'Pause timer',
                ),
                onPressed: state.timer.isPaused
                    ? controller.resumeRestTimer
                    : controller.pauseRestTimer,
                icon: Icon(
                  state.timer.isPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                ),
              ),
              IconButton(
                tooltip: l10n.text('Skip rest'),
                onPressed: controller.skipRestTimer,
                icon: const Icon(Icons.skip_next_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Per-set performance editor for an active workout exercise.
class SetPerformanceRow extends StatefulWidget {
  const SetPerformanceRow({
    required this.set,
    required this.enabled,
    required this.onSave,
    super.key,
  });

  final WorkoutSetPerformance set;
  final bool enabled;
  final ValueChanged<WorkoutSetPerformance> onSave;

  @override
  State<SetPerformanceRow> createState() => _SetPerformanceRowState();
}

class _SetPerformanceRowState extends State<SetPerformanceRow> {
  late final TextEditingController _reps;
  late final TextEditingController _weight;

  @override
  void initState() {
    super.initState();
    _reps = TextEditingController(
      text: widget.set.actualRepetitions?.toString() ?? '',
    );
    _weight = TextEditingController(
      text: widget.set.weightKg?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _reps.dispose();
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingXs),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: tokens.spacingSm,
        runSpacing: tokens.spacingXs,
        children: [
          GgStatusChip(
            label: '${l10n.text('Set')} ${widget.set.setNumber}',
            tone: widget.set.completed
                ? GgStatusTone.success
                : GgStatusTone.neutral,
          ),
          Text('${l10n.text('Target')}: ${widget.set.targetRepetitions}'),
          SizedBox(
            width: 96,
            child: TextField(
              key: ValueKey('actual-reps-${widget.set.setNumber}'),
              controller: _reps,
              enabled: widget.enabled,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.text('Actual reps'),
                isDense: true,
              ),
            ),
          ),
          SizedBox(
            width: 96,
            child: TextField(
              controller: _weight,
              enabled: widget.enabled,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l10n.text('Weight (kg)'),
                isDense: true,
              ),
            ),
          ),
          FilledButton.tonal(
            onPressed: !widget.enabled ? null : _save,
            child: Text(
              l10n.text(widget.set.completed ? 'Saved' : 'Complete set'),
            ),
          ),
        ],
      ),
    );
  }

  void _save() {
    final actual = int.tryParse(_reps.text.trim());
    final weight = _weight.text.trim().isEmpty
        ? null
        : double.tryParse(_weight.text.trim());
    if (actual == null ||
        actual < 0 ||
        (weight != null && (weight < 0 || !weight.isFinite)) ||
        (_weight.text.trim().isNotEmpty && weight == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppTheme.feedbackSnackBar(
          context,
          message: context.l10n.text('Enter valid repetitions and weight.'),
          isError: true,
        ),
      );
      return;
    }
    widget.onSave(
      WorkoutSetPerformance(
        setNumber: widget.set.setNumber,
        targetRepetitions: widget.set.targetRepetitions,
        actualRepetitions: actual,
        weightKg: weight,
        completed: true,
      ),
    );
  }
}
