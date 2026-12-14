import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_history_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout_execution_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

export 'package:gym_genie/features/trainee/presentation/pages/workout_history_page.dart';

class WorkoutExecutionPage extends ConsumerStatefulWidget {
  const WorkoutExecutionPage({required this.selection, super.key});

  final WorkoutPlanSelection selection;

  @override
  ConsumerState<WorkoutExecutionPage> createState() =>
      _WorkoutExecutionPageState();
}

class _WorkoutExecutionPageState extends ConsumerState<WorkoutExecutionPage>
    with WidgetsBindingObserver {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(workoutExecutionControllerProvider.notifier)
            .checkForActiveSession();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  void _openExerciseDetail(WorkoutExercisePrescription prescription) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => TraineeExerciseDetailPage(prescription: prescription),
      ),
    );
  }

  void _openHistory() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const WorkoutHistoryPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workoutExecutionControllerProvider);
    final controller = ref.read(workoutExecutionControllerProvider.notifier);
    final l10n = context.l10n;

    if (state.activeSession != null &&
        state.timer.remaining > Duration.zero &&
        _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final remaining =
            ref.read(workoutExecutionControllerProvider).timer.remaining;
        if (remaining == Duration.zero) {
          _ticker?.cancel();
          _ticker = null;
        }
        setState(() {});
      });
    } else if (state.timer.remaining == Duration.zero && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }

    return GgScaffold(
      title: l10n.text('Workout session'),
      constrainBody: false,
      body: state.phase == WorkoutExecutionPhase.active &&
              state.activeSession != null
          ? _activeSession(context, state, controller)
          : state.phase == WorkoutExecutionPhase.awaitingDecision &&
                  state.activeSession != null
              ? _activeSessionPrompt(context, state, controller)
              : state.phase == WorkoutExecutionPhase.terminal &&
                      state.lastSession != null
                  ? _summary(context, state.lastSession!, controller, state)
                  : _planPreview(context, state, controller),
    );
  }

  Widget _scrollableColumn(BuildContext context, List<Widget> children) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        tokens.spacingMd,
        0,
        tokens.spacing3xl + bottomInset,
      ),
      child: GgConstrainedContent(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _planPreview(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return _scrollableColumn(context, [
      WorkoutSessionHeader(
        planName: widget.selection.planName,
        dayName: widget.selection.dayName,
      ),
      SizedBox(height: tokens.spacingMd),
      _progressLabel(context, 0, widget.selection.exercises.length),
      SizedBox(height: tokens.spacingSm),
      for (var i = 0; i < widget.selection.exercises.length; i++)
        WorkoutPrescriptionCard(
          exercise: widget.selection.exercises[i],
          displayNumber: i + 1,
          onTap: () => _openExerciseDetail(widget.selection.exercises[i]),
        ),
      if (state.phase == WorkoutExecutionPhase.loading || state.busy) ...[
        SizedBox(height: tokens.spacingMd),
        const Center(child: CircularProgressIndicator()),
      ],
      if (state.error != null) ...[
        SizedBox(height: tokens.spacingSm),
        WorkoutErrorBanner(error: state.error!, controller: controller),
      ],
      SizedBox(height: tokens.spacingMd),
      GgButton(
        label: l10n.text('Start workout'),
        icon: Icons.play_arrow_rounded,
        expand: true,
        onPressed: state.busy || state.isBackendBlocked
            ? null
            : () => controller.start(widget.selection),
      ),
      SizedBox(height: tokens.spacingSm),
      GgButton(
        label: l10n.text('Workout history'),
        icon: Icons.history_rounded,
        variant: GgButtonVariant.ghost,
        expand: true,
        onPressed: _openHistory,
      ),
    ]);
  }

  Widget _activeSessionPrompt(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final tokens = context.tokens;
    final session = state.activeSession!;
    final l10n = context.l10n;

    return _scrollableColumn(context, [
      GgCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.text('Active workout found'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            SizedBox(height: tokens.spacingXs),
            Text('${session.plan.planName} · ${session.plan.dayName}'),
            SizedBox(height: tokens.spacingMd),
            GgButton(
              label: l10n.text('Resume workout'),
              icon: Icons.play_arrow_rounded,
              expand: true,
              onPressed: state.busy ? null : controller.resumeActiveSession,
            ),
            SizedBox(height: tokens.spacingSm),
            GgButton(
              label: l10n.text('Abandon workout'),
              icon: Icons.stop_circle_outlined,
              variant: GgButtonVariant.outlined,
              expand: true,
              onPressed: state.busy ? null : () => _confirmAbandon(controller),
            ),
            SizedBox(height: tokens.spacingSm),
            Text(
              l10n.text('Starting another workout will not replace this one.'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
            ),
          ],
        ),
      ),
      if (state.error != null) ...[
        SizedBox(height: tokens.spacingSm),
        WorkoutErrorBanner(error: state.error!, controller: controller),
      ],
    ]);
  }

  Widget _activeSession(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final tokens = context.tokens;
    final session = state.activeSession!;
    final done =
        session.exercises.where((entry) => entry.status != null).length;
    final l10n = context.l10n;

    return _scrollableColumn(context, [
      WorkoutSessionHeader(
        planName: session.plan.planName,
        dayName: session.plan.dayName,
      ),
      SizedBox(height: tokens.spacingMd),
      _progressLabel(context, done, session.exercises.length),
      SizedBox(height: tokens.spacingXs),
      LinearProgressIndicator(
        value: session.exercises.isEmpty ? 0 : done / session.exercises.length,
      ),
      if (state.timer.remaining > Duration.zero)
        WorkoutRestTimerCard(state: state, controller: controller),
      SizedBox(height: tokens.spacingMd),
      for (var i = 0; i < session.exercises.length; i++)
        _executionExercise(
          context,
          session.exercises[i],
          state,
          controller,
          displayNumber: i + 1,
        ),
      if (state.error != null) ...[
        SizedBox(height: tokens.spacingSm),
        WorkoutErrorBanner(error: state.error!, controller: controller),
      ],
      SizedBox(height: tokens.spacingMd),
      GgButton(
        label: l10n.text('Complete workout'),
        icon: Icons.check_circle_outline_rounded,
        expand: true,
        onPressed: state.busy ? null : controller.complete,
      ),
      SizedBox(height: tokens.spacingSm),
      GgButton(
        label: l10n.text('Abandon workout'),
        icon: Icons.stop_circle_outlined,
        variant: GgButtonVariant.outlined,
        expand: true,
        onPressed: state.busy ? null : () => _confirmAbandon(controller),
      ),
    ]);
  }

  Widget _executionExercise(
    BuildContext context,
    WorkoutSessionExercise exercise,
    WorkoutExecutionState state,
    WorkoutExecutionController controller, {
    required int displayNumber,
  }) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final prescription = exercise.prescription;
    final terminal = exercise.status != null;

    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: tokens.spacingMd),
      child: GgCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              onTap: () => _openExerciseDetail(prescription),
              child: Row(
                children: [
                  ExerciseThumbnail(
                    imageUrl: prescription.imageUrl,
                    size: 48,
                    semanticLabel: prescription.name,
                  ),
                  SizedBox(width: tokens.spacingSmMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$displayNumber. ${prescription.name}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        SizedBox(height: tokens.spacingXs),
                        Text(
                          '${l10n.text('Prescribed')}: ${prescription.sets} ${l10n.text('sets')} · '
                          '${prescription.repetitions} ${l10n.text('repetitions')}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: tokens.onSurfaceMuted,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.info_outline_rounded,
                    color: tokens.onSurfaceMuted,
                    semanticLabel: l10n.text('View exercise details'),
                  ),
                ],
              ),
            ),
            if (prescription.notes?.trim().isNotEmpty == true)
              Padding(
                padding: EdgeInsetsDirectional.only(top: tokens.spacingXs),
                child: Text(
                  '${l10n.text('Trainer notes')}: ${prescription.notes!.trim()}',
                ),
              ),
            SizedBox(height: tokens.spacingSm),
            for (final set in exercise.sets)
              SetPerformanceRow(
                key: ValueKey('${exercise.id}:${set.setNumber}'),
                set: set,
                enabled: !terminal && !state.busy,
                onSave: (updated) => controller.recordSet(
                  exerciseSnapshotId: exercise.id,
                  set: updated,
                ),
              ),
            if (!terminal)
              Wrap(
                spacing: tokens.spacingSm,
                children: [
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : () => controller.setExerciseStatus(
                              exerciseSnapshotId: exercise.id,
                              status: WorkoutExerciseStatus.completed,
                            ),
                    child: Text(l10n.text('Mark exercise complete')),
                  ),
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : () => controller.setExerciseStatus(
                              exerciseSnapshotId: exercise.id,
                              status: WorkoutExerciseStatus.skipped,
                            ),
                    child: Text(l10n.text('Skip exercise')),
                  ),
                  TextButton(
                    onPressed: state.busy
                        ? null
                        : () => _markIncomplete(exercise, controller),
                    child: Text(l10n.text('Mark incomplete')),
                  ),
                ],
              )
            else
              GgStatusChip(
                label: _statusLabel(l10n, exercise.status!),
                tone: switch (exercise.status!) {
                  WorkoutExerciseStatus.completed => GgStatusTone.success,
                  WorkoutExerciseStatus.skipped => GgStatusTone.neutral,
                  WorkoutExerciseStatus.incomplete => GgStatusTone.warning,
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _markIncomplete(
    WorkoutSessionExercise exercise,
    WorkoutExecutionController controller,
  ) async {
    final reason = await _reasonDialog(
      title: context.l10n.text('Why was this exercise incomplete?'),
    );
    if (reason == null || !mounted) return;
    if (reason.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        AppTheme.feedbackSnackBar(
          context,
          message: context.l10n.text('Enter a reason to continue.'),
          isError: true,
        ),
      );
      return;
    }
    await controller.setExerciseStatus(
      exerciseSnapshotId: exercise.id,
      status: WorkoutExerciseStatus.incomplete,
      reason: reason,
    );
  }

  Future<String?> _reasonDialog({required String title}) async {
    final input = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: input,
          autofocus: true,
          maxLength: 300,
          decoration: InputDecoration(labelText: context.l10n.text('Reason')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, input.text),
            child: Text(context.l10n.text('Save')),
          ),
        ],
      ),
    ).whenComplete(input.dispose);
  }

  Future<void> _confirmAbandon(WorkoutExecutionController controller) async {
    final confirmed = await GgConfirmDialog.show(
      context: context,
      title: context.l10n.text('Abandon workout?'),
      message: context.l10n.text(
        'Your recorded performance will be kept, but this workout cannot be resumed.',
      ),
      confirmLabel: context.l10n.text('Abandon workout'),
      cancelLabel: context.l10n.text('Cancel'),
      isDestructive: true,
    );
    if (confirmed) await controller.abandon();
  }

  Widget _summary(
    BuildContext context,
    WorkoutSession session,
    WorkoutExecutionController controller,
    WorkoutExecutionState state,
  ) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final date =
        MaterialLocalizations.of(context).formatMediumDate(session.startedAt);
    final complete = session.exercises
        .where((e) => e.status == WorkoutExerciseStatus.completed)
        .length;
    final skipped = session.exercises
        .where((e) => e.status == WorkoutExerciseStatus.skipped)
        .length;
    final incomplete = session.exercises
        .where((e) => e.status == WorkoutExerciseStatus.incomplete)
        .length;

    return _scrollableColumn(context, [
      Icon(
        session.status == WorkoutSessionStatus.completed
            ? Icons.emoji_events_outlined
            : Icons.history_rounded,
        size: 56,
        color: tokens.primary,
      ),
      SizedBox(height: tokens.spacingSm),
      Text(
        l10n.text(
          session.status == WorkoutSessionStatus.completed
              ? 'Workout complete'
              : 'Workout abandoned',
        ),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      SizedBox(height: tokens.spacingMd),
      GgCard(
        child: Column(
          children: [
            GgListRow(
              title: session.plan.planName,
              subtitle: session.plan.dayName,
              showDivider: true,
            ),
            GgListRow(
              leading: const Icon(Icons.calendar_today_outlined),
              title: date,
              showDivider: true,
            ),
            if (session.duration != null)
              GgListRow(
                leading: const Icon(Icons.schedule_outlined),
                title:
                    '${session.duration!.inMinutes} ${l10n.text('minutes')}',
                showDivider: true,
              ),
            GgListRow(
              title: '${l10n.text('Completed')}: $complete',
              showDivider: true,
            ),
            GgListRow(
              title: '${l10n.text('Skipped')}: $skipped',
              showDivider: true,
            ),
            GgListRow(title: '${l10n.text('Incomplete')}: $incomplete'),
          ],
        ),
      ),
      if (session.status == WorkoutSessionStatus.abandoned) ...[
        SizedBox(height: tokens.spacingSm),
        Text(
          l10n.text('Recorded performance is retained with this session.'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
        ),
      ],
      if (state.error != null) ...[
        SizedBox(height: tokens.spacingSm),
        WorkoutErrorBanner(error: state.error!, controller: controller),
      ],
      SizedBox(height: tokens.spacingMd),
      GgButton(
        label: l10n.text('Workout history'),
        icon: Icons.history_rounded,
        variant: GgButtonVariant.outlined,
        expand: true,
        onPressed: _openHistory,
      ),
      SizedBox(height: tokens.spacingSm),
      GgButton(
        label: l10n.text('Start this workout'),
        expand: true,
        onPressed: state.busy ? null : () => controller.start(widget.selection),
      ),
    ]);
  }

  Widget _progressLabel(BuildContext context, int done, int total) {
    final tokens = context.tokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            context.l10n.text('Workout progress'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(width: tokens.spacingSm),
        Text('$done / $total'),
      ],
    );
  }

  String _statusLabel(AppLocalizations l10n, WorkoutExerciseStatus status) =>
      switch (status) {
        WorkoutExerciseStatus.completed => l10n.text('Completed'),
        WorkoutExerciseStatus.skipped => l10n.text('Skipped'),
        WorkoutExerciseStatus.incomplete => l10n.text('Incomplete'),
      };
}
