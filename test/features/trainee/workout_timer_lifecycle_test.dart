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
  testWidgets('rest deadline is recalculated after background and resume',
      (tester) async {
    final session = _activeSession();
    final controller = WorkoutExecutionController(
      repository: _LifecycleRepository(session),
      localStore: _LifecycleStore(
        WorkoutRestTimerState(
          deadlineUtc: DateTime.now().toUtc().add(const Duration(seconds: 60)),
        ),
      ),
      traineeId: 'trainee-lifecycle-test',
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
        home: WorkoutExecutionPage(selection: _plan),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Active workout found'), findsOneWidget);
    await tester.tap(find.text('Resume workout'));
    await tester.pumpAndSettle();
    final timerFinder = find.textContaining('Rest timer');
    expect(timerFinder, findsOneWidget);
    final beforeBackground = tester.widget<Text>(timerFinder).data;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2200)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(timerFinder, findsOneWidget);
    final afterResume = tester.widget<Text>(timerFinder).data;
    expect(afterResume, isNot(beforeBackground));
  });
}

const _plan = WorkoutPlanSelection(
  planId: 'plan-1',
  planName: 'Strength',
  dayId: 'day-1',
  dayName: 'Upper body',
  dayOfWeek: 1,
  exercises: [_exercise],
);

const _exercise = WorkoutExercisePrescription(
  planExerciseId: 'plan-exercise-1',
  exerciseId: 'exercise-1',
  name: 'Bench press',
  order: 0,
  sets: 1,
  repetitions: 10,
);

WorkoutSession _activeSession() => WorkoutSession(
      id: 'session-1',
      plan: _plan,
      startedAt: DateTime.now().toUtc(),
      status: WorkoutSessionStatus.inProgress,
      exercises: const [
        WorkoutSessionExercise(
          id: 'snapshot-1',
          prescription: _exercise,
          status: null,
          sets: [WorkoutSetPerformance(setNumber: 1, targetRepetitions: 10)],
        ),
      ],
    );

class _LifecycleRepository implements WorkoutSessionRepository {
  _LifecycleRepository(this.session);

  final WorkoutSession session;

  @override
  Future<WorkoutSession?> findActiveSession() async => session;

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

class _LifecycleStore implements WorkoutLocalStore {
  _LifecycleStore(this.timer);

  final WorkoutRestTimerState timer;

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
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async => timer;

  @override
  Future<void> saveRestTimer(
      String sessionId, WorkoutRestTimerState? timer) async {}
}
