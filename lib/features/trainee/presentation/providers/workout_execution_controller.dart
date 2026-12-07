import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

abstract interface class WorkoutLocalStore {
  Future<String> getOrCreateStartRequestId(String traineeId);
  Future<void> clearStartRequestId(String traineeId);
  Future<String> getOrCreateOperationRequestId(String traineeId, String key);
  Future<void> clearOperationRequestId(String traineeId, String key);
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId);
  Future<void> saveRestTimer(String sessionId, WorkoutRestTimerState? timer);
}

class HiveWorkoutLocalStore implements WorkoutLocalStore {
  HiveWorkoutLocalStore(this._box);

  final Box<String> _box;
  static const _prefix = 'workout_';
  static const _uuid = Uuid();

  String _requestKey(String traineeId) => '${_prefix}start_request_$traineeId';
  String _timerKey(String sessionId) => '${_prefix}rest_timer_$sessionId';

  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async {
    final key = _requestKey(traineeId);
    final existing = _box.get(key);
    if (existing != null && existing.isNotEmpty) return existing;
    final requestId = _uuid.v4();
    await _box.put(key, requestId);
    return requestId;
  }

  @override
  Future<void> clearStartRequestId(String traineeId) async =>
      _box.delete(_requestKey(traineeId));

  @override
  Future<String> getOrCreateOperationRequestId(
    String traineeId,
    String operationKey,
  ) async {
    final key = '${_prefix}operation_${traineeId}_$operationKey';
    final existing = _box.get(key);
    if (existing != null && existing.isNotEmpty) return existing;
    final requestId = _uuid.v4();
    await _box.put(key, requestId);
    return requestId;
  }

  @override
  Future<void> clearOperationRequestId(
    String traineeId,
    String operationKey,
  ) async =>
      _box.delete('${_prefix}operation_${traineeId}_$operationKey');

  @override
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async {
    final encoded = _box.get(_timerKey(sessionId));
    if (encoded == null) return null;
    try {
      return WorkoutRestTimerState.decode(encoded);
    } on FormatException {
      await _box.delete(_timerKey(sessionId));
      return null;
    } on TypeError {
      await _box.delete(_timerKey(sessionId));
      return null;
    }
  }

  @override
  Future<void> saveRestTimer(
    String sessionId,
    WorkoutRestTimerState? timer,
  ) async {
    if (timer == null || timer.remaining == Duration.zero) {
      await _box.delete(_timerKey(sessionId));
    } else {
      await _box.put(_timerKey(sessionId), timer.encode());
    }
  }
}

enum WorkoutExecutionPhase {
  ready,
  loading,
  active,
  awaitingDecision,
  terminal
}

class WorkoutExecutionState {
  const WorkoutExecutionState({
    this.phase = WorkoutExecutionPhase.ready,
    this.activeSession,
    this.lastSession,
    this.busy = false,
    this.error,
    this.timer = const WorkoutRestTimerState(),
    this.history = const [],
  });

  final WorkoutExecutionPhase phase;
  final WorkoutSession? activeSession;
  final WorkoutSession? lastSession;
  final bool busy;
  final Object? error;
  final WorkoutRestTimerState timer;
  final List<WorkoutSession> history;

  bool get isBackendBlocked => error is WorkoutBackendUnavailable;

  WorkoutExecutionState copyWith({
    WorkoutExecutionPhase? phase,
    WorkoutSession? activeSession,
    bool clearActiveSession = false,
    WorkoutSession? lastSession,
    bool clearLastSession = false,
    bool? busy,
    Object? error,
    bool clearError = false,
    WorkoutRestTimerState? timer,
    List<WorkoutSession>? history,
  }) =>
      WorkoutExecutionState(
        phase: phase ?? this.phase,
        activeSession:
            clearActiveSession ? null : activeSession ?? this.activeSession,
        lastSession: clearLastSession ? null : lastSession ?? this.lastSession,
        busy: busy ?? this.busy,
        error: clearError ? null : error ?? this.error,
        timer: timer ?? this.timer,
        history: history ?? this.history,
      );
}

class WorkoutExecutionController extends StateNotifier<WorkoutExecutionState> {
  WorkoutExecutionController({
    required WorkoutSessionRepository repository,
    required WorkoutLocalStore localStore,
    required String? traineeId,
  })  : _repository = repository,
        _localStore = localStore,
        _traineeId = traineeId,
        super(const WorkoutExecutionState());

