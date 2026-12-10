import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_plans_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _FakeTrainerPlanService extends TrainerPlanService {
  _FakeTrainerPlanService() : super(_MockSupabaseClient());

  bool failExerciseSearch = false;
  String? lastSavedExerciseId;
  String? lastSavedFoodId;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans(String traineeId) async => [
        {
          'id': 'wp-1',
          'trainee_id': traineeId,
          'trainer_id': 'trainer-1',
          'name': 'Strength Block',
          'duration_type': 'weekly',
          'is_active': true,
          'workout_days': [
            {
              'id': 'day-1',
              'workout_plan_id': 'wp-1',
              'day_of_week': 1,
              'name': 'Push Day',
              'sort_order': 0,
              'workout_plan_exercises': <Map<String, dynamic>>[],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans(String traineeId) async => [
        {
          'id': 'dp-1',
          'trainee_id': traineeId,
          'trainer_id': 'trainer-1',
          'name': 'Lean Bulk',
          'is_active': true,
          'diet_plan_meals': [
            {
              'id': 'meal-1',
              'diet_plan_id': 'dp-1',
              'name': 'Breakfast',
              'sort_order': 0,
              'day_of_week': 1,
              'diet_meal_items': <Map<String, dynamic>>[],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> searchExercises(String query) async {
    if (failExerciseSearch) {
      throw const TrainerPlanFailure('Could not load exercises.');
    }
    return [
      {
        'id': 'ex-1',
        'name': 'Bench Press',
        'description': 'Barbell press',
        'image_url': null,
        'video_url': null,
      },
      {
        'id': 'ex-2',
        'name': 'Back Squat',
        'description': 'Barbell squat',
        'image_url': null,
        'video_url': null,
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> searchFoods(String query) async => [
        {
          'id': 'food-1',
          'name': 'Chicken Breast',
          'calories_per_100g': 165,
          'protein_per_100g': 31,
          'carbs_per_100g': 0,
        },
        {
          'id': 'food-2',
          'name': 'Oats',
          'calories_per_100g': 389,
          'protein_per_100g': 17,
          'carbs_per_100g': 66,
        },
      ];

  @override
  Future<void> saveWorkoutExercise({
    String? id,
    required String dayId,
    required String exerciseId,
    required int sets,
    required int reps,
    required int order,
    String? instructions,
  }) async {
    lastSavedExerciseId = exerciseId;
  }

  @override
  Future<void> saveMealFood({
    String? id,
    required String mealId,
    required String foodId,
    required double grams,
    required int order,
  }) async {
    lastSavedFoodId = foodId;
  }
}

Widget _buildHarness(TrainerPlanService service) => ProviderScope(
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: ThemeData.light().copyWith(
          extensions: const <ThemeExtension<dynamic>>[AppTheme.lightTokens],
        ),
        home: TrainerPlansForTraineePage(
          trainee: const {'id': 'trainee-1', 'full_name': 'Sam Trainee'},
          service: service,
        ),
      ),
    );

void main() {
  testWidgets(
    'filtering out selected exercise resets dropdown without assertion crash',
    (tester) async {
      final service = _FakeTrainerPlanService();
      await tester.pumpWidget(_buildHarness(service));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();

      // Select Bench Press from dropdown.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('Bench Press'), findsWidgets);
      expect(find.textContaining('null'), findsNothing);
      await tester.tap(find.text('Bench Press').last);
      await tester.pumpAndSettle();

      // Filter to Squat -> Bench Press is removed from items; must NOT crash.
      await tester.enterText(
        find.widgetWithText(TextField, 'Search exercises'),
        'Squat',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Save must be disabled while selection was cleared.
      final saveButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save'),
      );
      expect(saveButton.onPressed, isNull);

      // Select Back Squat and save.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back Squat').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(service.lastSavedExerciseId, 'ex-2');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'filtering out selected food resets dropdown without assertion crash',
    (tester) async {
      final service = _FakeTrainerPlanService();
      await tester.pumpWidget(_buildHarness(service));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Nutrition plans'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lean Bulk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add food'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chicken Breast · 165 kcal').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Search foods'),
        'Oats',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oats · 389 kcal').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(service.lastSavedFoodId, 'food-2');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'surfaces exercise search errors via SnackBar and disposes cleanly',
    (tester) async {
      final service = _FakeTrainerPlanService()..failExerciseSearch = true;
      await tester.pumpWidget(_buildHarness(service));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load exercises.'), findsOneWidget);

      // Open and cancel Create plan dialog, then unmount to verify disposal.
      await tester.tap(find.text('Create plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
