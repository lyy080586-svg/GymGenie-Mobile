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
      'Arabic workout screen is translated, RTL and works in dark theme',
      (tester) async {
    final controller = WorkoutExecutionController(
      repository: const BackendBlockedWorkoutSessionRepository(),
      localStore: _MemoryWorkoutStore(),
      traineeId: 'trainee-test',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        workoutExecutionControllerProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData.dark(),
        home: const WorkoutExecutionPage(
            selection: WorkoutPlanSelection(
          planId: 'plan',
          planName: 'Plan',
          dayId: 'day',
          dayName: 'Day',
          dayOfWeek: 1,
          exercises: [
            WorkoutExercisePrescription(
              planExerciseId: 'plan-exercise',
              exerciseId: 'exercise',
              name: 'Exercise',
              order: 0,
              sets: 3,
              repetitions: 10,
            ),
          ],
        )),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('جلسة التمرين'), findsOneWidget);
    expect(find.text('ابدأ التمرين'), findsOneWidget);
    expect(
      find.text('يتطلب تتبع التمارين تحديثًا للخادم قبل استخدامه.'),
      findsOneWidget,
    );
    expect(
      Directionality.of(tester.element(find.text('جلسة التمرين'))),
      TextDirection.rtl,
    );
    expect(Theme.of(tester.element(find.text('جلسة التمرين'))).brightness,
        Brightness.dark);
  });
}

class _MemoryWorkoutStore implements WorkoutLocalStore {
  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async => 'request';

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