  final WorkoutSessionRepository _repository;
  final WorkoutLocalStore _localStore;
  final String? _traineeId;
  bool _operationInFlight = false;
  Future<void> Function()? _retryAction;
  bool get canRetryLastOperation => _retryAction != null;

  Future<void> retryLastOperation() async {
    final retry = _retryAction;
    if (retry != null && !_operationInFlight) await retry();
  }

  Future<void> checkForActiveSession() async {
    if (_operationInFlight) return;
    _operationInFlight = true;
    state = state.copyWith(
      phase: WorkoutExecutionPhase.loading,
      busy: true,
      clearError: true,
    );
    try {
      final session = await _repository.findActiveSession();
      if (session == null) {
        state = state.copyWith(
          phase: WorkoutExecutionPhase.ready,
          clearActiveSession: true,
          timer: const WorkoutRestTimerState(),
        );
      } else if (session.status == WorkoutSessionStatus.inProgress) {
        state = state.copyWith(
          phase: WorkoutExecutionPhase.awaitingDecision,
          activeSession: session,
        );
        await restoreTimer(session.id);
      } else {
        state = state.copyWith(
          phase: WorkoutExecutionPhase.terminal,
          lastSession: session,
          clearActiveSession: true,
        );
      }
    } catch (error) {
      state = state.copyWith(
        phase: WorkoutExecutionPhase.ready,
        error: error,
      );
    } finally {
      _operationInFlight = false;
      state = state.copyWith(busy: false);
    }
  }

  Future<void> start(WorkoutPlanSelection selection) async {
    if (_operationInFlight) return;
    _retryAction = () => start(selection);
    final invalid = WorkoutStartValidation.validatePlan(selection);
    if (invalid != null) {
      state = state.copyWith(error: StateError(invalid));
      return;
    }
    _operationInFlight = true;
    state = state.copyWith(busy: true, clearError: true);
    try {
      // An active-session read is mandatory before start. If the backend does
      // not support it, do not risk creating a duplicate session.
      final existing = await _repository.findActiveSession();
      if (existing != null) {
        state = state.copyWith(
          phase: WorkoutExecutionPhase.awaitingDecision,
          activeSession: existing,
        );
        await restoreTimer(existing.id);
        return;
      }
      final traineeId = _traineeId;
      if (traineeId == null || traineeId.isEmpty) {
        throw StateError('A signed-in trainee is required.');
      }
      final requestId = await _localStore.getOrCreateStartRequestId(traineeId);
      final result = await _repository.startSession(
        requestId: requestId,
        plan: selection,
      );
      if (result.session.status != WorkoutSessionStatus.inProgress) {
        throw StateError('The server returned a non-active workout session.');
      }
      if (result.outcome == WorkoutStartOutcome.activeSessionExists) {
        state = state.copyWith(
          phase: WorkoutExecutionPhase.awaitingDecision,
          activeSession: result.session,
        );
        await restoreTimer(result.session.id);
      } else {
        await _localStore.clearStartRequestId(traineeId);
        _retryAction = null;
        state = state.copyWith(
          phase: WorkoutExecutionPhase.active,
          activeSession: result.session,
          timer: const WorkoutRestTimerState(),
        );
      }
    } catch (error) {
      // Keep the persisted request ID after failure so retry uses the same ID.
      state = state.copyWith(error: error);
    } finally {
      _operationInFlight = false;
      state = state.copyWith(busy: false);
    }
  }

  Future<void> resumeActiveSession() async {
    final session = state.activeSession;
    if (_operationInFlight || session == null) return;
    if (session.status != WorkoutSessionStatus.inProgress) return;
    state = state.copyWith(
      phase: WorkoutExecutionPhase.active,
      clearError: true,
    );
    await restoreTimer(session.id);
  }

