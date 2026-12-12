import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('Workout session'))),
      body: SafeArea(
        child: state.phase == WorkoutExecutionPhase.active &&
                state.activeSession != null
            ? _activeSession(context, state, controller)
            : state.phase == WorkoutExecutionPhase.awaitingDecision &&
                    state.activeSession != null
                ? _activeSessionPrompt(context, state, controller)
                : state.phase == WorkoutExecutionPhase.terminal &&
                        state.lastSession != null
                    ? _summary(context, state.lastSession!, controller, state)
                    : _planPreview(context, state, controller),
      ),
    );
  }

  EdgeInsets _scrollPadding(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return EdgeInsets.fromLTRB(
      AppTheme.spacingMd,
      AppTheme.spacingMd,
      AppTheme.spacingMd,
      AppTheme.spacing3xl + bottomInset,
    );
  }

  Widget _scrollableColumn(BuildContext context, List<Widget> children) {
    return SingleChildScrollView(
      padding: _scrollPadding(context),
      child: Align(
        alignment: AlignmentDirectional.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }

  Widget _sessionHeader(
    BuildContext context, {
    required String planName,
    required String dayName,
  }) {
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
          const SizedBox(height: AppTheme.spacingSm),
        ],
        Text(
          heading,
          style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
        ),
      ],
    );
  }

  Widget _planPreview(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final l10n = context.l10n;
    return _scrollableColumn(
      context,
      [
        _sessionHeader(
          context,
          planName: widget.selection.planName,
          dayName: widget.selection.dayName,
        ),
        const SizedBox(height: AppTheme.spacingMd),
        _progressLabel(context, 0, widget.selection.exercises.length),
        const SizedBox(height: AppTheme.spacingSm),
        for (var i = 0; i < widget.selection.exercises.length; i++)
          _prescriptionCard(
            context,
            widget.selection.exercises[i],
            displayNumber: i + 1,
          ),
        if (state.phase == WorkoutExecutionPhase.loading || state.busy) ...[
          const SizedBox(height: AppTheme.spacingMd),
          const Center(child: CircularProgressIndicator()),
        ],
        if (state.error != null) ...[
          const SizedBox(height: AppTheme.spacingSm),
          _errorPanel(context, state.error!, controller),
        ],
        const SizedBox(height: AppTheme.spacingMd),
        FilledButton.icon(
          onPressed: state.busy || state.isBackendBlocked
              ? null
              : () => controller.start(widget.selection),
          icon: const Icon(Icons.play_arrow),
          label: Text(l10n.text('Start workout')),
        ),
        const SizedBox(height: AppTheme.spacingSm),
        TextButton.icon(
          onPressed: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(builder: (_) => const WorkoutHistoryPage()),
          ),
          icon: const Icon(Icons.history),
          label: Text(l10n.text('Workout history')),
        ),
      ],
    );
  }

  Widget _prescriptionCard(
    BuildContext context,
    WorkoutExercisePrescription exercise, {
    required int displayNumber,
  }) {
    final l10n = context.l10n;
    return Card(
      margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
      child: ListTile(
        leading: CircleAvatar(child: Text('$displayNumber')),
        title: Text(exercise.name.isEmpty
            ? l10n.text('Exercise unavailable')
            : exercise.name),
        subtitle: Text(
          '${exercise.sets} ${l10n.text('sets')} · '
          '${exercise.repetitions} ${l10n.text('repetitions')}'
          '${exercise.notes?.trim().isNotEmpty == true ? '\n${l10n.text('Trainer notes')}: ${exercise.notes!.trim()}' : ''}',
        ),
        isThreeLine: exercise.notes?.trim().isNotEmpty == true,
      ),
    );
  }

  Widget _activeSessionPrompt(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final session = state.activeSession!;
    final l10n = context.l10n;
    return _scrollableColumn(
      context,
      [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.text('Active workout found'),
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppTheme.spacingXs),
                Text('${session.plan.planName} · ${session.plan.dayName}'),
                const SizedBox(height: AppTheme.spacingMd),
                FilledButton.icon(
                  onPressed: state.busy ? null : controller.resumeActiveSession,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(l10n.text('Resume workout')),
                ),
                const SizedBox(height: AppTheme.spacingSm),
                OutlinedButton.icon(
                  onPressed:
                      state.busy ? null : () => _confirmAbandon(controller),
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: Text(l10n.text('Abandon workout')),
                ),
                const SizedBox(height: AppTheme.spacingSm),
                Text(
                  l10n.text(
                      'Starting another workout will not replace this one.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        if (state.error != null) ...[
          const SizedBox(height: AppTheme.spacingSm),
          _errorPanel(context, state.error!, controller),
        ],
      ],
    );
  }

  Widget _activeSession(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final session = state.activeSession!;
    final done =
        session.exercises.where((entry) => entry.status != null).length;
    final l10n = context.l10n;
    return _scrollableColumn(
      context,
      [
        _sessionHeader(
          context,
          planName: session.plan.planName,
          dayName: session.plan.dayName,
        ),
        const SizedBox(height: AppTheme.spacingMd),
        _progressLabel(context, done, session.exercises.length),
        const SizedBox(height: AppTheme.spacingXs),
        LinearProgressIndicator(
          value:
              session.exercises.isEmpty ? 0 : done / session.exercises.length,
        ),
        if (state.timer.remaining > Duration.zero)
          _restTimer(context, state, controller),
        const SizedBox(height: AppTheme.spacingMd),
        for (var i = 0; i < session.exercises.length; i++)
          _executionExercise(
            context,
            session.exercises[i],
            state,
            controller,
            displayNumber: i + 1,
          ),
        if (state.error != null) ...[
          const SizedBox(height: AppTheme.spacingSm),
          _errorPanel(context, state.error!, controller),
        ],
        const SizedBox(height: AppTheme.spacingMd),
        FilledButton.icon(
          onPressed: state.busy ? null : controller.complete,
          icon: const Icon(Icons.check_circle_outline),
          label: Text(l10n.text('Complete workout')),
        ),
        const SizedBox(height: AppTheme.spacingSm),
        OutlinedButton.icon(
          onPressed: state.busy ? null : () => _confirmAbandon(controller),
          icon: const Icon(Icons.stop_circle_outlined),
          label: Text(l10n.text('Abandon workout')),
        ),
      ],
    );
  }

  Widget _executionExercise(
    BuildContext context,
    WorkoutSessionExercise exercise,
    WorkoutExecutionState state,
    WorkoutExecutionController controller, {
    required int displayNumber,
  }) {
    final l10n = context.l10n;
    final prescription = exercise.prescription;
    final terminal = exercise.status != null;
    return Card(
      margin: const EdgeInsets.only(bottom: AppTheme.spacingMd),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$displayNumber. ${prescription.name}',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTheme.spacingXs),
            Text(
                '${l10n.text('Prescribed')}: ${prescription.sets} ${l10n.text('sets')} · '
                '${prescription.repetitions} ${l10n.text('repetitions')}'),
            if (prescription.notes?.trim().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(top: AppTheme.spacingXs),
                child: Text(
                    '${l10n.text('Trainer notes')}: ${prescription.notes!.trim()}'),
              ),
            const SizedBox(height: AppTheme.spacingSm),
            for (final set in exercise.sets)
              _SetPerformanceRow(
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
                spacing: AppTheme.spacingSm,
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
              Chip(label: Text(_statusLabel(l10n, exercise.status!))),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.l10n.text('Enter a reason to continue.')),
      ));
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
          decoration: InputDecoration(
            labelText: context.l10n.text('Reason'),
          ),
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
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.text('Abandon workout?')),
        content: Text(context.l10n.text(
            'Your recorded performance will be kept, but this workout cannot be resumed.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.l10n.text('Abandon workout')),
          ),
        ],
      ),
    );
    if (confirm == true) await controller.abandon();
  }

  Widget _restTimer(
    BuildContext context,
    WorkoutExecutionState state,
    WorkoutExecutionController controller,
  ) {
    final remaining = state.timer.remaining;
    final seconds = remaining.inSeconds;
    final time = '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
    final l10n = context.l10n;
    return Card(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: .08),
      child: ListTile(
        leading: const Icon(Icons.timer_outlined),
        title: Text('${l10n.text('Rest timer')}: $time'),
        subtitle: Text(state.timer.isPaused
            ? l10n.text('Timer paused')
            : l10n.text('Time to recover')),
        trailing: Wrap(
          children: [
            IconButton(
              tooltip: l10n
                  .text(state.timer.isPaused ? 'Resume timer' : 'Pause timer'),
              onPressed: state.timer.isPaused
                  ? controller.resumeRestTimer
                  : controller.pauseRestTimer,
              icon: Icon(state.timer.isPaused ? Icons.play_arrow : Icons.pause),
            ),
            IconButton(
              tooltip: l10n.text('Skip rest'),
              onPressed: controller.skipRestTimer,
              icon: const Icon(Icons.skip_next),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(
    BuildContext context,
    WorkoutSession session,
    WorkoutExecutionController controller,
    WorkoutExecutionState state,
  ) {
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
    return _scrollableColumn(
      context,
      [
        Icon(
          session.status == WorkoutSessionStatus.completed
              ? Icons.emoji_events_outlined
              : Icons.history,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        Text(
          l10n.text(session.status == WorkoutSessionStatus.completed
              ? 'Workout complete'
              : 'Workout abandoned'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: AppTheme.spacingMd),
        Card(
          child: Column(
            children: [
              ListTile(
                  title: Text(session.plan.planName),
                  subtitle: Text(session.plan.dayName)),
              ListTile(
                  leading: const Icon(Icons.calendar_today), title: Text(date)),
              if (session.duration != null)
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(
                      '${session.duration!.inMinutes} ${l10n.text('minutes')}'),
                ),
              ListTile(title: Text('${l10n.text('Completed')}: $complete')),
              ListTile(title: Text('${l10n.text('Skipped')}: $skipped')),
              ListTile(title: Text('${l10n.text('Incomplete')}: $incomplete')),
            ],
          ),
        ),
        if (session.status == WorkoutSessionStatus.abandoned) ...[
          const SizedBox(height: AppTheme.spacingSm),
          Text(
              l10n.text('Recorded performance is retained with this session.')),
        ],
        if (state.error != null) ...[
          const SizedBox(height: AppTheme.spacingSm),
          _errorPanel(context, state.error!, controller),
        ],
        const SizedBox(height: AppTheme.spacingMd),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(builder: (_) => const WorkoutHistoryPage()),
          ),
          icon: const Icon(Icons.history),
          label: Text(l10n.text('Workout history')),
        ),
        const SizedBox(height: AppTheme.spacingSm),
        FilledButton(
          onPressed:
              state.busy ? null : () => controller.start(widget.selection),
          child: Text(l10n.text('Start this workout')),
        ),
      ],
    );
  }

  Widget _progressLabel(BuildContext context, int done, int total) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              context.l10n.text('Workout progress'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: AppTheme.spacingSm),
          Text('$done / $total'),
        ],
      );

  Widget _errorPanel(
    BuildContext context,
    Object error,
    WorkoutExecutionController controller,
  ) {
    final blocked = error is WorkoutBackendUnavailable;
    final l10n = context.l10n;
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final validation = error is StateError;
    final message = validation
        ? l10n.text(switch (error.message) {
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
        : l10n.text(blocked
            ? 'Workout tracking needs a backend update before it can be used.'
            : 'We could not save this workout change. Your entry has not been confirmed.');

    final containerColor =
        blocked ? tokens.warningContainer : tokens.errorContainer;
    final foregroundColor =
        blocked ? tokens.onWarningContainer : tokens.onErrorContainer;
    final borderColor = blocked
        ? tokens.warning.withValues(alpha: 0.35)
        : tokens.error.withValues(alpha: 0.35);

    return Container(
      key: ValueKey(blocked ? 'workout-unavailable-banner' : 'workout-error-banner'),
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
                style: TextButton.styleFrom(
                  foregroundColor: foregroundColor,
                ),
                onPressed: controller.canRetryLastOperation
                    ? controller.retryLastOperation
                    : controller.checkForActiveSession,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.text('Retry')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _statusLabel(AppLocalizations l10n, WorkoutExerciseStatus status) =>
      switch (status) {
        WorkoutExerciseStatus.completed => l10n.text('Completed'),
        WorkoutExerciseStatus.skipped => l10n.text('Skipped'),
        WorkoutExerciseStatus.incomplete => l10n.text('Incomplete'),
      };
}

class _SetPerformanceRow extends StatefulWidget {
  const _SetPerformanceRow({
    required this.set,
    required this.enabled,
    required this.onSave,
    super.key,
  });

  final WorkoutSetPerformance set;
  final bool enabled;
  final ValueChanged<WorkoutSetPerformance> onSave;

  @override
  State<_SetPerformanceRow> createState() => _SetPerformanceRowState();
}

class _SetPerformanceRowState extends State<_SetPerformanceRow> {
  late final TextEditingController _reps;
  late final TextEditingController _weight;

  @override
  void initState() {
    super.initState();
    _reps = TextEditingController(
        text: widget.set.actualRepetitions?.toString() ?? '');
    _weight =
        TextEditingController(text: widget.set.weightKg?.toString() ?? '');
  }

  @override
  void dispose() {
    _reps.dispose();
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingXs),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppTheme.spacingSm,
        runSpacing: AppTheme.spacingXs,
        children: [
          Chip(label: Text('${l10n.text('Set')} ${widget.set.setNumber}')),
          Text('${l10n.text('Target')}: ${widget.set.targetRepetitions}'),
          SizedBox(
            width: 94,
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
            width: 94,
            child: TextField(
              controller: _weight,
              enabled: widget.enabled,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l10n.text('Weight (kg)'),
                isDense: true,
              ),
            ),
          ),
          FilledButton.tonal(
            onPressed: !widget.enabled ? null : _save,
            child: Text(
                l10n.text(widget.set.completed ? 'Saved' : 'Complete set')),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.l10n.text('Enter valid repetitions and weight.')),
      ));
      return;
    }
    widget.onSave(WorkoutSetPerformance(
      setNumber: widget.set.setNumber,
      targetRepetitions: widget.set.targetRepetitions,
      actualRepetitions: actual,
      weightKg: weight,
      completed: true,
    ));
  }
}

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
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.text('Workout history'))),
      body: state.busy && state.history.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : state.error != null
              ? Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.spacingMd,
                      AppTheme.spacingMd,
                      AppTheme.spacingMd,
                      AppTheme.spacing3xl + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Builder(
                        builder: (context) {
                          final tokens = context.tokens;
                          final blocked = state.isBackendBlocked;
                          final bg = blocked
                              ? tokens.warningContainer
                              : tokens.errorContainer;
                          final fg = blocked
                              ? tokens.onWarningContainer
                              : tokens.onErrorContainer;
                          final border = (blocked ? tokens.warning : tokens.error)
                              .withValues(alpha: 0.35);
                          return Container(
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius:
                                  BorderRadius.circular(tokens.radiusLg),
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
                                        l10n.text(blocked
                                            ? 'Workout history is not available until the backend is ready.'
                                            : 'Workout history could not be loaded.'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(color: fg),
                                      ),
                                    ),
                                  ],
                                ),
                                if (!blocked) ...[
                                  SizedBox(height: tokens.spacingXs),
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: fg,
                                      ),
                                      onPressed: () => ref
                                          .read(
                                              workoutExecutionControllerProvider
                                                  .notifier)
                                          .loadHistory(),
                                      icon: const Icon(Icons.refresh),
                                      label: Text(l10n.text('Retry')),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                )
              : state.history.isEmpty
                  ? Center(child: Text(l10n.text('No workout history yet.')))
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(
                        AppTheme.spacingMd,
                        AppTheme.spacingMd,
                        AppTheme.spacingMd,
                        AppTheme.spacing3xl +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: state.history.length,
                      itemBuilder: (context, index) {
                        final session = state.history[index];
                        final date = MaterialLocalizations.of(context)
                            .formatMediumDate(session.startedAt);
                        final duration = session.duration;
                        return Card(
                          child: ExpansionTile(
                            title: Text(session.plan.planName),
                            subtitle: Text(duration == null
                                ? date
                                : '$date · ${duration.inMinutes} ${l10n.text('minutes')}'),
                            trailing: Text(l10n.text(switch (session.status) {
                              WorkoutSessionStatus.inProgress => 'In progress',
                              WorkoutSessionStatus.completed => 'Completed',
                              WorkoutSessionStatus.abandoned => 'Abandoned',
                            })),
                            children: [
                              for (final exercise in session.exercises) ...[
                                ListTile(
                                  title: Text(exercise.prescription.name),
                                  subtitle: Text(
                                    '${l10n.text(_historyStatus(exercise.status))} · '
                                    '${exercise.sets.length} ${l10n.text('sets')}'
                                    '${_exerciseReason(l10n, exercise)}',
                                  ),
                                ),
                                for (final set in exercise.sets)
                                  ListTile(
                                    dense: true,
                                    leading: Text(
                                        '${l10n.text('Set')} ${set.setNumber}'),
                                    title: Text(
                                      '${l10n.text('Target')}: ${set.targetRepetitions} · '
                                      '${l10n.text('Actual reps')}: ${set.actualRepetitions ?? '—'}',
                                    ),
                                    subtitle: Text(
                                      '${l10n.text('Weight (kg)')}: ${set.weightKg ?? '—'}',
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
    );
  }

  String _historyStatus(WorkoutExerciseStatus? status) => switch (status) {
        WorkoutExerciseStatus.completed => 'Completed',
        WorkoutExerciseStatus.skipped => 'Skipped',
        WorkoutExerciseStatus.incomplete => 'Incomplete',
        null => 'Not recorded',
      };

  String _exerciseReason(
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
