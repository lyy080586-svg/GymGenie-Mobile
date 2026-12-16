import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/workout_sync_outbox.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Post-workout summary screen showing completed counts, duration, an honest
/// local-only or sync-status notice, and actions to save/finish, undo (only
/// before final save), retry sync, or open workout history.
class GuidedSummaryView extends StatelessWidget {
  const GuidedSummaryView({
    required this.workout,
    required this.onDone,
    required this.onUndo,
    required this.onOpenHistory,
    this.persistenceEnabled = false,
    this.syncSnapshot = const WorkoutSyncSnapshot(),
    this.onSaveWorkout,
    this.onRetrySync,
    super.key,
  });

  final GuidedWorkoutState workout;
  final VoidCallback onDone;
  final VoidCallback onUndo;
  final VoidCallback onOpenHistory;
  final bool persistenceEnabled;
  final WorkoutSyncSnapshot syncSnapshot;
  final VoidCallback? onSaveWorkout;
  final VoidCallback? onRetrySync;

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

    final showPreSave = persistenceEnabled && !workout.isFinalized;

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
            _buildStatusBanner(context),
            SizedBox(height: tokens.spacingLg),
            if (showPreSave)
              GgButton(
                key: const ValueKey('guided-summary-save-button'),
                label: l10n.text('Save workout'),
                icon: Icons.check_circle_outline_rounded,
                minHeight: 56,
                expand: true,
                onPressed: onSaveWorkout,
              )
            else
              GgButton(
                key: const ValueKey('guided-summary-done-button'),
                label: l10n.text('Done'),
                minHeight: 56,
                expand: true,
                onPressed: onDone,
              ),
            if (persistenceEnabled &&
                workout.isFinalized &&
                !syncSnapshot.isSyncing &&
                (syncSnapshot.hasPermanentFailure || syncSnapshot.hasPending) &&
                onRetrySync != null) ...[
              SizedBox(height: tokens.spacingSm),
              GgButton(
                key: const ValueKey('guided-summary-retry-sync-button'),
                label: l10n.text('Retry sync'),
                icon: Icons.sync_rounded,
                variant: GgButtonVariant.outlined,
                minHeight: 56,
                expand: true,
                onPressed: onRetrySync,
              ),
            ],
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

  Widget _buildStatusBanner(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    if (!persistenceEnabled) {
      return _BannerBox(
        bannerKey: const ValueKey('guided-summary-not-saved-banner'),
        background: tokens.warningContainer,
        border: tokens.warning.withValues(alpha: 0.35),
        foreground: tokens.onWarningContainer,
        icon: Icons.info_outline_rounded,
        message: l10n.text(
          'This workout is not saved to your history yet. Workout tracking will be enabled once the server is ready.',
        ),
        textStyle: textTheme.bodyMedium,
      );
    }

    if (!workout.isFinalized) {
      return _BannerBox(
        bannerKey: const ValueKey('guided-summary-presave-banner'),
        background: tokens.infoContainer,
        border: tokens.info.withValues(alpha: 0.35),
        foreground: tokens.onInfoContainer,
        icon: Icons.rate_review_outlined,
        message: l10n.text(
          'Review your workout before saving. You can still undo the last set.',
        ),
        textStyle: textTheme.bodyMedium,
      );
    }

    if (syncSnapshot.isSyncing) {
      return _BannerBox(
        bannerKey: const ValueKey('guided-summary-syncing-banner'),
        background: tokens.infoContainer,
        border: tokens.info.withValues(alpha: 0.35),
        foreground: tokens.onInfoContainer,
        icon: Icons.sync_rounded,
        message: l10n.text('Saving workout...'),
        textStyle: textTheme.bodyMedium,
      );
    }

    if (syncSnapshot.hasPermanentFailure) {
      return _BannerBox(
        bannerKey: const ValueKey('guided-summary-error-banner'),
        background: tokens.errorContainer,
        border: tokens.error.withValues(alpha: 0.35),
        foreground: tokens.onErrorContainer,
        icon: Icons.error_outline_rounded,
        message: l10n.text('Could not sync workout. Please try again.'),
        textStyle: textTheme.bodyMedium,
      );
    }

    if (syncSnapshot.hasPending) {
      return _BannerBox(
        bannerKey: const ValueKey('guided-summary-offline-banner'),
        background: tokens.warningContainer,
        border: tokens.warning.withValues(alpha: 0.35),
        foreground: tokens.onWarningContainer,
        icon: Icons.cloud_off_rounded,
        message: l10n.text(
          'Saved on this device. It will sync automatically when you are back online.',
        ),
        textStyle: textTheme.bodyMedium,
      );
    }

    return _BannerBox(
      bannerKey: const ValueKey('guided-summary-saved-banner'),
      background: tokens.successContainer,
      border: tokens.success.withValues(alpha: 0.35),
      foreground: tokens.onSuccessContainer,
      icon: Icons.cloud_done_outlined,
      message: l10n.text(
        workout.endedEarly
            ? 'Partial workout saved to your history.'
            : 'Workout saved to your history.',
      ),
      textStyle: textTheme.bodyMedium,
    );
  }
}

class _BannerBox extends StatelessWidget {
  const _BannerBox({
    required this.bannerKey,
    required this.background,
    required this.border,
    required this.foreground,
    required this.icon,
    required this.message,
    required this.textStyle,
  });

  final Key bannerKey;
  final Color background;
  final Color border;
  final Color foreground;
  final IconData icon;
  final String message;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      key: bannerKey,
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground, size: 20),
          SizedBox(width: tokens.spacingSm),
          Expanded(
            child: Text(
              message,
              style: textStyle?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