  Future<void> recordSet({
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  }) async {
    if (_operationInFlight) return;
    if (!set.isValid || (set.completed && set.actualRepetitions == null)) {
      state = state.copyWith(error: StateError('invalidSet'));
      return;
    }
    final session = _editableSession();
    if (session == null) return;
    WorkoutSessionExercise? prescribedExercise;
    for (final entry in session.exercises) {
      if (entry.id == exerciseSnapshotId) {
        prescribedExercise = entry;
        break;
      }
    }
    if (prescribedExercise == null ||
        prescribedExercise.status != null ||
        set.setNumber > prescribedExercise.prescription.sets ||
        set.targetRepetitions != prescribedExercise.prescription.repetitions) {
      state = state.copyWith(error: StateError('invalidSet'));
      return;
    }
    final operationKey =
        'set_${session.id}_${exerciseSnapshotId}_${set.setNumber}';
    final saved = await _performSessionMutation(() async {
      final requestId = await _requestId(operationKey);
      _retryAction = () => recordSet(
            exerciseSnapshotId: exerciseSnapshotId,
            set: set,
          );
      final updated = await _repository.saveSet(
        requestId: requestId,
        sessionId: session.id,
        exerciseSnapshotId: exerciseSnapshotId,
        set: set,
      );
      await _clearRequestId(operationKey);
      _retryAction = null;
      return updated;
    });
    if (!saved) return;
    if (state.activeSession != null && set.completed) {
      WorkoutSessionExercise? exercise;
      for (final entry in session.exercises) {
        if (entry.id == exerciseSnapshotId) {
          exercise = entry;
          break;
        }
      }
      if (exercise != null) {
        final rest = set.setNumber >= exercise.prescription.sets
            ? const Duration(minutes: 5)
            : const Duration(minutes: 2);
        await startRestTimer(rest);
      }
    }
  }

