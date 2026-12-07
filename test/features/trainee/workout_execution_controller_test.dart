import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';

void main() {
  late _FakeWorkoutRepository repository;
  late _MemoryWorkoutStore store;
  late WorkoutExecutionController controller;

  setUp(() {
    repository = _FakeWorkoutRepository();
    store = _MemoryWorkoutStore();
    controller = WorkoutExecutionController(
      repository: repository,
      localStore: store,
      traineeId: 'trainee-a',
    );
  });

  tearDown(() => controller.dispose());

  test('start validates a real plan selection before requesting a session',
      () async {
    await controller.start(const WorkoutPlanSelection(
      planId: '',
      planName: 'Plan',
      dayId: '',
      dayName: 'Day',
      dayOfWeek: 1,
      exercises: [],
    ));

    expect(repository.startCalls, 0);
    expect(controller.state.error, isA<StateError>());
  });

  test('incomplete requires a reason while skipped does not', () {
    expect(
      WorkoutStartValidation.validateExerciseStatus(
        WorkoutExerciseStatus.incomplete,
        '  ',
      ),
      'incompleteReasonRequired',
    );
    expect(
      WorkoutStartValidation.validateExerciseStatus(
        WorkoutExerciseStatus.skipped,
        null,
      ),
      isNull,
    );
  });

  test('set validation rejects negative values and invalid target reps', () {
    expect(
      const WorkoutSetPerformance(
        setNumber: 1,
        targetRepetitions: 10,
        actualRepetitions: -1,
      ).isValid,
      isFalse,
    );
    expect(
      const WorkoutSetPerformance(
        setNumber: 0,
        targetRepetitions: 10,
      ).isValid,
      isFalse,
    );
  });

  test('existing active session is presented instead of creating a duplicate',
      () async {
    repository.active = _session();

    await controller.start(_selection());

    expect(controller.state.phase, WorkoutExecutionPhase.awaitingDecision);
    expect(controller.state.activeSession?.id, 'session-existing');
    expect(repository.startCalls, 0);
  });

  test('explicit abandon works directly from the active-session prompt',
      () async {
    repository.active = _session();
    await controller.checkForActiveSession();

    await controller.abandon();

    expect(repository.abandonCalls, 1);
    expect(controller.state.phase, WorkoutExecutionPhase.terminal);
    expect(
        controller.state.lastSession?.status, WorkoutSessionStatus.abandoned);
  });

  test('exercise cannot be completed before prescribed sets are recorded',
      () async {
    repository.active = _session();
    await controller.checkForActiveSession();
    await controller.resumeActiveSession();

    await controller.setExerciseStatus(
      exerciseSnapshotId: 'snapshot-1',
      status: WorkoutExerciseStatus.completed,
    );

    expect(controller.state.error, isA<StateError>());
    expect((controller.state.error as StateError).message, 'completeSetsFirst');
    expect(repository.active!.exercises.single.status, isNull);
  });

  test('duplicate start taps are guarded while the first request is pending',
      () async {
    repository.startGate = Completer<WorkoutStartResult>();

    final first = controller.start(_selection());
    await Future<void>.delayed(Duration.zero);
    final second = controller.start(_selection());
    expect(repository.startCalls, 1);

    repository.startGate!.complete(WorkoutStartResult(
      outcome: WorkoutStartOutcome.created,
      session: _session(),
    ));
    await Future.wait([first, second]);

    expect(repository.startCalls, 1);
    expect(controller.state.phase, WorkoutExecutionPhase.active);
  });

  test('start retry reuses the persisted request id after a network failure',
      () async {
    repository.failStartCount = 1;

    await controller.start(_selection());
    final failedRequest = repository.requestIds.single;
    expect(controller.state.error, isA<Exception>());

    await controller.retryLastOperation();

    expect(repository.requestIds, [failedRequest, failedRequest]);
    expect(controller.state.phase, WorkoutExecutionPhase.active);
  });

  test('rest timer uses a deadline and survives pause/resume serialization',
      () async {
    final deadline = DateTime.now().toUtc().add(const Duration(minutes: 2));
    final running = WorkoutRestTimerState(deadlineUtc: deadline);
    final decoded = WorkoutRestTimerState.decode(running.encode());
    expect(decoded.isRunning, isTrue);
    expect(decoded.remaining.inSeconds, inInclusiveRange(110, 120));

    final paused = WorkoutRestTimerState(
      pausedMilliseconds: decoded.remaining.inMilliseconds,
    );
    final pausedDecoded = WorkoutRestTimerState.decode(paused.encode());
    expect(pausedDecoded.isPaused, isTrue);
    expect(pausedDecoded.remaining, paused.remaining);
  });

  test('completed session is terminal and performance cannot be edited',
      () async {
    repository.active = _session(status: WorkoutSessionStatus.inProgress);
    await controller.checkForActiveSession();
    await controller.resumeActiveSession();
    await controller.setExerciseStatus(
      exerciseSnapshotId: 'snapshot-1',
      status: WorkoutExerciseStatus.skipped,
    );
    repository.active = null;
    repository.completed = _session(status: WorkoutSessionStatus.completed);

    await controller.complete();
    await controller.recordSet(
      exerciseSnapshotId: 'snapshot-1',
      set: const WorkoutSetPerformance(
        setNumber: 1,
        targetRepetitions: 10,
        actualRepetitions: 10,
        completed: true,
      ),
    );

    expect(controller.state.phase, WorkoutExecutionPhase.terminal);
    expect(repository.saveSetCalls, 0);
  });

  test('production repository reports unavailable without simulating success',
      () async {
    const blocked = BackendBlockedWorkoutSessionRepository();
    await expectLater(
        blocked.findActiveSession(), throwsA(isA<WorkoutBackendUnavailable>()));
    await expectLater(
      blocked.startSession(requestId: 'request', plan: _selection()),
      throwsA(isA<WorkoutBackendUnavailable>()),
    );
  });
}

