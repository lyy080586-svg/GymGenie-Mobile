import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/data/workout_sync_outbox.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';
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
    this.persistenceEnabled = false,
    this.draftReps,
    this.draftWeightKg,
    this.syncSnapshot = const WorkoutSyncSnapshot(),
  });

  final GuidedWorkoutViewStatus status;
  final GuidedWorkoutState? workout;
  final GuidedWorkoutState? pendingResume;
  final Object? error;
  final GuidedWorkoutSaveOutcome? saveOutcome;
  final bool persistenceEnabled;
  final int? draftReps;
  final double? draftWeightKg;
  final WorkoutSyncSnapshot syncSnapshot;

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
    bool? persistenceEnabled,
    int? draftReps,
    bool clearDraftReps = false,
    double? draftWeightKg,
    bool clearDraftWeight = false,
    WorkoutSyncSnapshot? syncSnapshot,
  }) {
    return GuidedWorkoutViewState(
      status: status ?? this.status,
      workout: clearWorkout ? null : (workout ?? this.workout),
      pendingResume:
          clearPendingResume ? null : (pendingResume ?? this.pendingResume),
      error: clearError ? null : (error ?? this.error),
      saveOutcome:
          clearSaveOutcome ? null : (saveOutcome ?? this.saveOutcome),
      persistenceEnabled: persistenceEnabled ?? this.persistenceEnabled,
      draftReps: clearDraftReps ? null : (draftReps ?? this.draftReps),
      draftWeightKg:
          clearDraftWeight ? null : (draftWeightKg ?? this.draftWeightKg),
      syncSnapshot: syncSnapshot ?? this.syncSnapshot,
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

/// Coordinates the guided workout state machine, same-day Hive resume,
/// deadline reconciliation, foreground haptic feedback, Option B per-set
/// defaults/edits, and (when enabled) durable offline-first RPC persistence.
class GuidedWorkoutController extends StateNotifier<GuidedWorkoutViewState> {
  GuidedWorkoutController({
    required GuidedWorkoutLocalStore store,
    required GuidedWorkoutResultSink sink,
    required DateTime Function() clock,
    required Future<void> Function() onRestEnded,
    required String? traineeId,
    required WorkoutPlanSelection selection,
    bool persistenceEnabled = false,
    WorkoutSyncService? syncService,
    String Function()? uuidGenerator,
  })  : _store = store,
        _sink = sink,
        _clock = clock,
        _onRestEnded = onRestEnded,
        _traineeId = traineeId,
        _selection = selection,
        _persistenceEnabled = persistenceEnabled && syncService != null,
        _syncService = syncService,
        _uuid = uuidGenerator ?? const Uuid().v4,
        super(
          GuidedWorkoutViewState(
            persistenceEnabled: persistenceEnabled && syncService != null,
          ),
        ) {
    initialized = init();
  }

  final GuidedWorkoutLocalStore _store;
  final GuidedWorkoutResultSink _sink;
  final DateTime Function() _clock;
  final Future<void> Function() _onRestEnded;
  final String? _traineeId;
  final WorkoutPlanSelection _selection;
  final bool _persistenceEnabled;
  final WorkoutSyncService? _syncService;
  final String Function() _uuid;

  late final Future<void> initialized;
  bool _busy = false;
  Map<String, double> _lastWeights = {};

  ({int? reps, double? weightKg}) _draftsFor(GuidedWorkoutState workout) {
    if (workout.currentExercise < 0 ||
        workout.currentExercise >= workout.exercises.length) {
      return (reps: null, weightKg: null);
    }
    final ex = workout.exercises[workout.currentExercise];
    return (
      reps: ex.targetReps,
      weightKg: _lastWeights[ex.exerciseId],
    );
  }

  Future<void> init() async {
    if (_busy) return;
    _busy = true;
    try {
      final traineeId = _traineeId;
      if (traineeId == null || traineeId.isEmpty) {
        if (!mounted) return;
        state = GuidedWorkoutViewState(
          status: GuidedWorkoutViewStatus.error,
          error: 'Sign in as a trainee.',
          persistenceEnabled: _persistenceEnabled,
        );
        return;
      }

      if (_persistenceEnabled && _syncService != null) {
        _lastWeights = Map<String, double>.from(
          await _syncService.loadLastWeights(traineeId),
        );
      }

      final nowLocal = _clock();
      final nowUtc = nowLocal.toUtc();
      final saved = await _store.load(traineeId);

      if (saved != null) {
        final isUnfinished = _persistenceEnabled
            ? (saved.phase != GuidedPhase.summary || !saved.isFinalized)
            : saved.phase != GuidedPhase.summary;
        if (!GuidedWorkoutEngine.isSameLocalDay(saved, nowLocal)) {
          await _store.clear(traineeId);
        } else if (isUnfinished) {
          final sameDayPlan = saved.planId == _selection.planId.trim() &&
              saved.dayId == _selection.dayId.trim();
          if (sameDayPlan) {
            final reconciled = GuidedWorkoutEngine.reconcile(saved, nowUtc);
            await _store.save(traineeId, reconciled.state);
            final drafts = _draftsFor(reconciled.state);
            final snap = await _readSnapshot(
              traineeId,
              sessionId: reconciled.state.sessionId,
            );
            if (!mounted) return;
            state = GuidedWorkoutViewState(
              status: GuidedWorkoutViewStatus.ready,
              workout: reconciled.state,
              persistenceEnabled: _persistenceEnabled,
              draftReps: drafts.reps,
              draftWeightKg: drafts.weightKg,
              syncSnapshot: snap,
            );
            _triggerBackgroundFlush(
              traineeId,
              sessionId: reconciled.state.sessionId,
            );
            return;
          } else {
            final snap = await _readSnapshot(traineeId);
            if (!mounted) return;
            state = GuidedWorkoutViewState(
              status: GuidedWorkoutViewStatus.resumePrompt,
              pendingResume: saved,
              persistenceEnabled: _persistenceEnabled,
              syncSnapshot: snap,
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
        persistenceEnabled: _persistenceEnabled,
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
    final sessionId = _persistenceEnabled ? _uuid() : null;
    final started = GuidedWorkoutEngine.start(
      _selection,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
      sessionId: sessionId,
    );
    if (started == null) {
      if (!mounted) return;
      state = GuidedWorkoutViewState(
        status: GuidedWorkoutViewStatus.empty,
        persistenceEnabled: _persistenceEnabled,
      );
      return;
    }

    await _store.save(traineeId, started);

    if (_persistenceEnabled && _syncService != null && sessionId != null) {
      await _syncService.enqueue(
        WorkoutOutboxEntry(
          requestId: _uuid(),
          traineeId: traineeId,
          sessionId: sessionId,
          operation: WorkoutOutboxOperation.startSession,
          payload: {
            'workoutPlanId': started.planId,
            'workoutDayId': started.dayId,
            'startedAtUtc': started.startedAtUtc.toUtc().toIso8601String(),
            'abandonStale': true,
          },
          createdAtUtc: nowUtc.toUtc(),
        ),
      );
    }

    final drafts = _draftsFor(started);
    final snap = await _readSnapshot(traineeId, sessionId: sessionId);
    if (!mounted) return;
    state = GuidedWorkoutViewState(
      status: GuidedWorkoutViewStatus.ready,
      workout: started,
      persistenceEnabled: _persistenceEnabled,
      draftReps: drafts.reps,
      draftWeightKg: drafts.weightKg,
      syncSnapshot: snap,
    );
    _triggerBackgroundFlush(traineeId, sessionId: sessionId);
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
      final drafts = _draftsFor(reconciled.state);
      final snap = await _readSnapshot(
        traineeId,
        sessionId: reconciled.state.sessionId,
      );
      if (!mounted) return;
      state = GuidedWorkoutViewState(
        status: GuidedWorkoutViewStatus.ready,
        workout: reconciled.state,
        persistenceEnabled: _persistenceEnabled,
        draftReps: drafts.reps,
        draftWeightKg: drafts.weightKg,
        syncSnapshot: snap,
      );
      _triggerBackgroundFlush(traineeId, sessionId: reconciled.state.sessionId);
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
      final nowLocal = _clock();
      final nowUtc = nowLocal.toUtc();
      final pending = state.pendingResume;
      if (_persistenceEnabled &&
          _syncService != null &&
          pending != null &&
          pending.sessionId != null &&
          !pending.isFinalized) {
        await _syncService.enqueue(
          WorkoutOutboxEntry(
            requestId: _uuid(),
            traineeId: traineeId,
            sessionId: pending.sessionId!,
            operation: WorkoutOutboxOperation.finishSession,
            payload: {
              'finalStatus': 'abandoned',
              'endedAtUtc': nowUtc.toIso8601String(),
            },
            createdAtUtc: nowUtc,
          ),
        );
      }

      await _store.clear(traineeId);
      await _startFresh(
        traineeId,
        nowUtc: nowUtc,
        nowLocal: nowLocal,
      );
    } finally {
      _busy = false;
    }
  }

  /// Updates the Option B actual-reps draft for the active set.
  void setDraftReps(int? reps) {
    final clamped = reps?.clamp(0, 500);
    state = state.copyWith(
      draftReps: clamped,
      clearDraftReps: clamped == null,
    );
  }

  /// Updates the Option B weight-in-kg draft for the active set.
  void setDraftWeight(double? weightKg) {
    final clamped = weightKg == null
        ? null
        : double.parse(weightKg.clamp(0.0, 1500.0).toStringAsFixed(2));
    state = state.copyWith(
      draftWeightKg: clamped,
      clearDraftWeight: clamped == null,
    );
  }

  Future<void> completeSet() async {
    if (_busy) return;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null || current == null) return;
    if (current.phase != GuidedPhase.performing || current.isFinalized) return;

    _busy = true;
    try {
      final nowUtc = _clock().toUtc();
      final exIdx = current.currentExercise;
      final exercise = current.exercises[exIdx];
      final actualReps = _persistenceEnabled
          ? (state.draftReps ?? exercise.targetReps)
          : exercise.targetReps;
      final weightKg = _persistenceEnabled ? state.draftWeightKg : null;
      final setLogId = _persistenceEnabled ? _uuid() : null;

      final next = GuidedWorkoutEngine.completeSet(
        current,
        nowUtc,
        actualReps: actualReps,
        weightKg: weightKg,
        setLogId: setLogId,
      );
      if (identical(next, current)) return;

      await _store.save(traineeId, next);

      GuidedWorkoutSaveOutcome? outcome = state.saveOutcome;
      if (_persistenceEnabled && _syncService != null && next.sessionId != null) {
        final completedRef = next.log.last;
        if (weightKg != null && exercise.exerciseId.trim().isNotEmpty) {
          _lastWeights[exercise.exerciseId] = weightKg;
          await _syncService.saveLastWeight(
            traineeId,
            exercise.exerciseId,
            weightKg,
          );
        }
        await _syncService.enqueue(
          WorkoutOutboxEntry(
            requestId: _uuid(),
            traineeId: traineeId,
            sessionId: next.sessionId!,
            operation: WorkoutOutboxOperation.logSet,
            payload: {
              'setLogId': setLogId!,
              'setNumber': completedRef.setNumber,
              'isCompleted': true,
              'sortOrder': completedRef.exerciseIndex,
              'actualRepetitions': completedRef.actualReps,
              'weightKg': completedRef.weightKg,
            },
            createdAtUtc: nowUtc,
          ),
        );
      } else if (next.phase == GuidedPhase.summary &&
          current.phase != GuidedPhase.summary) {
        outcome = await _sink.submit(next);
      } else if (next.phase != GuidedPhase.summary) {
        outcome = null;
      }

      final nextDrafts = _draftsFor(next);
      final snap = await _readSnapshot(traineeId, sessionId: next.sessionId);
      if (!mounted) return;
      state = state.copyWith(
        status: GuidedWorkoutViewStatus.ready,
        workout: next,
        saveOutcome: outcome,
        clearSaveOutcome: outcome == null,
        draftReps: nextDrafts.reps,
        clearDraftReps: nextDrafts.reps == null,
        draftWeightKg: nextDrafts.weightKg,
        clearDraftWeight: nextDrafts.weightKg == null,
        syncSnapshot: snap,
      );
      _triggerBackgroundFlush(traineeId, sessionId: next.sessionId);
    } finally {
      _busy = false;
    }
  }

  Future<void> skipRest() => _applyTransition(
        (workout, _) => GuidedWorkoutEngine.endRest(workout),
      );

  Future<void> adjustRest(int deltaSeconds) => _applyTransition(
        (workout, nowUtc) =>
            GuidedWorkoutEngine.adjustRest(workout, nowUtc, deltaSeconds),
      );

  Future<void> undo() async {
    if (_busy) return;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null || current == null) return;
    if (!current.canUndo) return;

    _busy = true;
    try {
      final undone = current.log.last;
      final nowUtc = _clock().toUtc();
      final next = GuidedWorkoutEngine.undoLastSet(current);
      if (identical(next, current)) return;

      await _store.save(traineeId, next);

      if (_persistenceEnabled &&
          _syncService != null &&
          current.sessionId != null) {
        await _syncService.enqueue(
          WorkoutOutboxEntry(
            requestId: _uuid(),
            traineeId: traineeId,
            sessionId: current.sessionId!,
            operation: WorkoutOutboxOperation.logSet,
            payload: {
              'setLogId': undone.setLogId ?? _uuid(),
              'setNumber': undone.setNumber,
              'isCompleted': false,
              'sortOrder': undone.exerciseIndex,
              'actualRepetitions': null,
              'weightKg': null,
            },
            createdAtUtc: nowUtc,
          ),
        );
      }

      final undoneExercise = next.exercises[undone.exerciseIndex];
      final restoredReps = undone.actualReps ?? undoneExercise.targetReps;
      final restoredWeight =
          undone.weightKg ?? _lastWeights[undoneExercise.exerciseId];
      final snap = await _readSnapshot(traineeId, sessionId: next.sessionId);

      if (!mounted) return;
      state = state.copyWith(
        status: GuidedWorkoutViewStatus.ready,
        workout: next,
        clearSaveOutcome: true,
        draftReps: restoredReps,
        clearDraftReps: restoredReps == null,
        draftWeightKg: restoredWeight,
        clearDraftWeight: restoredWeight == null,
        syncSnapshot: snap,
      );
      _triggerBackgroundFlush(traineeId, sessionId: next.sessionId);
    } finally {
      _busy = false;
    }
  }

  Future<void> jumpTo(int index) => _applyTransition(
        (workout, _) => GuidedWorkoutEngine.jumpTo(workout, index),
      );

  /// Finalizes the pre-save summary (locking out Undo) and flushes the
  /// `finish_workout_session` RPC via the offline outbox.
  Future<void> saveAndFinish() async {
    if (_busy) return;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null || current == null || current.isFinalized) return;

    _busy = true;
    try {
      final nowUtc = _clock().toUtc();
      final finalized = GuidedWorkoutEngine.finalize(current, nowUtc);
      await _store.save(traineeId, finalized);

      WorkoutSyncSnapshot snap = state.syncSnapshot;
      if (_persistenceEnabled &&
          _syncService != null &&
          finalized.sessionId != null) {
        await _syncService.enqueue(
          WorkoutOutboxEntry(
            requestId: _uuid(),
            traineeId: traineeId,
            sessionId: finalized.sessionId!,
            operation: WorkoutOutboxOperation.finishSession,
            payload: {
              'finalStatus': finalized.endedEarly ? 'abandoned' : 'completed',
              'endedAtUtc':
                  (finalized.endedAtUtc ?? nowUtc).toUtc().toIso8601String(),
            },
            createdAtUtc: nowUtc,
          ),
        );
        if (mounted) {
          state = state.copyWith(
            status: GuidedWorkoutViewStatus.ready,
            workout: finalized,
            syncSnapshot: WorkoutSyncSnapshot(
              pendingCount: snap.pendingCount + 1,
              failedCount: snap.failedCount,
              isSyncing: true,
              lastError: snap.lastError,
            ),
          );
        }
        snap = await _syncService.flush(
          traineeId,
          forceDue: true,
          sessionId: finalized.sessionId,
        );
      }

      if (!mounted) return;
      state = state.copyWith(
        status: GuidedWorkoutViewStatus.ready,
        workout: finalized,
        saveOutcome: _persistenceEnabled
            ? (snap.isSynced ? GuidedWorkoutSaveOutcome.saved : null)
            : state.saveOutcome,
        syncSnapshot: snap,
      );
    } finally {
      _busy = false;
    }
  }

  Future<void> endWorkout() async {
    if (_busy) return;
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null || current == null) return;
    if (current.phase == GuidedPhase.summary) return;

    _busy = true;
    try {
      final nowUtc = _clock().toUtc();
      final next = GuidedWorkoutEngine.endWorkout(
        current,
        nowUtc,
        finalize: _persistenceEnabled,
      );
      if (identical(next, current)) return;

      await _store.save(traineeId, next);

      GuidedWorkoutSaveOutcome? outcome = state.saveOutcome;
      WorkoutSyncSnapshot snap = state.syncSnapshot;
      if (_persistenceEnabled &&
          _syncService != null &&
          next.sessionId != null) {
        await _syncService.enqueue(
          WorkoutOutboxEntry(
            requestId: _uuid(),
            traineeId: traineeId,
            sessionId: next.sessionId!,
            operation: WorkoutOutboxOperation.finishSession,
            payload: {
              'finalStatus': next.endedEarly ? 'abandoned' : 'completed',
              'endedAtUtc':
                  (next.endedAtUtc ?? nowUtc).toUtc().toIso8601String(),
            },
            createdAtUtc: nowUtc,
          ),
        );
        if (mounted) {
          state = state.copyWith(
            status: GuidedWorkoutViewStatus.ready,
            workout: next,
            syncSnapshot: WorkoutSyncSnapshot(
              pendingCount: snap.pendingCount + 1,
              failedCount: snap.failedCount,
              isSyncing: true,
              lastError: snap.lastError,
            ),
          );
        }
        snap = await _syncService.flush(
          traineeId,
          forceDue: true,
          sessionId: next.sessionId,
        );
        outcome = snap.isSynced ? GuidedWorkoutSaveOutcome.saved : null;
      } else {
        outcome = await _sink.submit(next);
      }

      if (!mounted) return;
      state = state.copyWith(
        status: GuidedWorkoutViewStatus.ready,
        workout: next,
        saveOutcome: outcome,
        clearSaveOutcome: outcome == null,
        syncSnapshot: snap,
      );
    } finally {
      _busy = false;
    }
  }

  /// Manually retries permanently failed or backed-off outbox entries.
  Future<void> retrySync() async {
    final traineeId = _traineeId;
    if (!_persistenceEnabled || _syncService == null || traineeId == null) {
      return;
    }
    final sessionId = state.workout?.sessionId;
    if (mounted) {
      state = state.copyWith(
        syncSnapshot: WorkoutSyncSnapshot(
          pendingCount: state.syncSnapshot.pendingCount,
          failedCount: state.syncSnapshot.failedCount,
          isSyncing: true,
        ),
      );
    }
    final snap = await _syncService.retryFailed(
      traineeId,
      sessionId: sessionId,
    );
    if (!mounted) return;
    state = state.copyWith(
      syncSnapshot: snap,
      saveOutcome:
          snap.isSynced ? GuidedWorkoutSaveOutcome.saved : state.saveOutcome,
    );
  }

  /// Flushes any due outbox mutations and updates [GuidedWorkoutViewState.syncSnapshot].
  Future<WorkoutSyncSnapshot?> flushPendingSync({bool forceDue = false}) async {
    final traineeId = _traineeId;
    if (!_persistenceEnabled || _syncService == null || traineeId == null) {
      return null;
    }
    final sessionId = state.workout?.sessionId;
    final snap = await _syncService.flush(
      traineeId,
      forceDue: forceDue,
      sessionId: sessionId,
    );
    if (mounted) {
      state = state.copyWith(
        syncSnapshot: snap,
        saveOutcome: (state.workout?.isFinalized == true && snap.isSynced)
            ? GuidedWorkoutSaveOutcome.saved
            : state.saveOutcome,
      );
    }
    return snap;
  }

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
      if (!_persistenceEnabled) {
        if (next.phase == GuidedPhase.summary &&
            current.phase != GuidedPhase.summary) {
          outcome = await _sink.submit(next);
        } else if (next.phase != GuidedPhase.summary) {
          outcome = null;
        }
      }

      final shouldResetDrafts =
          next.currentExercise != current.currentExercise ||
              next.phase != current.phase;
      final drafts = shouldResetDrafts ? _draftsFor(next) : null;

      if (!mounted) return;
      state = state.copyWith(
        status: GuidedWorkoutViewStatus.ready,
        workout: next,
        saveOutcome: outcome,
        clearSaveOutcome: outcome == null,
        draftReps: drafts != null ? drafts.reps : state.draftReps,
        clearDraftReps: drafts != null && drafts.reps == null,
        draftWeightKg: drafts != null ? drafts.weightKg : state.draftWeightKg,
        clearDraftWeight: drafts != null && drafts.weightKg == null,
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
      final drafts = _draftsFor(result.state);
      if (mounted) {
        state = state.copyWith(
          workout: result.state,
          draftReps: drafts.reps,
          clearDraftReps: drafts.reps == null,
          draftWeightKg: drafts.weightKg,
          clearDraftWeight: drafts.weightKg == null,
        );
      }
      await _onRestEnded();
      return true;
    } finally {
      _busy = false;
    }
  }

  /// Reconciles the rest deadline after returning from background/lock screen
  /// without triggering foreground haptic feedback, and retries pending syncs.
  Future<void> onAppResumed() async {
    final traineeId = _traineeId;
    final current = state.workout;
    if (traineeId == null) return;

    if (!_busy && current != null) {
      final result = GuidedWorkoutEngine.reconcile(current, _clock().toUtc());
      if (result.advanced) {
        _busy = true;
        try {
          await _store.save(traineeId, result.state);
          final drafts = _draftsFor(result.state);
          if (mounted) {
            state = state.copyWith(
              workout: result.state,
              draftReps: drafts.reps,
              clearDraftReps: drafts.reps == null,
              draftWeightKg: drafts.weightKg,
              clearDraftWeight: drafts.weightKg == null,
            );
          }
        } finally {
          _busy = false;
        }
      }
    }

    if (_persistenceEnabled && _syncService != null) {
      unawaited(flushPendingSync());
    }
  }

  /// Clears the local workout snapshot when the trainee taps Done on summary.
  Future<void> finish() async {
    final traineeId = _traineeId;
    if (traineeId == null) return;
    await _store.clear(traineeId);
  }

  Future<WorkoutSyncSnapshot> _readSnapshot(
    String traineeId, {
    String? sessionId,
  }) async {
    if (!_persistenceEnabled || _syncService == null) {
      return const WorkoutSyncSnapshot();
    }
    return _syncService.snapshot(traineeId, sessionId: sessionId);
  }

  void _triggerBackgroundFlush(String traineeId, {String? sessionId}) {
    if (!_persistenceEnabled || _syncService == null) return;
    unawaited(
      _syncService
          .flush(traineeId, sessionId: sessionId)
          .then((snap) {
        if (!mounted) return;
        state = state.copyWith(syncSnapshot: snap);
      }),
    );
  }
}

final guidedWorkoutControllerProvider = StateNotifierProvider.autoDispose
    .family<GuidedWorkoutController, GuidedWorkoutViewState,
        GuidedWorkoutLaunchKey>((ref, key) {
  final userId = ref.watch(
    authNotifierProvider.select((authState) => authState.user?.id),
  );
  final persistenceEnabled = ref.watch(workoutPersistenceEnabledProvider);
  final syncService =
      persistenceEnabled ? ref.watch(workoutSyncServiceProvider) : null;
  return GuidedWorkoutController(
    store: ref.watch(guidedWorkoutLocalStoreProvider),
    sink: ref.watch(guidedWorkoutResultSinkProvider),
    clock: ref.watch(guidedWorkoutClockProvider),
    onRestEnded: ref.watch(restEndedFeedbackProvider),
    traineeId: userId,
    selection: key.selection,
    persistenceEnabled: persistenceEnabled,
    syncService: syncService,
  );
});
