/// GymGenie — Expandable Recent Workout Session Tile (Trainer View)
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class SessionTile extends StatefulWidget {
  const SessionTile({
    required this.session,
    super.key,
  });

  final PerformanceRecentSession session;

  @override
  State<SessionTile> createState() => _SessionTileState();
}

class _SessionTileState extends State<SessionTile> {
  bool _expanded = false;

  String _formatDuration(AppLocalizations l10n) {
    final minutes = TrainerPerformanceCalculator.durationWholeMinutes(
      widget.session.durationSeconds,
    );
    if (minutes < 1) {
      return l10n.text('< 1 min');
    }
    return l10n.text('{minutes} min', values: {'minutes': minutes});
  }

  String _formatWeight(double weight) {
    if (weight == weight.roundToDouble()) return weight.toInt().toString();
    return weight
        .toStringAsFixed(1)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final session = widget.session;

    final title = session.dayName ??
        session.planName ??
        l10n.text('Workout session');
    final dateText = DateFormat.yMMMd(locale).format(session.startedAt.toLocal());
    final durationText = _formatDuration(l10n);
    final setsSummary = l10n.text(
      '{done} of {total} sets',
      values: {
        'done': session.setsCompleted,
        'total': session.setsPlanned,
      },
    );
    final statusLabel = l10n.text(
      session.isCompleted ? 'Completed' : 'Partial',
    );

    return GgCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            toggled: _expanded,
            label: '$title, $statusLabel, $dateText, $setsSummary, $durationText',
            child: InkWell(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: tokens.spacingSm,
                            runSpacing: tokens.spacingXs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                                color: tokens.primary,
                              ),
                              Text(
                                title,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              GgStatusChip(
                                label: statusLabel,
                                tone: session.isCompleted
                                    ? GgStatusTone.success
                                    : GgStatusTone.warning,
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.spacingXs),
                          Wrap(
                            spacing: tokens.spacingSm,
                            runSpacing: tokens.spacingXs,
                            children: [
                              Text(
                                dateText,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: tokens.onSurfaceMuted),
                              ),
                              Text(
                                '·',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: tokens.onSurfaceMuted),
                              ),
                              Text(
                                setsSummary,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: tokens.onSurfaceMuted),
                              ),
                              Text(
                                '·',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: tokens.onSurfaceMuted),
                              ),
                              Text(
                                durationText,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: tokens.onSurfaceMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: tokens.spacingSm),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: tokens.outline.withValues(alpha: 0.5)),
            Padding(
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              child: session.exercises.isEmpty
                  ? Text(
                      l10n.text('No exercises recorded for this session.'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < session.exercises.length; i++) ...[
                          _ExerciseLogRow(
                            exercise: session.exercises[i],
                            formatWeight: _formatWeight,
                          ),
                          if (i < session.exercises.length - 1)
                            SizedBox(height: tokens.spacingSm),
                        ],
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExerciseLogRow extends StatelessWidget {
  const _ExerciseLogRow({
    required this.exercise,
    required this.formatWeight,
  });

  final PerformanceSessionExercise exercise;
  final String Function(double) formatWeight;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;

    final (icon, iconColor) = switch (exercise.status) {
      'completed' => (Icons.check_circle_outline_rounded, tokens.success),
      'skipped' => (Icons.cancel_outlined, tokens.error),
      _ => (Icons.help_outline_rounded, tokens.warning),
    };

    final completedSets = exercise.completedSetLogs;

    return Container(
      padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: Border.all(color: tokens.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: iconColor),
              SizedBox(width: tokens.spacingSm),
              Expanded(
                child: Text(
                  exercise.name.isNotEmpty
                      ? exercise.name
                      : l10n.text('Exercise'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              if (exercise.prescribedSets > 0)
                Text(
                  l10n.text(
                    '{done}/{total} sets',
                    values: {
                      'done': exercise.completedSets,
                      'total': exercise.prescribedSets,
                    },
                  ),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: tokens.primary,
                        fontWeight: FontWeight.w600,
                      ),
                ),
            ],
          ),
          if (exercise.status == 'skipped') ...[
            SizedBox(height: tokens.spacingXs),
            Text(
              l10n.text('Skipped by trainee'),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.error,
                  ),
            ),
          ] else if (exercise.status == 'incomplete' &&
              exercise.incompleteReason != null) ...[
            SizedBox(height: tokens.spacingXs),
            Text(
              l10n.text(
                'Reason: {reason}',
                values: {'reason': exercise.incompleteReason!},
              ),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: tokens.warning,
                  ),
            ),
          ],
          if (completedSets.isNotEmpty) ...[
            SizedBox(height: tokens.spacingSm),
            Wrap(
              spacing: tokens.spacingXs,
              runSpacing: tokens.spacingXs,
              children: [
                for (final s in completedSets)
                  Container(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: tokens.spacingSm,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      border: Border.all(
                        color: tokens.outline.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      s.weightKg != null
                          ? l10n.text(
                              'Set {number}: {reps} reps · {weight} kg',
                              values: {
                                'number': s.setNumber,
                                'reps': s.effectiveReps,
                                'weight': formatWeight(s.weightKg!),
                              },
                            )
                          : l10n.text(
                              'Set {number}: {reps} reps',
                              values: {
                                'number': s.setNumber,
                                'reps': s.effectiveReps,
                              },
                            ),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
