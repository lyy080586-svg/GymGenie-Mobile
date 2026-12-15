import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

enum GuidedWorkoutViewStatus {
  loading,
  ready,
  empty,
  error,
  resumePrompt,
}

class GuidedWorkoutViewState {
  const GuidedWorkoutViewState({
    this.status = GuidedWorkoutViewStatus.loading,
    this.workout,
    this.pendingResume,
    this.error,
    this.saveOutcome,
  });

  final GuidedWorkoutViewStatus status;
  final GuidedWorkoutState? workout;
  final GuidedWorkoutState? pendingResume;
  final Object? error;
  final GuidedWorkoutSaveOutcome? saveOutcome;

  GuidedWorkoutViewState copyWith({
    GuidedWorkoutViewStatus? status,
    GuidedWorkoutState? workout,
    bool clearWorkout = false,
    GuidedWorkoutState? pendingResume,
    bool clearPendingResume = false,
    Object? error,
    bool clearError = false,
    GuidedWorkoutSaveOutcome? saveOutcome,
    bool clearSaveOutcome = false,
  }) {
    return GuidedWorkoutViewState(
      status: status ?? this.status,
      workout: clearWorkout ? null : (workout ?? this.workout),
      pendingResume:
          clearPendingResume ? null : (pendingResume ?? this.pendingResume),
      error: clearError ? null : (error ?? this.error),
      saveOutcome:
          clearSaveOutcome ? null : (saveOutcome ?? this.saveOutcome),
    );
  }
}

/// Stable family key for [guidedWorkoutControllerProvider], comparing equality
/// by `(planId, dayId)` while carrying the full [WorkoutPlanSelection].
class GuidedWorkoutLaunchKey {
  const GuidedWorkoutLaunchKey(this.selection);

  final WorkoutPlanSelection selection;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GuidedWorkoutLaunchKey &&
          other.selection.planId == selection.planId &&
          other.selection.dayId == selection.dayId;

  @override
  int get hashCode => Object.hash(selection.planId, selection.dayId);
}

/// Coordinates the local guided workout state machine, same-day Hive resume,
/// deadline reconciliation, foreground haptic feedback, and result sink.
class GuidedWorkoutController extends StateNotifier<GuidedWorkoutViewState> {
  GuidedWorkoutController({
    required GuidedWorkoutLocalStore store,
    required GuidedWorkoutResultSink sink,
    required DateTime Function() clock,
    required Future<void> Function() onRestEnded,
    required String? traineeId,
    required WorkoutPlanSelection selection,
  })  : _store = store,
        _sink = sink,
        _clock = clock,
        _onRestEnded = onRestEnded,
        _traineeId = traineeId,
        _selection = selection,
        super(const GuidedWorkoutViewState()) {
    initialized = init();
  }

  final GuidedWorkoutLocalStore _store;
  final GuidedWorkoutResultSink _sink;
  final DateTime Function() _clock;
  final Future<void> Function() _onRestEnded;
  final String? _traineeId;
  final WorkoutPlanSelection _selection;

  late final Future<void> initialized;
  bool _busy = false;

