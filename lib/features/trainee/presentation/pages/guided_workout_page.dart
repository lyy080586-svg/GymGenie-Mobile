import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_history_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/guided_workout_controller.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/guided_overview_sheet.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/guided_rest_view.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/guided_set_view.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/guided_summary_view.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Guided trainee workout screen running in local mode with deadline-based rest
/// timer, same-day resume, overview jump, undo, and honest unsaved summary.
class GuidedWorkoutPage extends ConsumerStatefulWidget {
  const GuidedWorkoutPage({
    required this.selection,
    super.key,
  });

  final WorkoutPlanSelection selection;

  @override
  ConsumerState<GuidedWorkoutPage> createState() => _GuidedWorkoutPageState();
}

class _GuidedWorkoutPageState extends ConsumerState<GuidedWorkoutPage>
    with WidgetsBindingObserver {
  late final GuidedWorkoutLaunchKey _launchKey =
      GuidedWorkoutLaunchKey(widget.selection);
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final view = ref.read(guidedWorkoutControllerProvider(_launchKey));
      if (view.workout?.phase == GuidedPhase.resting) {
        unawaited(
          ref.read(guidedWorkoutControllerProvider(_launchKey).notifier).tick(),
        );
        setState(() {});
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final notifier =
        ref.read(guidedWorkoutControllerProvider(_launchKey).notifier);
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(notifier.onAppResumed());
        setState(() {});
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        unawaited(notifier.onAppBackgrounded());
      case AppLifecycleState.detached:
        unawaited(notifier.onAppDetached());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _handleBackRequest(GuidedWorkoutViewState view) async {
    final workout = view.workout;
    if (view.status != GuidedWorkoutViewStatus.ready ||
        workout == null ||
        workout.phase == GuidedPhase.summary) {
      if (workout?.phase == GuidedPhase.summary &&
          (!view.persistenceEnabled || workout!.isFinalized)) {
        await ref
            .read(guidedWorkoutControllerProvider(_launchKey).notifier)
            .finish();
      }
      if (mounted) Navigator.of(context).pop();
      return;
    }

    final l10n = context.l10n;
    if (view.persistenceEnabled) {
      final hasProgress =
          workout.completedSetCount > 0 || workout.hasServerSessionStarted;
      final confirm = await GgConfirmDialog.show(
        context: context,
        title: l10n.text('End workout?'),
        message: l10n.text(
          hasProgress
              ? 'Your completed sets will be saved as an incomplete workout.'
              : 'No sets were completed yet. Leave without saving?',
        ),
        confirmLabel: l10n.text(hasProgress ? 'End workout' : 'Leave'),
        cancelLabel: l10n.text('Stay'),
        isDestructive: hasProgress,
      );
      if (confirm && mounted) {
        final shouldPop = await ref
            .read(guidedWorkoutControllerProvider(_launchKey).notifier)
            .endWorkout();
        if (shouldPop && mounted) {
          Navigator.of(context).pop();
        }
      }
      return;
    }

    final leave = await GgConfirmDialog.show(
      context: context,
      title: l10n.text('Leave workout?'),
      message: l10n.text(
        'Your progress stays on this device until the end of today.',
      ),
      confirmLabel: l10n.text('Leave'),
      cancelLabel: l10n.text('Stay'),
    );
    if (leave && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _confirmEndWorkout() async {
    final l10n = context.l10n;
    final view = ref.read(guidedWorkoutControllerProvider(_launchKey));
    final workout = view.workout;
    final hasProgress = workout != null &&
        (workout.completedSetCount > 0 || workout.hasServerSessionStarted);
    final end = await GgConfirmDialog.show(
      context: context,
      title: l10n.text('End workout?'),
      message: l10n.text(
        view.persistenceEnabled
            ? (hasProgress
                ? 'Your completed sets will be saved as an incomplete workout.'
                : 'No sets were completed yet. Leave without saving?')
            : 'Your current workout will finish now and show a summary.',
      ),
      confirmLabel: l10n.text('End workout'),
      cancelLabel: l10n.text('Cancel'),
      isDestructive: true,
    );
    if (end && mounted) {
      final shouldPop = await ref
          .read(guidedWorkoutControllerProvider(_launchKey).notifier)
          .endWorkout();
      if (shouldPop && mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _confirmDiscardAndStartNew() async {
    final l10n = context.l10n;
    final discard = await GgConfirmDialog.show(
      context: context,
      title: l10n.text('Start a new workout?'),
      message: l10n.text(
        'Your unfinished workout from earlier today will be discarded.',
      ),
      confirmLabel: l10n.text('Start new workout'),
      cancelLabel: l10n.text('Cancel'),
      isDestructive: true,
    );
    if (discard && mounted) {
      await ref
          .read(guidedWorkoutControllerProvider(_launchKey).notifier)
          .discardPendingAndStartNew();
    }
  }

  void _announcePhaseTransition(
    GuidedPhase? previous,
    GuidedPhase? next,
  ) {
    if (previous == next || next == null) return;
    final view = View.of(context);
    final dir = Directionality.of(context);
    final l10n = context.l10n;
    if (next == GuidedPhase.resting) {
      unawaited(
        SemanticsService.sendAnnouncement(view, l10n.text('Rest started'), dir),
      );
    } else if (previous == GuidedPhase.resting &&
        next == GuidedPhase.performing) {
      unawaited(
        SemanticsService.sendAnnouncement(
          view,
          l10n.text('Rest finished'),
          dir,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(guidedWorkoutControllerProvider(_launchKey));
    final controller =
        ref.read(guidedWorkoutControllerProvider(_launchKey).notifier);
    final clock = ref.watch(guidedWorkoutClockProvider);
    final l10n = context.l10n;
    final workout = view.workout;

    ref.listen<GuidedWorkoutViewState>(
      guidedWorkoutControllerProvider(_launchKey),
      (prev, next) => _announcePhaseTransition(
        prev?.workout?.phase,
        next.workout?.phase,
      ),
    );

    final showActiveActions = view.status == GuidedWorkoutViewStatus.ready &&
        workout != null &&
        workout.phase != GuidedPhase.summary;

    Widget? bottomAction;
    if (view.status == GuidedWorkoutViewStatus.ready && workout != null) {
      if (workout.phase == GuidedPhase.performing) {
        bottomAction = GuidedSetBottomBar(
          onCompleteSet: controller.completeSet,
          onUndo: controller.undo,
          canUndo: workout.canUndo,
        );
      } else if (workout.phase == GuidedPhase.resting) {
        bottomAction = GuidedRestBottomBar(
          onDecrease30: () => controller.adjustRest(-kRestAdjustStepSeconds),
          onIncrease30: () => controller.adjustRest(kRestAdjustStepSeconds),
          onSkip: controller.skipRest,
          onUndo: controller.undo,
          canUndo: workout.canUndo,
        );
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_handleBackRequest(view));
        }
      },
      child: GgScaffold(
        title: l10n.text('Workout session'),
        constrainBody: false,
        maxContentWidth: 720,
        leading: IconButton(
          tooltip: l10n.text('Back'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => _handleBackRequest(view),
        ),
        actions: showActiveActions
            ? [
                IconButton(
                  key: const ValueKey('guided-overview-button'),
                  tooltip: l10n.text('Workout overview'),
                  icon: const Icon(Icons.format_list_numbered_rounded),
                  onPressed: () => GuidedOverviewSheet.show(
                    context,
                    workout: workout,
                    onJumpTo: controller.jumpTo,
                  ),
                ),
                GgButton(
                  key: const ValueKey('guided-end-button'),
                  label: l10n.text('End'),
                  variant: GgButtonVariant.ghost,
                  onPressed: _confirmEndWorkout,
                ),
              ]
            : null,
        bottomAction: bottomAction,
        body: _buildBody(context, view, controller, clock),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    GuidedWorkoutViewState view,
    GuidedWorkoutController controller,
    DateTime Function() clock,
  ) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    switch (view.status) {
      case GuidedWorkoutViewStatus.loading:
        return const GgSkeletonList(showSpinner: true, itemCount: 3);

      case GuidedWorkoutViewStatus.error:
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: GgErrorState(
                title: l10n.text('Workout session'),
                message: l10n.error(view.error ?? 'Unknown error'),
                actionLabel: l10n.text('Back'),
                onRetry: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        );

      case GuidedWorkoutViewStatus.empty:
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: GgEmptyState(
                icon: Icons.fitness_center_outlined,
                title: l10n.text('Workout session'),
                message: l10n.text(
                  'This workout has no exercises with sets to perform.',
                ),
                actionLabel: l10n.text('Back'),
                onAction: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        );

      case GuidedWorkoutViewStatus.resumePrompt:
        final pending = view.pendingResume!;
        final isRecovered = pending.recoveredFromKill;
        return Center(
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: GgCard(
                padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.text(
                        isRecovered
                            ? 'Previous workout saved'
                            : 'Resume unfinished workout',
                      ),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      l10n.text(
                        isRecovered
                            ? 'Your unfinished workout was saved as incomplete. Ready to start a new session?'
                            : 'You have an unfinished workout from earlier today.',
                      ),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                    ),
                    SizedBox(height: tokens.spacingSmMd),
                    GgStatusChip(
                      label:
                          '${pending.dayName.isNotEmpty ? pending.dayName : pending.planName} · ${l10n.setsProgress(pending.completedSetCount, pending.totalSets)}',
                      tone: isRecovered
                          ? GgStatusTone.warning
                          : GgStatusTone.info,
                    ),
                    SizedBox(height: tokens.spacingLg),
                    if (isRecovered) ...[
                      GgButton(
                        key: const ValueKey('guided-recovery-start-fresh-button'),
                        label: l10n.text('Start new workout'),
                        minHeight: 56,
                        expand: true,
                        onPressed: controller.startFreshAfterRecovery,
                      ),
                      SizedBox(height: tokens.spacingSm),
                      GgButton(
                        label: l10n.text('Back'),
                        variant: GgButtonVariant.outlined,
                        minHeight: 56,
                        expand: true,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ] else ...[
                      GgButton(
                        label: l10n.text('Resume unfinished workout'),
                        minHeight: 56,
                        expand: true,
                        onPressed: controller.resumePending,
                      ),
                      SizedBox(height: tokens.spacingSm),
                      GgButton(
                        label: l10n.text('Start new workout'),
                        variant: GgButtonVariant.outlined,
                        minHeight: 56,
                        expand: true,
                        onPressed: _confirmDiscardAndStartNew,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );

      case GuidedWorkoutViewStatus.ready:
        final workout = view.workout!;
        return switch (workout.phase) {
          GuidedPhase.performing => GuidedSetView(
              workout: workout,
              showOptionBInputs: view.persistenceEnabled,
              draftReps: view.draftReps,
              draftWeightKg: view.draftWeightKg,
              onRepsChanged: controller.setDraftReps,
              onWeightChanged: controller.setDraftWeight,
            ),
          GuidedPhase.resting => GuidedRestView(
              workout: workout,
              remaining: GuidedWorkoutEngine.restRemaining(
                workout,
                clock().toUtc(),
              ),
            ),
          GuidedPhase.summary => GuidedSummaryView(
              workout: workout,
              persistenceEnabled: view.persistenceEnabled,
              syncSnapshot: view.syncSnapshot,
              onSaveWorkout: controller.saveAndFinish,
              onRetrySync: controller.retrySync,
              onDone: () async {
                await controller.finish();
                if (context.mounted) Navigator.of(context).pop();
              },
              onUndo: controller.undo,
              onOpenHistory: () =>
                  Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const WorkoutHistoryPage(),
                ),
              ),
            ),
        };
    }
  }
}
