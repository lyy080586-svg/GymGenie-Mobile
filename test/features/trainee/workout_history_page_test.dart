import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_execution_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

void main() {
  testWidgets(
      'history shows duration, status, skip reason and actual performance',
      (tester) async {
    final controller = WorkoutExecutionController(
      repository: _HistoryRepository(),
      localStore: _MemoryWorkoutStore(),
      traineeId: 'trainee-history-test',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        workoutExecutionControllerProvider.overrideWith((ref) => controller),
      ],
      child: const MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: WorkoutHistoryPage(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
    expect(find.textContaining('20 minutes'), findsOneWidget);
    await tester.tap(find.text('Strength'));
    await tester.pumpAndSettle();

    expect(find.text('Bench press'), findsOneWidget);
    expect(
        find.textContaining('Not completed because of pain'), findsOneWidget);
    expect(find.textContaining('Actual reps: 8'), findsOneWidget);
    expect(find.textContaining('Weight (kg): 40.5'), findsOneWidget);
  });

  testWidgets('history renders both Completed and Partial (abandoned) sessions from mapped rows',
      (tester) async {
    final mappedPartial = SupabaseWorkoutSessionRepository.mapSessionRow({
      'id': 'session-partial-1',
      'workout_plan_id': 'plan-1',
      'workout_day_id': 'day-1',
      'plan_name_snapshot': 'Hypertrophy Block',
      'day_name_snapshot': 'Push Day',
      'status': 'abandoned',
      'started_at': '2026-12-15T10:00:00Z',
      'ended_at': '2026-12-15T10:12:00Z',
      'completed_at': null,
      'workout_exercise_logs': [
        {
          'id': 'el-1',
          'exercise_id': 'ex-1',
          'workout_plan_exercise_id': 'wpe-1',
          'exercise_name_snapshot': 'Incline Press',
          'prescribed_sets': 3,
          'prescribed_repetitions': 10,
          'status': 'incomplete',
          'incomplete_reason': 'Completed 1 of 3 sets',
          'sort_order': 0,
          'workout_set_logs': [
            {
              'id': 'sl-1',
              'set_number': 1,
              'target_repetitions': 10,
              'actual_repetitions': 10,
              'weight_kg': 35,
              'is_completed': true,
            },
          ],
        },
      ],
    });

    final controller = WorkoutExecutionController(
      repository: _MultiHistoryRepository([_historySession(), mappedPartial]),
      localStore: _MemoryWorkoutStore(),
      traineeId: 'trainee-history-test',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        workoutExecutionControllerProvider.overrideWith((ref) => controller),
      ],
      child: const MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: WorkoutHistoryPage(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);
    expect(find.text('Hypertrophy Block'), findsOneWidget);
    expect(find.textContaining('Push Day'), findsOneWidget);
    expect(find.textContaining('1/3 sets'), findsOneWidget);
  });
}

WorkoutSession _historySession() => WorkoutSession(
      id: 'session-history-1',
      plan: const WorkoutPlanSelection(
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
            sets: 1,
            repetitions: 10,
          ),
        ],
      ),
      startedAt: DateTime.utc(2026, 11, 3, 10),
      endedAt: DateTime.utc(2026, 11, 3, 10, 20),
      status: WorkoutSessionStatus.completed,
      exercises: const [
        WorkoutSessionExercise(
          id: 'snapshot-1',
          prescription: WorkoutExercisePrescription(
            planExerciseId: 'plan-exercise-1',
            exerciseId: 'exercise-1',
            name: 'Bench press',
            order: 0,
            sets: 1,
            repetitions: 10,
          ),
          status: WorkoutExerciseStatus.skipped,
          skipReason: 'Not completed because of pain',
          sets: [
            WorkoutSetPerformance(
              setNumber: 1,
              targetRepetitions: 10,
              actualRepetitions: 8,
              weightKg: 40.5,
              completed: false,
            ),
          ],
        ),
      ],
    );

class _HistoryRepository implements WorkoutSessionRepository {
  @override
  Future<WorkoutSession?> findActiveSession() async => null;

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
  Future<List<WorkoutSession>> sessionHistory() async => [_historySession()];
}

class _MultiHistoryRepository extends _HistoryRepository {
  _MultiHistoryRepository(this._sessions);
  final List<WorkoutSession> _sessions;

  @override
  Future<List<WorkoutSession>> sessionHistory() async => _sessions;
}

class _MemoryWorkoutStore implements WorkoutLocalStore {
  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async => 'start';

  @override
  Future<void> clearStartRequestId(String traineeId) async {}

  @override
  Future<String> getOrCreateOperationRequestId(
          String traineeId, String key) async =>
      'operation';

  @override
  Future<void> clearOperationRequestId(String traineeId, String key) async {}

  @override
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async => null;

  @override
  Future<void> saveRestTimer(
      String sessionId, WorkoutRestTimerState? timer) async {}
}
