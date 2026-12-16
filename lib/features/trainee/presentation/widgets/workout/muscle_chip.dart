import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Compact themed chip for displaying a localized muscle group on day summaries
/// and exercise tiles.
class MuscleChip extends StatelessWidget {
  const MuscleChip({
    required this.muscleGroup,
    super.key,
  });

  final String muscleGroup;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final label = WorkoutPlanDisplayHelper.localizeMuscleGroup(
      muscleGroup,
      context.l10n,
    );
    if (label.isEmpty) return const SizedBox.shrink();

    return Semantics(
      label: label,
      child: Container(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tokens.spacingSm,
          vertical: tokens.spacingXs,
        ),
        decoration: BoxDecoration(
          color: tokens.primaryContainer.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(tokens.radiusFull),
          border: Border.all(
            color: tokens.primary.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(
            color: tokens.onPrimaryContainer,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

enum WorkoutBadgeTone {
  primary,
  energy,
  success,
  neutral,
}

/// Accessible pill badge for workout metadata (weekly/monthly, Active, Today,
/// Video, sets x reps, rest time).
class WorkoutMetaBadge extends StatelessWidget {
  const WorkoutMetaBadge({
    required this.label,
    super.key,
    this.icon,
    this.tone = WorkoutBadgeTone.neutral,
    this.semanticLabel,
  });

  final String label;
  final IconData? icon;
  final WorkoutBadgeTone tone;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;

    final (bg, fg, border) = switch (tone) {
      WorkoutBadgeTone.primary => (
          tokens.primaryContainer,
          tokens.onPrimaryContainer,
          tokens.primary.withValues(alpha: 0.28),
        ),
      WorkoutBadgeTone.energy => (
          tokens.energyContainer,
          tokens.onEnergyContainer,
          tokens.energy.withValues(alpha: 0.30),
        ),
      WorkoutBadgeTone.success => (
          tokens.successContainer,
          tokens.onSuccessContainer,
          tokens.success.withValues(alpha: 0.30),
        ),
      WorkoutBadgeTone.neutral => (
          tokens.surfaceVariant,
          tokens.onSurface,
          tokens.outline,
        ),
    };

    return Semantics(
      label: semanticLabel ?? label,
      child: Container(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tokens.spacingSm,
          vertical: tokens.spacingXs,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.radiusFull),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: fg),
              SizedBox(width: tokens.spacingXs),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
