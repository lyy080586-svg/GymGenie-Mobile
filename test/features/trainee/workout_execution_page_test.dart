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
      'workout execution displays prescribed values and captures performance',
      (tester) async {
    final repository = _FakeWorkoutRepository();
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Start workout'), findsOneWidget);
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();

    expect(find.text('Prescribed: 2 sets · 10 repetitions'), findsOneWidget);
    expect(find.text('Target: 10'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('actual-reps-1')), findsOneWidget);
    expect(find.text('Complete workout'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('actual-reps-1')), '10');
    await tester.tap(find.text('Complete set').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('actual-reps-2')), '10');
    await tester.tap(find.text('Complete set').first);
    await tester.pumpAndSettle();
    expect(repository.savedSets, 2);

    await tester.tap(find.text('Mark exercise complete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete workout'));
    await tester.pumpAndSettle();
    expect(find.text('Workout complete'), findsOneWidget);
  });
}

Widget _app(
  WorkoutSessionRepository repository, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) =>
    ProviderScope(
      overrides: [
        workoutExecutionControllerProvider
            .overrideWith((ref) => WorkoutExecutionController(
                  repository: repository,
                  localStore: _MemoryWorkoutStore(),
                  traineeId: 'trainee-test',
                )),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: theme ?? ThemeData.light(),
        home: const WorkoutExecutionPage(selection: _plan),
      ),
    );

const _plan = WorkoutPlanSelection(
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
  WorkoutExerciseStatus? exerciseStatus,
  List<WorkoutSetPerformance>? sets,
}) =>
    WorkoutSession(
      id: 'session-1',
      plan: _plan,
      startedAt: DateTime.utc(2026, 11, 3),
      status: status,
      endedAt: status == WorkoutSessionStatus.inProgress
          ? null
          : DateTime.utc(2026, 11, 3, 1),
      exercises: [
        WorkoutSessionExercise(
          id: 'snapshot-1',
          prescription: _plan.exercises.single,
          status: exerciseStatus,
          sets: sets ??
              const [
                WorkoutSetPerformance(setNumber: 1, targetRepetitions: 10),
                WorkoutSetPerformance(setNumber: 2, targetRepetitions: 10),
              ],
        ),
      ],
    );

class _FakeWorkoutRepository implements WorkoutSessionRepository {
  WorkoutSession? active;
  int savedSets = 0;

  @override
  Future<WorkoutSession?> findActiveSession() async => active;

  @override
  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  }) async {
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
    savedSets++;
    final current = active!;
    final exercise = current.exercises.single;
    final updatedSets = exercise.sets
        .map((entry) => entry.setNumber == set.setNumber ? set : entry)
        .toList();
    active = current.copyWith(
      exercises: [exercise.copyWith(sets: updatedSets)],
    );
    return active!;
  }

  @override
  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async {
    final current = active!;
    active = current.copyWith(
      exercises: [current.exercises.single.copyWith(status: status)],
    );
    return active!;
  }

  @override
  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  }) async =>
      _session(
        status: WorkoutSessionStatus.completed,
        exerciseStatus: WorkoutExerciseStatus.completed,
        sets: active!.exercises.single.sets,
      );

  @override
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  }) async =>
      _session(status: WorkoutSessionStatus.abandoned);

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
          String traineeId, String key) async =>
      values.putIfAbsent('op:$traineeId:$key', () => 'operation-1');

  @override
  Future<void> clearOperationRequestId(String traineeId, String key) async =>
      values.remove('op:$traineeId:$key');

  @override
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async => null;

  @override
  Future<void> saveRestTimer(
      String sessionId, WorkoutRestTimerState? timer) async {}
}
