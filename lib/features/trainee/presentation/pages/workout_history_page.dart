import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Displays past trainee workout sessions (both completed and partial/abandoned)
/// read from Supabase with pull-to-refresh and clear empty/error states.
class WorkoutHistoryPage extends ConsumerStatefulWidget {
  const WorkoutHistoryPage({super.key});

  @override
  ConsumerState<WorkoutHistoryPage> createState() => _WorkoutHistoryPageState();
}

class _WorkoutHistoryPageState extends ConsumerState<WorkoutHistoryPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(workoutExecutionControllerProvider.notifier).loadHistory();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workoutExecutionControllerProvider);
    final tokens = context.tokens;
    final l10n = context.l10n;

    return GgScaffold(
      title: l10n.text('Workout history'),
      constrainBody: false,
      body: state.busy && state.history.isEmpty
          ? const GgSkeletonList(showSpinner: true, itemCount: 3)
          : state.error != null
              ? _buildErrorState(context, state)
              : state.history.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                        child: GgConstrainedContent(
                          maxWidth: 460,
                          child: GgEmptyState(
                            icon: Icons.history_rounded,
                            title: l10n.text('Workout history'),
                            message: l10n.text('No workout history yet.'),
                          ),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => ref
                          .read(workoutExecutionControllerProvider.notifier)
                          .loadHistory(),
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsetsDirectional.fromSTEB(
                          0,
                          tokens.spacingMd,
                          0,
                          tokens.spacing3xl +
                              MediaQuery.paddingOf(context).bottom,
                        ),
                        itemCount: state.history.length,
                        separatorBuilder: (_, __) =>
                            SizedBox(height: tokens.spacingSmMd),
                        itemBuilder: (context, index) => GgConstrainedContent(
                          maxWidth: 720,
                          child: _HistorySessionCard(
                            session: state.history[index],
                          ),
                        ),
                      ),
                    ),
    );
  }

  Widget _buildErrorState(BuildContext context, WorkoutExecutionState state) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final blocked = state.isBackendBlocked;
    final bg = blocked ? tokens.warningContainer : tokens.errorContainer;
    final fg = blocked ? tokens.onWarningContainer : tokens.onErrorContainer;
    final border =
        (blocked ? tokens.warning : tokens.error).withValues(alpha: 0.35);

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(
          tokens.spacingMd,
          tokens.spacingMd,
          tokens.spacingMd,
          tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              border: Border.all(color: border),
            ),
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      blocked
                          ? Icons.info_outline_rounded
                          : Icons.error_outline_rounded,
                      color: fg,
                      size: 20,
                    ),
                    SizedBox(width: tokens.spacingSm),
                    Expanded(
                      child: Text(
                        l10n.text(
                          blocked
                              ? 'Workout history is not available until the backend is ready.'
                              : 'Workout history could not be loaded.',
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: fg, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                if (!blocked) ...[
                  SizedBox(height: tokens.spacingXs),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: fg),
                      onPressed: () => ref
                          .read(workoutExecutionControllerProvider.notifier)
                          .loadHistory(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(l10n.text('Retry')),
                    ),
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

class _HistorySessionCard extends StatelessWidget {
  const _HistorySessionCard({required this.session});

  final WorkoutSession session;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final date =
        MaterialLocalizations.of(context).formatMediumDate(session.startedAt);
    final duration = session.duration;

    final (String statusLabel, GgStatusTone tone) = switch (session.status) {
      WorkoutSessionStatus.inProgress => (
          l10n.text('In progress'),
          GgStatusTone.info,
        ),
      WorkoutSessionStatus.completed => (
          l10n.text('Completed'),
          GgStatusTone.success,
        ),
      WorkoutSessionStatus.abandoned => (
          l10n.text('Partial'),
          GgStatusTone.warning,
        ),
    };

    final doneSets = session.exercises.fold<int>(
      0,
      (sum, ex) => sum + ex.sets.where((s) => s.completed).length,
    );
    final plannedSets = session.exercises.fold<int>(
      0,
      (sum, ex) =>
          sum + (ex.prescription.sets > 0 ? ex.prescription.sets : ex.sets.length),
    );
    final subtitleParts = <String>[
      if (session.plan.dayName.trim().isNotEmpty &&
          session.plan.dayName.trim() != session.plan.planName.trim())
        session.plan.dayName.trim(),
      date,
      if (duration != null) '${duration.inMinutes} ${l10n.text('minutes')}',
      if (plannedSets > 0) l10n.setsProgress(doneSets, plannedSets),
    ];

    return GgCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingXs,
          ),
          childrenPadding: EdgeInsetsDirectional.fromSTEB(
            tokens.spacingMd,
            0,
            tokens.spacingMd,
            tokens.spacingSm,
          ),
          title: Text(session.plan.planName),
          subtitle: Text(subtitleParts.join(' · ')),
          trailing: GgStatusChip(label: statusLabel, tone: tone),
          children: [
            for (final exercise in session.exercises) ...[
              GgListRow(
                title: exercise.prescription.name,
                subtitle: '${l10n.text(_historyStatus(exercise.status))} · '
                    '${exercise.sets.length} ${l10n.text('sets')}'
                    '${_exerciseReason(l10n, exercise)}',
              ),
              for (final set in exercise.sets)
                GgListRow(
                  padding: EdgeInsetsDirectional.symmetric(
                    vertical: tokens.spacingXs,
                  ),
                  leading: GgStatusChip(
                    label: '${l10n.text('Set')} ${set.setNumber}',
                    tone: GgStatusTone.neutral,
                  ),
                  title: '${l10n.text('Target')}: ${set.targetRepetitions} · '
                      '${l10n.text('Actual reps')}: ${set.actualRepetitions ?? '—'}',
                  subtitle:
                      '${l10n.text('Weight (kg)')}: ${set.weightKg ?? '—'}',
                ),
            ],
          ],
        ),
      ),
    );
  }

  static String _historyStatus(WorkoutExerciseStatus? status) =>
      switch (status) {
        WorkoutExerciseStatus.completed => 'Completed',
        WorkoutExerciseStatus.skipped => 'Skipped',
        WorkoutExerciseStatus.incomplete => 'Incomplete',
        null => 'Not recorded',
      };

  static String _exerciseReason(
    AppLocalizations l10n,
    WorkoutSessionExercise exercise,
  ) {
    final reason = exercise.incompleteReason?.trim().isNotEmpty == true
        ? exercise.incompleteReason!.trim()
        : exercise.skipReason?.trim().isNotEmpty == true
            ? exercise.skipReason!.trim()
            : null;
    return reason == null ? '' : '\n${l10n.text('Reason')}: $reason';
  }
}
