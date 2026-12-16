import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/guided_workout_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_execution_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final light = math.max(la, lb);
  final dark = math.min(la, lb);
  return (light + 0.05) / (dark + 0.05);
}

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
    await tester.ensureVisible(find.text('Complete workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete workout'));
    await tester.pumpAndSettle();
    expect(find.text('Workout complete'), findsOneWidget);
  });

  testWidgets(
      'unavailable banner uses warning container with >=4.5:1 contrast and hides Retry',
      (tester) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        _app(
          const BackendBlockedWorkoutSessionRepository(),
          theme: theme,
          selection: _singleCharPlanSelection,
        ),
      );
      await tester.pumpAndSettle();

      final bannerFinder =
          find.byKey(const ValueKey('workout-unavailable-banner'));
      expect(bannerFinder, findsOneWidget);
      expect(find.text('Retry'), findsNothing);

      final banner = tester.widget<Container>(bannerFinder);
      final decoration = banner.decoration! as BoxDecoration;
      final tokens = theme.extension<GymGenieTokens>()!;
      expect(decoration.color, tokens.warningContainer);
      expect(
        _contrastRatio(tokens.warningContainer, tokens.onWarningContainer),
        greaterThanOrEqualTo(4.5),
      );

      // Single-character plan name is clearly labeled instead of looking like a stray glyph.
      expect(find.text('Workout plan: م'), findsOneWidget);
      expect(find.text('Chest & triceps'), findsOneWidget);
      expect(find.text('م'), findsNothing);
    }
  });

  testWidgets(
      'three distinct exercises map independently and show sequential numbers 1..3',
      (tester) async {
    final selection = WorkoutPlanSelection.fromRows(
      {
        'id': 'plan-3',
        'name': 'Upper Push',
      },
      {
        'id': 'day-3',
        'name': 'Chest & triceps',
        'day_of_week': 1,
        'workout_plan_exercises': [
          {
            'id': 'pe-1',
            'exercise_id': 'ex-1',
            'sort_order': 0,
            'sets': 3,
            'repetitions': 12,
            'exercise': {'name': 'Bench Press'},
          },
          {
            'id': 'pe-2',
            'exercise_id': 'ex-2',
            'sort_order': 0,
            'sets': 3,
            'repetitions': 10,
            'exercise': {'name': 'Incline Dumbbell Press'},
          },
          {
            'id': 'pe-3',
            'exercise_id': 'ex-3',
            'sort_order': 0,
            'sets': 4,
            'repetitions': 15,
            'exercise': {'name': 'Tricep Pushdown'},
          },
        ],
      },
    );

    await tester.pumpWidget(
      _app(
        const BackendBlockedWorkoutSessionRepository(),
        theme: AppTheme.lightTheme,
        selection: selection,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('Incline Dumbbell Press'), findsOneWidget);
    expect(find.text('Tricep Pushdown'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets(
      'opening workout from nested shell opens GuidedWorkoutPage with single AppBar and pinned Complete set on 320x568',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mockUser = _MockUser();
    when(() => mockUser.id).thenReturn('trainee-test');

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          traineePlansReaderProvider.overrideWithValue(_FakeTraineePlans()),
          authNotifierProvider.overrideWith(
            (_) => _StaticAuthNotifier(mockUser),
          ),
          guidedWorkoutLocalStoreProvider.overrideWithValue(
            _MemoryGuidedWorkoutStore(),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.lightTheme,
          home: Scaffold(
            appBar: AppBar(title: const Text('Workout')),
            bottomNavigationBar: NavigationBar(
              selectedIndex: 1,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(
                  icon: Icon(Icons.fitness_center),
                  label: 'Workout',
                ),
              ],
            ),
            body: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => const TraineeFoundationPage(section: 1),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Expand plan and day, then tap Start workout.
    await tester.tap(find.text('Strength Plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chest & triceps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();

    // Opens GuidedWorkoutPage on root navigator: single AppBar, no NavigationBar.
    expect(find.byType(GuidedWorkoutPage), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Workout session'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Pinned Complete set button stays fully visible inside 320x568 viewport.
    final completeFinder = find.byKey(const ValueKey('guided-complete-set-button'));
    expect(completeFinder, findsOneWidget);
    final completeRect = tester.getRect(completeFinder);
    expect(completeRect.bottom, lessThanOrEqualTo(568));
    expect(completeRect.top, greaterThanOrEqualTo(0));
  });
}

Widget _app(
  WorkoutSessionRepository repository, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
  WorkoutPlanSelection selection = _plan,
}) =>
    ProviderScope(
      key: UniqueKey(),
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
        home: WorkoutExecutionPage(selection: selection),
      ),
    );

const _singleCharPlanSelection = WorkoutPlanSelection(
  planId: 'plan-short',
  planName: 'م',
  dayId: 'day-1',
  dayName: 'Chest & triceps',
  dayOfWeek: 1,
  exercises: [
    WorkoutExercisePrescription(
      planExerciseId: 'plan-exercise-1',
      exerciseId: 'exercise-1',
      name: 'Bench press',
      order: 0,
      sets: 3,
      repetitions: 10,
    ),
  ],
);

class _FakeTraineePlans implements TraineePlansReader {
  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => [
        {
          'id': 'plan-1',
          'name': 'Strength Plan',
          'duration_type': 'weekly',
          'workout_days': [
            {
              'id': 'day-1',
              'name': 'Chest & triceps',
              'day_of_week': 1,
              'workout_plan_exercises': [
                {
                  'id': 'pe-1',
                  'exercise_id': 'ex-1',
                  'sort_order': 0,
                  'sets': 3,
                  'repetitions': 12,
                  'exercise': {'name': 'Bench Press'},
                },
                {
                  'id': 'pe-2',
                  'exercise_id': 'ex-2',
                  'sort_order': 1,
                  'sets': 3,
                  'repetitions': 10,
                  'exercise': {'name': 'Cable Fly'},
                },
                {
                  'id': 'pe-3',
                  'exercise_id': 'ex-3',
                  'sort_order': 2,
                  'sets': 3,
                  'repetitions': 15,
                  'exercise': {'name': 'Tricep Dips'},
                },
              ],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => const [];
}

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

class _MemoryGuidedWorkoutStore implements GuidedWorkoutLocalStore {
  final Map<String, GuidedWorkoutState> _store = {};

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async => _store[traineeId];

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    _store[traineeId] = state;
  }

  @override
  Future<void> clear(String traineeId) async {
    _store.remove(traineeId);
  }
}

class _MockUser extends Mock implements sb.User {}

class _StaticAuthNotifier extends StateNotifier<AppAuthState>
    implements AuthNotifier {
  _StaticAuthNotifier(sb.User user)
      : super(AppAuthState(status: AuthStatus.authenticated, user: user));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