  Future<void> init() async {
    if (_busy) return;
    _busy = true;
    try {
      final traineeId = _traineeId;
      if (traineeId == null || traineeId.isEmpty) {
        if (!mounted) return;
        state = const GuidedWorkoutViewState(
          status: GuidedWorkoutViewStatus.error,
          error: 'Sign in as a trainee.',
        );
        return;
      }

      final nowLocal = _clock();
      final nowUtc = nowLocal.toUtc();
      final saved = await _store.load(traineeId);

      if (saved != null) {
        if (!GuidedWorkoutEngine.isSameLocalDay(saved, nowLocal)) {
          await _store.clear(traineeId);
        } else if (saved.phase != GuidedPhase.summary) {
          final sameDayPlan = saved.planId == _selection.planId.trim() &&
              saved.dayId == _selection.dayId.trim();
          if (sameDayPlan) {
            final reconciled = GuidedWorkoutEngine.reconcile(saved, nowUtc);
            await _store.save(traineeId, reconciled.state);
            if (!mounted) return;
            state = GuidedWorkoutViewState(
              status: GuidedWorkoutViewStatus.ready,
              workout: reconciled.state,
            );
            return;
          } else {
            if (!mounted) return;
            state = GuidedWorkoutViewState(
              status: GuidedWorkoutViewStatus.resumePrompt,
              pendingResume: saved,
            );
            return;
          }
        }
      }

      await _startFresh(traineeId, nowUtc: nowUtc, nowLocal: nowLocal);
    } catch (error) {
      if (!mounted) return;
      state = GuidedWorkoutViewState(
        status: GuidedWorkoutViewStatus.error,
        error: error,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> _startFresh(
    String traineeId, {
    required DateTime nowUtc,
    required DateTime nowLocal,
  }) async {
    final started = GuidedWorkoutEngine.start(
      _selection,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    );
    if (started == null) {
      if (!mounted) return;
      state = const GuidedWorkoutViewState(
        status: GuidedWorkoutViewStatus.empty,
      );
      return;
    }
    await _store.save(traineeId, started);
    if (!mounted) return;
    state = GuidedWorkoutViewState(
      status: GuidedWorkoutViewStatus.ready,
      workout: started,
    );
  }

  Future<void> resumePending() async {
    if (_busy) return;
    final traineeId = _traineeId;
    final pending = state.pendingResume;
    if (traineeId == null || pending == null) return;

    _busy = true;
    try {
      final nowUtc = _clock().toUtc();
      final reconciled = GuidedWorkoutEngine.reconcile(pending, nowUtc);
      await _store.save(traineeId, reconciled.state);
      if (!mounted) return;
      state = GuidedWorkoutViewState(
        status: GuidedWorkoutViewStatus.ready,
        workout: reconciled.state,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> discardPendingAndStartNew() async {
    if (_busy) return;
    final traineeId = _traineeId;
    if (traineeId == null) return;

    _busy = true;
    try {
      await _store.clear(traineeId);
      final nowLocal = _clock();
      await _startFresh(
        traineeId,
        nowUtc: nowLocal.toUtc(),
        nowLocal: nowLocal,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> completeSet() => _applyTransition(
        (workout, nowUtc) => GuidedWorkoutEngine.completeSet(workout, nowUtc),
      );

  Future<void> skipRest() => _applyTransition(
        (workout, _) => GuidedWorkoutEngine.endRest(workout),
      );

  Future<void> adjustRest(int deltaSeconds) => _applyTransition(
        (workout, nowUtc) =>
            GuidedWorkoutEngine.adjustRest(workout, nowUtc, deltaSeconds),
      );

  Future<void> undo() => _applyTransition(
        (workout, _) => GuidedWorkoutEngine.undoLastSet(workout),
      );

  Future<void> jumpTo(int index) => _applyTransition(
        (workout, _) => GuidedWorkoutEngine.jumpTo(workout, index),
      );

  Future<void> endWorkout() => _applyTransition(
        (workout, nowUtc) => GuidedWorkoutEngine.endWorkout(workout, nowUtc),
      );

  Future<void> _applyTransition(
    GuidedWorkoutState Function(GuidedWorkoutState current, DateTime nowUtc)
        transition,
  ) async {
    if (_busy) return;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null || current == null) return;

    _busy = true;
    try {
      final next = transition(current, _clock().toUtc());
      if (identical(next, current)) return;

      await _store.save(traineeId, next);
      GuidedWorkoutSaveOutcome? outcome = state.saveOutcome;
      if (next.phase == GuidedPhase.summary &&
          current.phase != GuidedPhase.summary) {
        outcome = await _sink.submit(next);
      } else if (next.phase != GuidedPhase.summary) {
        outcome = null;
      }

      if (!mounted) return;
      state = state.copyWith(
        status: GuidedWorkoutViewStatus.ready,
        workout: next,
        saveOutcome: outcome,
        clearSaveOutcome: outcome == null,
      );
    } finally {
      _busy = false;
    }
  }

  /// Called once per second while the guided page is active in the foreground.
  /// Returns `true` if the rest timer expired and advanced automatically.
  Future<bool> tick() async {
    if (_busy) return false;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null ||
        current == null ||
        current.phase != GuidedPhase.resting) {
      return false;
    }

    final result = GuidedWorkoutEngine.reconcile(current, _clock().toUtc());
    if (!result.advanced) return false;

    _busy = true;
    try {
      await _store.save(traineeId, result.state);
      if (mounted) {
        state = state.copyWith(workout: result.state);
      }
      await _onRestEnded();
      return true;
    } finally {
      _busy = false;
    }
  }

  /// Reconciles the rest deadline after returning from background/lock screen
  /// without triggering foreground haptic feedback.
  Future<void> onAppResumed() async {
    if (_busy) return;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null || current == null) return;

    final result = GuidedWorkoutEngine.reconcile(current, _clock().toUtc());
    if (!result.advanced) return;

    _busy = true;
    try {
      await _store.save(traineeId, result.state);
      if (mounted) {
        state = state.copyWith(workout: result.state);
      }
    } finally {
      _busy = false;
    }
  }

  /// Clears the local workout snapshot when the trainee taps Done on summary.
  Future<void> finish() async {
    final traineeId = _traineeId;
    if (traineeId == null) return;
    await _store.clear(traineeId);
  }
}

final guidedWorkoutControllerProvider = StateNotifierProvider.autoDispose
    .family<GuidedWorkoutController, GuidedWorkoutViewState,
        GuidedWorkoutLaunchKey>((ref, key) {
  final userId = ref.watch(
    authNotifierProvider.select((authState) => authState.user?.id),
  );
  return GuidedWorkoutController(
    store: ref.watch(guidedWorkoutLocalStoreProvider),
    sink: ref.watch(guidedWorkoutResultSinkProvider),
    clock: ref.watch(guidedWorkoutClockProvider),
    onRestEnded: ref.watch(restEndedFeedbackProvider),
    traineeId: userId,
    selection: key.selection,
  );
});
