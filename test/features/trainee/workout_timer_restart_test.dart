import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';

void main() {
  late Directory dataDirectory;
  const boxName = 'workout_timer_restart_test';

  setUpAll(() async {
    dataDirectory = await Directory.systemTemp.createTemp('gymgenie-workout-');
    Hive.init(dataDirectory.path);
  });

  tearDownAll(() async {
    if (Hive.isBoxOpen(boxName)) await Hive.box<String>(boxName).close();
    await Hive.close();
    await dataDirectory.delete(recursive: true);
  });

  test('rest deadline and request IDs recover after Hive/controller restart',
      () async {
    final firstBox = await Hive.openBox<String>(boxName);
    final firstStore = HiveWorkoutLocalStore(firstBox);
    final repository = _RestartRepository(_activeSession());
    final firstController = WorkoutExecutionController(
      repository: repository,
      localStore: firstStore,
      traineeId: 'trainee-restart-test',
    );

    await firstController.checkForActiveSession();
    await firstController.resumeActiveSession();
    final startRequestId =
        await firstStore.getOrCreateStartRequestId('trainee-restart-test');
    final setRequestId = await firstStore.getOrCreateOperationRequestId(
      'trainee-restart-test',
      'set_session-1_snapshot-1_1',
    );
    await firstController.startRestTimer(const Duration(minutes: 5));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final beforeRestart = firstController.state.timer.remaining;
    firstController.dispose();

    await firstBox.close();
    await Hive.close();
    Hive.init(dataDirectory.path);
    final reopenedBox = await Hive.openBox<String>(boxName);
    final reopenedStore = HiveWorkoutLocalStore(reopenedBox);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final reopenedController = WorkoutExecutionController(
      repository: repository,
      localStore: reopenedStore,
      traineeId: 'trainee-restart-test',
    );

    await reopenedController.checkForActiveSession();
    final recovered = reopenedController.state.timer;
    expect(recovered.isRunning, isTrue);
    expect(recovered.remaining, lessThan(beforeRestart));
    expect(recovered.remaining, greaterThan(Duration.zero));
    expect(
      await reopenedStore.getOrCreateStartRequestId('trainee-restart-test'),
      startRequestId,
    );
    expect(
      await reopenedStore.getOrCreateOperationRequestId(
        'trainee-restart-test',
        'set_session-1_snapshot-1_1',
      ),
      setRequestId,
    );

    reopenedController.dispose();
    await reopenedBox.close();
  });
}

WorkoutPlanSelection _plan() => const WorkoutPlanSelection(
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
        ),
      ],
    );

WorkoutSession _activeSession() => WorkoutSession(
      id: 'session-1',
      plan: _plan(),
      startedAt: DateTime.now().toUtc(),
      status: WorkoutSessionStatus.inProgress,
      exercises: [
        WorkoutSessionExercise(
          id: 'snapshot-1',
          prescription: _plan().exercises.single,
          status: null,
          sets: const [
            WorkoutSetPerformance(setNumber: 1, targetRepetitions: 10),
            WorkoutSetPerformance(setNumber: 2, targetRepetitions: 10),
          ],
        ),
      ],
    );

class _RestartRepository implements WorkoutSessionRepository {
  _RestartRepository(this.active);

  final WorkoutSession active;

  @override
  Future<WorkoutSession?> findActiveSession() async => active;

  @override
  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  }) async =>
      throw UnimplementedError();

  @override
  Future<WorkoutSession> saveSet({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  }) async =>
      throw UnimplementedError();

  @override
  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async =>
      throw UnimplementedError();

  @override
  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  }) async =>
      throw UnimplementedError();

  @override
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  }) async =>
      throw UnimplementedError();

  @override
  Future<List<WorkoutSession>> sessionHistory() async => const [];
}
