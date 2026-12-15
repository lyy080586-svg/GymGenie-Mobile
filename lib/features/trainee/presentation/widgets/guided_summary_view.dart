import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Post-workout summary screen showing completed counts, duration, an honest
/// local-only notice, and actions to finish, undo, or view unavailable history.
class GuidedSummaryView extends StatelessWidget {
  const GuidedSummaryView({
    required this.workout,
    required this.onDone,
    required this.onUndo,
    required this.onOpenHistory,
    super.key,
  });

  final GuidedWorkoutState workout;
  final VoidCallback onDone;
  final VoidCallback onUndo;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final elapsed = workout.endedAtUtc == null
        ? Duration.zero
        : workout.endedAtUtc!.difference(workout.startedAtUtc);
    final durationMinutes = math.max(0, elapsed.inMinutes);
    final (Color badgeBg, Color badgeFg) = ggStatusColors(
      tokens,
      workout.endedEarly ? GgStatusTone.info : GgStatusTone.success,
    );

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        tokens.spacingLg,
        0,
        tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
      ),
      child: GgConstrainedContent(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  workout.endedEarly
                      ? Icons.flag_rounded
                      : Icons.emoji_events_rounded,
                  size: 32,
                  color: badgeFg,
                ),
              ),
            ),
            SizedBox(height: tokens.spacingMd),
            Text(
              l10n.text(
                workout.endedEarly ? 'Workout ended early' : 'Workout complete',
              ),
              textAlign: TextAlign.center,
              style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
            ),
            if (workout.dayName.isNotEmpty || workout.planName.isNotEmpty) ...[
              SizedBox(height: tokens.spacingXs),
              Text(
                workout.dayName.isNotEmpty ? workout.dayName : workout.planName,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
              ),
            ],
            SizedBox(height: tokens.spacingLg),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 520 ? 3 : 2;
                final spacing = tokens.spacingSm;
                final tileWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    SizedBox(
                      width: tileWidth,
                      child: GgStatTile(
                        label: l10n.text('Sets completed'),
                        value: l10n.text(
                          '{done} of {total}',
                          values: {
                            'done': workout.completedSetCount,
                            'total': workout.totalSets,
                          },
                        ),
                        icon: Icons.repeat_rounded,
                        tone: GgStatusTone.info,
                      ),
                    ),
                    SizedBox(
                      width: tileWidth,
                      child: GgStatTile(
                        label: l10n.text('Exercises completed'),
                        value: l10n.text(
                          '{done} of {total}',
                          values: {
                            'done': workout.completedExerciseCount,
                            'total': workout.runnableIndices.length,
                          },
                        ),
                        icon: Icons.fitness_center_rounded,
                        tone: GgStatusTone.success,
                      ),
                    ),
                    SizedBox(
                      width: columns == 3 ? tileWidth : constraints.maxWidth,
                      child: GgStatTile(
                        label: l10n.text('Duration'),
                        value: l10n.text(
                          '{minutes} min',
                          values: {'minutes': durationMinutes},
                        ),
                        icon: Icons.schedule_rounded,
                        tone: GgStatusTone.energy,
                      ),
                    ),
                  ],
                );
              },
            ),
            SizedBox(height: tokens.spacingMd),
            Container(
              key: const ValueKey('guided-summary-not-saved-banner'),
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              decoration: BoxDecoration(
                color: tokens.warningContainer,
                borderRadius: BorderRadius.circular(tokens.radiusLg),
                border: Border.all(
                  color: tokens.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: tokens.onWarningContainer,
                    size: 20,
                  ),
                  SizedBox(width: tokens.spacingSm),
                  Expanded(
                    child: Text(
                      l10n.text(
                        'This workout is not saved to your history yet. Workout tracking will be enabled once the server is ready.',
                      ),
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.onWarningContainer,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: tokens.spacingLg),
            GgButton(
              key: const ValueKey('guided-summary-done-button'),
              label: l10n.text('Done'),
              minHeight: 56,
              expand: true,
              onPressed: onDone,
            ),
            if (workout.canUndo) ...[
              SizedBox(height: tokens.spacingSm),
              GgButton(
                key: const ValueKey('guided-undo-button'),
                label: l10n.text('Undo last set'),
                icon: Icons.undo_rounded,
                variant: GgButtonVariant.ghost,
                minHeight: 56,
                expand: true,
                onPressed: onUndo,
              ),
            ],
            SizedBox(height: tokens.spacingSm),
            GgButton(
              key: const ValueKey('guided-summary-history-button'),
              label: l10n.text('Workout history'),
              icon: Icons.history_rounded,
              variant: GgButtonVariant.outlined,
              minHeight: 56,
              expand: true,
              onPressed: onOpenHistory,
            ),
          ],
        ),
      ),
    );
  }
}