WorkoutPlanSelection _selection() => const WorkoutPlanSelection(
      planId: 'plan-1',
      planName: 'Strength',
      dayId: 'day-1',
      dayName: 'Upper body',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'plan-exercise-1',
          exerciseId: 'exercise-1',
          name: 'Bench press',
          order: 0,
          sets: 2,
          repetitions: 10,
          notes: 'Controlled tempo',
        ),
      ],
    );

WorkoutSession _session({
  WorkoutSessionStatus status = WorkoutSessionStatus.inProgress,
}) =>
    WorkoutSession(
      id: 'session-existing',
      plan: _selection(),
      startedAt: DateTime.utc(2026, 11, 3),
      status: status,
      endedAt: status == WorkoutSessionStatus.inProgress
          ? null
          : DateTime.utc(2026, 11, 3, 1),
      exercises: [
        WorkoutSessionExercise(
          id: 'snapshot-1',
          prescription: _selection().exercises.single,
          status: status == WorkoutSessionStatus.inProgress
              ? null
              : WorkoutExerciseStatus.completed,
          sets: const [],
        ),
      ],
    );

class _FakeWorkoutRepository implements WorkoutSessionRepository {
  WorkoutSession? active;
  WorkoutSession? completed;
  Completer<WorkoutStartResult>? startGate;
  int failStartCount = 0;
  int startCalls = 0;
  int saveSetCalls = 0;
  int abandonCalls = 0;
  final requestIds = <String>[];

  @override
  Future<WorkoutSession?> findActiveSession() async => active;

  @override
  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  }) async {
    startCalls++;
    requestIds.add(requestId);
    if (failStartCount > 0) {
      failStartCount--;
      throw Exception('network error');
    }
    if (startGate != null) return startGate!.future;
    active = _session();
    return WorkoutStartResult(
      outcome: WorkoutStartOutcome.created,
      session: active!,
    );
  }

  @override
  Future<WorkoutSession> saveSet({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  }) async {
    saveSetCalls++;
    return active ?? _session();
  }

  @override
  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async {
    final current = active ?? _session();
    final exercise = current.exercises.single.copyWith(status: status);
    active = current.copyWith(exercises: [exercise]);
    return active!;
  }

  @override
  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  }) async =>
      completed ?? _session(status: WorkoutSessionStatus.completed);

  @override
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  }) async {
    abandonCalls++;
    return _session(status: WorkoutSessionStatus.abandoned);
  }

  @override
  Future<List<WorkoutSession>> sessionHistory() async => const [];
}

class _MemoryWorkoutStore implements WorkoutLocalStore {
  final Map<String, String> values = {};

  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async =>
      values.putIfAbsent('start:$traineeId', () => 'request-1');

  @override
  Future<void> clearStartRequestId(String traineeId) async =>
      values.remove('start:$traineeId');

  @override
  Future<String> getOrCreateOperationRequestId(
    String traineeId,
    String key,
  ) async =>
      values.putIfAbsent(
          'op:$traineeId:$key', () => 'op-request-${values.length}');

  @override
  Future<void> clearOperationRequestId(String traineeId, String key) async =>
      values.remove('op:$traineeId:$key');

  @override
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async => null;

  @override
  Future<void> saveRestTimer(
    String sessionId,
    WorkoutRestTimerState? timer,
  ) async {}
}
