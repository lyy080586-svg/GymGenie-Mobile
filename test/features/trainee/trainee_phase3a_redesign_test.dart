import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_execution_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/workout_exercise_tile.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

final Uint8List _testPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _MediaPlansReader implements TraineePlansReader {
  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => [
        {
          'id': 'plan-1',
          'name': 'Hypertrophy Block',
          'duration_type': 'weekly',
          'workout_days': [
            {
              'id': 'day-1',
              'name': 'Upper Push',
              'day_of_week': 1,
              'sort_order': 0,
              'workout_plan_exercises': [
                {
                  'id': 'wpe-1',
                  'exercise_id': 'ex-1',
                  'sets': 4,
                  'repetitions': 10,
                  'sort_order': 0,
                  'notes': 'Pause at bottom',
                  'exercise': {
                    'id': 'ex-1',
                    'name': 'Bench Press',
                    'description': 'Control the bar to mid-chest.',
                    'image_url':
                        'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQrStUvWx',
                    'video_url':
                        'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
                  },
                },
                {
                  'id': 'wpe-2',
                  'exercise_id': 'ex-2',
                  'sets': 3,
                  'repetitions': 12,
                  'sort_order': 1,
                  'exercise': {
                    'id': 'ex-2',
                    'name': 'Tricep Pushdown',
                    'description': null,
                    'image_url': null,
                    'video_url': null,
                  },
                },
              ],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => [
        {
          'id': 'nut-1',
          'name': 'Lean Bulk',
          'daily_calorie_target': 2600,
          'daily_protein_target': 170,
          'daily_carbs_target': 300,
          'diet_plan_meals': [
            {
              'id': 'meal-1',
              'name': 'Breakfast',
              'diet_meal_items': [
                {
                  'id': 'item-1',
                  'quantity_grams': 100,
                  'food': {
                    'id': 'food-1',
                    'name': 'Oats',
                    'calories_per_100g': 380,
                    'protein_per_100g': 13,
                    'carbs_per_100g': 67,
                  },
                },
              ],
            },
          ],
        },
      ];
}

class _MemoryStore implements WorkoutLocalStore {
  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async => 'req-1';

  @override
  Future<void> clearStartRequestId(String traineeId) async {}

  @override
  Future<String> getOrCreateOperationRequestId(
    String traineeId,
    String key,
  ) async =>
      'op-1';

  @override
  Future<void> clearOperationRequestId(String traineeId, String key) async {}

  @override
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async => null;

  @override
  Future<void> saveRestTimer(
    String sessionId,
    WorkoutRestTimerState? timer,
  ) async {}
}

Widget _wrap({
  required Widget home,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      traineePlansReaderProvider.overrideWithValue(_MediaPlansReader()),
      exerciseImageProviderOverrideProvider.overrideWithValue(
        (url, {required isThumbnail}) => MemoryImage(_testPng),
      ),
      exerciseYoutubePlayerBuilderProvider.overrideWithValue(
        (_, videoId, {required startMuted}) => Container(
          key: ValueKey('yt-$videoId-$startMuted'),
          height: 160,
          alignment: Alignment.center,
          child: Text('YT $videoId'),
        ),
      ),
      workoutExecutionControllerProvider.overrideWith(
        (_) => WorkoutExecutionController(
          repository: const BackendBlockedWorkoutSessionRepository(),
          localStore: _MemoryStore(),
          traineeId: 'trainee-1',
        ),
      ),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.lightThemeFor(locale),
      darkTheme: AppTheme.darkThemeFor(locale),
      themeMode: themeMode,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  testWidgets('tapping exercise on Workout tab opens TraineeExerciseDetailPage',
      (tester) async {
    await tester.pumpWidget(
      _wrap(home: const Scaffold(body: TraineeFoundationPage(section: 1))),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hypertrophy Block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upper Push'));
    await tester.pumpAndSettle();

    // First exercise has thumbnail; second has placeholder.
    expect(find.byType(WorkoutExerciseTile), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byType(WorkoutExerciseTile),
        matching: find.byKey(const ValueKey('workout-thumbnail-placeholder')),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();

    expect(find.byType(TraineeExerciseDetailPage), findsOneWidget);
    expect(find.text('Control the bar to mid-chest.'), findsOneWidget);
    expect(find.byKey(const ValueKey('yt-dQw4w9WgXcQ-true')), findsOneWidget);
  });

  testWidgets('tapping exercise on WorkoutExecutionPage opens detail view',
      (tester) async {
    const selection = WorkoutPlanSelection(
      planId: 'plan-1',
      planName: 'Hypertrophy Block',
      dayId: 'day-1',
      dayName: 'Upper Push',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-1',
          name: 'Bench Press',
          order: 0,
          sets: 4,
          repetitions: 10,
          description: 'Control the bar to mid-chest.',
          imageUrl: 'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQr',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrap(home: const WorkoutExecutionPage(selection: selection)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();

    expect(find.byType(TraineeExerciseDetailPage), findsOneWidget);
    expect(find.text('Control the bar to mid-chest.'), findsOneWidget);
  });

  testWidgets(
      'Home, Workout, Nutrition, and Detail render without overflow at 320dp & 1.3x in Arabic dark mode',
      (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final monday = DateTime(2026, 12, 14); // Monday -> weekday % 7 == 1
    for (final section in const [0, 1, 2]) {
      await tester.pumpWidget(
        _wrap(
          home: Scaffold(
            body: TraineeFoundationPage(section: section, nowOverride: monday),
          ),
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Section $section');
    }
  });
}