  Future<void> setExerciseStatus({
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async {
    final validation =
        WorkoutStartValidation.validateExerciseStatus(status, reason);
    if (validation != null) {
      state = state.copyWith(error: StateError(validation));
      return;
    }
    final session = _editableSession();
    if (_operationInFlight || session == null) return;
    WorkoutSessionExercise? selectedExercise;
    for (final entry in session.exercises) {
      if (entry.id == exerciseSnapshotId) {
        selectedExercise = entry;
        break;
      }
    }
    if (selectedExercise == null || selectedExercise.status != null) {
      return;
    }
    if (status == WorkoutExerciseStatus.completed &&
        (selectedExercise.sets.length < selectedExercise.prescription.sets ||
            selectedExercise.sets.take(selectedExercise.prescription.sets).any(
                (set) => !set.completed || set.actualRepetitions == null))) {
      state = state.copyWith(error: StateError('completeSetsFirst'));
      return;
    }
    final operationKey =
        'exercise_${session.id}_${exerciseSnapshotId}_${status.name}';
    final trimmedReason = status == WorkoutExerciseStatus.incomplete
        ? reason!.trim()
        : reason?.trim().isEmpty == true
            ? null
            : reason?.trim();
    await _performSessionMutation(() async {
      final requestId = await _requestId(operationKey);
      _retryAction = () => setExerciseStatus(
            exerciseSnapshotId: exerciseSnapshotId,
            status: status,
            reason: trimmedReason,
          );
      final updated = await _repository.setExerciseStatus(
        requestId: requestId,
        sessionId: session.id,
        exerciseSnapshotId: exerciseSnapshotId,
        status: status,
        reason: trimmedReason,
      );
      await _clearRequestId(operationKey);
      _retryAction = null;
      return updated;
    });
  }

  Future<bool> _performSessionMutation(
    Future<WorkoutSession> Function() operation,
  ) async {
    if (_operationInFlight) return false;
    _operationInFlight = true;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final updated = await operation();
      if (updated.status != WorkoutSessionStatus.inProgress) {
        throw StateError('The workout session is no longer editable.');
      }
      state = state.copyWith(
        activeSession: updated,
        phase: WorkoutExecutionPhase.active,
      );
      return true;
    } catch (error) {
      state = state.copyWith(error: error);
      return false;
    } finally {
      _operationInFlight = false;
      state = state.copyWith(busy: false);
    }
  }

  WorkoutSession? _editableSession() {
    final session = state.activeSession;
    if (state.phase != WorkoutExecutionPhase.active ||
        session?.status != WorkoutSessionStatus.inProgress) {
      return null;
    }
    return session;
  }

  Future<void> complete() => _finish(abandon: false);

  Future<void> abandon() => _finish(abandon: true);

  Future<void> _finish({required bool abandon}) async {
    if (_operationInFlight) return;
    final session = state.activeSession;
    final phaseAllowsTransition = state.phase == WorkoutExecutionPhase.active ||
        (abandon && state.phase == WorkoutExecutionPhase.awaitingDecision);
    if (session == null ||
        !phaseAllowsTransition ||
        session.status != WorkoutSessionStatus.inProgress) {
      return;
    }
    if (!abandon &&
        session.exercises.any((exercise) => exercise.status == null)) {
      state = state.copyWith(error: StateError('finishEachExercise'));
      return;
    }
    final operationKey = '${abandon ? 'abandon' : 'complete'}_${session.id}';
    _operationInFlight = true;
    state = state.copyWith(busy: true, clearError: true);
    try {
      final requestId = await _requestId(operationKey);
      _retryAction = () => _finish(abandon: abandon);
      final ended = abandon
          ? await _repository.abandonSession(
              requestId: requestId,
              sessionId: session.id,
            )
          : await _repository.completeSession(
              requestId: requestId,
              sessionId: session.id,
            );
      final expected = abandon
          ? WorkoutSessionStatus.abandoned
          : WorkoutSessionStatus.completed;
      if (ended.status != expected) {
        throw StateError('The server did not confirm the terminal status.');
      }
      await _localStore.saveRestTimer(session.id, null);
      await _clearRequestId(operationKey);
      _retryAction = null;
      if (_traineeId != null) {
        await _localStore.clearStartRequestId(_traineeId);
      }
      state = state.copyWith(
        phase: WorkoutExecutionPhase.terminal,
        lastSession: ended,
        clearActiveSession: true,
        timer: const WorkoutRestTimerState(),
      );
    } catch (error) {
      state = state.copyWith(error: error);
    } finally {
      _operationInFlight = false;
      state = state.copyWith(busy: false);
    }
  }

  Future<String> _requestId(String operationKey) {
    final traineeId = _traineeId;
    if (traineeId == null || traineeId.isEmpty) {
      throw StateError('A signed-in trainee is required.');
    }
    return _localStore.getOrCreateOperationRequestId(traineeId, operationKey);
  }

  Future<void> _clearRequestId(String operationKey) async {
    final traineeId = _traineeId;
    if (traineeId != null && traineeId.isNotEmpty) {
      await _localStore.clearOperationRequestId(traineeId, operationKey);
    }
  }

  Future<void> loadHistory() async {
    if (_operationInFlight) return;
    _operationInFlight = true;
    state = state.copyWith(busy: true, clearError: true);
    try {
      state = state.copyWith(history: await _repository.sessionHistory());
    } catch (error) {
      state = state.copyWith(error: error);
    } finally {
      _operationInFlight = false;
      state = state.copyWith(busy: false);
    }
  }

  Future<void> restoreTimer(String sessionId) async {
    final saved = await _localStore.loadRestTimer(sessionId);
    final timer = saved != null && saved.remaining > Duration.zero
        ? saved
        : const WorkoutRestTimerState();
    if (saved != null && timer.remaining == Duration.zero) {
      await _localStore.saveRestTimer(sessionId, null);
    }
    state = state.copyWith(timer: timer);
  }

  Future<void> startRestTimer(Duration duration) async {
    final session = state.activeSession;
    if (session == null || duration <= Duration.zero) return;
    final timer = WorkoutRestTimerState(
      deadlineUtc: DateTime.now().toUtc().add(duration),
    );
    await _localStore.saveRestTimer(session.id, timer);
    state = state.copyWith(timer: timer);
  }

  Future<void> pauseRestTimer() async {
    final session = state.activeSession;
    final timer = state.timer;
    if (session == null || !timer.isRunning) return;
    final paused = WorkoutRestTimerState(
      pausedMilliseconds: timer.remaining.inMilliseconds,
    );
    await _localStore.saveRestTimer(session.id, paused);
    state = state.copyWith(timer: paused);
  }

  Future<void> resumeRestTimer() async {
    final session = state.activeSession;
    final timer = state.timer;
    if (session == null || !timer.isPaused) return;
    final resumed = WorkoutRestTimerState(
      deadlineUtc: DateTime.now()
          .toUtc()
          .add(Duration(milliseconds: timer.remaining.inMilliseconds)),
    );
    await _localStore.saveRestTimer(session.id, resumed);
    state = state.copyWith(timer: resumed);
  }

  Future<void> skipRestTimer() async {
    final session = state.activeSession;
    if (session == null) return;
    await _localStore.saveRestTimer(session.id, null);
    state = state.copyWith(timer: const WorkoutRestTimerState());
  }
}

final workoutLocalStoreProvider = Provider<WorkoutLocalStore>(
  (ref) => HiveWorkoutLocalStore(Hive.box<String>(AppConstants.authBox)),
);

final workoutExecutionControllerProvider = StateNotifierProvider.autoDispose<
    WorkoutExecutionController, WorkoutExecutionState>((ref) {
  final userId = ref.watch(
    authNotifierProvider.select((authState) => authState.user?.id),
  );
  return WorkoutExecutionController(
    repository: ref.watch(workoutSessionRepositoryProvider),
    localStore: ref.watch(workoutLocalStoreProvider),
    traineeId: userId,
  );
});
