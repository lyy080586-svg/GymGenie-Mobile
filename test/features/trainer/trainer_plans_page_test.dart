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
  Object? saveExerciseError;
  String? lastSavedExerciseId;
  int? lastSavedSets;
  int? lastSavedReps;
  String? lastSavedMealName;
  int? lastSavedMealWeekday;
  String? lastSavedFoodId;
  double? lastSavedGrams;
  String? lastRemovedDayId;

  List<Map<String, dynamic>> exercisesInDay = [];
  List<Map<String, dynamic>> foodsInMeal = [];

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
              'workout_plan_exercises': exercisesInDay,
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
              'name': lastSavedMealName ?? 'Breakfast',
              'sort_order': 0,
              'day_of_week': lastSavedMealWeekday ?? 1,
              'diet_meal_items': foodsInMeal,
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
    if (saveExerciseError != null) throw saveExerciseError!;
    lastSavedExerciseId = exerciseId;
    lastSavedSets = sets;
    lastSavedReps = reps;
    final name = exerciseId == 'ex-1'
        ? 'Bench Press'
        : exerciseId == 'ex-2'
            ? 'Back Squat'
            : 'Custom Exercise';
    if (id == null) {
      exercisesInDay = [
        ...exercisesInDay,
        {
          'id': 'wpe-${exercisesInDay.length + 1}',
          'workout_day_id': dayId,
          'exercise_id': exerciseId,
          'sets': sets,
          'repetitions': reps,
          'sort_order': order,
          'notes': instructions,
          'exercise': {'id': exerciseId, 'name': name},
        },
      ];
    } else {
      exercisesInDay = [
        for (final row in exercisesInDay)
          if (row['id'] == id)
            {
              ...row,
              'exercise_id': exerciseId,
              'sets': sets,
              'repetitions': reps,
              'notes': instructions,
              'exercise': {'id': exerciseId, 'name': name},
            }
          else
            row,
      ];
    }
  }

  @override
  Future<void> removeWorkoutDay(String id, String planId) async {
    lastRemovedDayId = id;
  }

  @override
  Future<void> saveMeal({
    String? id,
    required String planId,
    required String name,
    required int order,
    int? weekday,
  }) async {
    lastSavedMealName = name;
    lastSavedMealWeekday = weekday;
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
    lastSavedGrams = grams;
    final name = foodId == 'food-1' ? 'Chicken Breast' : 'Oats';
    final kcal = foodId == 'food-1' ? 165 : 389;
    if (id == null) {
      foodsInMeal = [
        ...foodsInMeal,
        {
          'id': 'dmi-${foodsInMeal.length + 1}',
          'meal_id': mealId,
          'food_id': foodId,
          'quantity_grams': grams,
          'sort_order': order,
          'food': {
            'id': foodId,
            'name': name,
            'calories_per_100g': kcal,
            'protein_per_100g': 20,
            'carbs_per_100g': 30,
          },
        },
      ];
    } else {
      foodsInMeal = [
        for (final row in foodsInMeal)
          if (row['id'] == id)
            {...row, 'food_id': foodId, 'quantity_grams': grams}
          else
            row,
      ];
    }
  }
}

Widget _buildHarness(
  TrainerPlanService service, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
}) =>
    ProviderScope(
      key: UniqueKey(),
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: theme ?? AppTheme.lightThemeFor(locale),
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

      // Open and cancel New workout plan dialog, then unmount to verify disposal.
      await tester.tap(find.text('New workout plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Arabic dark mode: add & edit exercise with Arabic-Indic digits, plurals, overflow menu, and non-overlapping SnackBar',
    (tester) async {
      final service = _FakeTrainerPlanService();
      await tester.pumpWidget(
        _buildHarness(
          service,
          locale: const Locale('ar'),
          theme: AppTheme.darkThemeFor(const Locale('ar')),
        ),
      );
      await tester.pumpAndSettle();

      // Expand plan -> 0 exercises uses proper Arabic plural.
      await tester.tap(find.text('Strength Block'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد تمارين'), findsOneWidget);

      // Delete is inside overflow menu, not inline next to move buttons.
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      final menuFinder = find.byKey(const ValueKey('day-menu-day-1'));
      expect(menuFinder, findsOneWidget);
      final menuSize = tester.getSize(menuFinder);
      expect(menuSize.width, greaterThanOrEqualTo(48));
      expect(menuSize.height, greaterThanOrEqualTo(48));

      // Expand day and add an exercise using Arabic-Indic numerals (٤ sets, ١٢ reps).
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة تمرين'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bench Press').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'المجموعات'),
        '٤',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'التكرارات'),
        '١٢',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      await tester.pumpAndSettle();

      expect(service.lastSavedExerciseId, 'ex-1');
      expect(service.lastSavedSets, 4);
      expect(service.lastSavedReps, 12);
      // After adding 1 exercise, Arabic singular plural is shown (NOT "1 تمارين").
      expect(find.text('تمرين واحد'), findsOneWidget);
      expect(find.text('1 تمارين'), findsNothing);

      // Edit the exercise and trigger a permission error to verify specific Arabic error & FAB non-overlap.
      service.saveExerciseError = const PostgrestException(
        message: 'permission denied',
        code: '42501',
      );
      await tester.tap(find.text('Bench Press'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      await tester.pumpAndSettle();

      expect(
        find.text('ليس لديك صلاحية لتنفيذ هذا الإجراء.'),
        findsOneWidget,
      );
      // Verify SnackBar sits above the FAB (does not overlap it).
      final snackRect = tester.getRect(
        find.byKey(const ValueKey('trainer-plan-error-snackbar')),
      );
      final fabRect = tester.getRect(
        find.byKey(const ValueKey('trainer-create-plan-fab')),
      );
      expect(snackRect.bottom, lessThanOrEqualTo(fabRect.top + 1));
    },
  );

  testWidgets(
    'end-to-end meal edit and food add/edit with Arabic-Indic decimals',
    (tester) async {
      final service = _FakeTrainerPlanService();
      await tester.pumpWidget(
        _buildHarness(
          service,
          locale: const Locale('ar'),
          theme: AppTheme.darkThemeFor(const Locale('ar')),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Nutrition plans tab.
      await tester.tap(find.text('خطط التغذية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lean Bulk'));
      await tester.pumpAndSettle();

      // Edit meal via overflow menu.
      await tester.tap(find.byKey(const ValueKey('meal-menu-meal-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تعديل الوجبة'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'اسم الوجبة'),
        'إفطار غني بالبروتين',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      await tester.pumpAndSettle();
      expect(service.lastSavedMealName, 'إفطار غني بالبروتين');

      // Expand meal and add food with Arabic-Indic decimal quantity ١٥٠٫٥.
      await tester.tap(find.text('إفطار غني بالبروتين'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة طعام'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chicken Breast · 165 kcal').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'الكمية (غ)'),
        '١٥٠٫٥',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      await tester.pumpAndSettle();

      expect(service.lastSavedFoodId, 'food-1');
      expect(service.lastSavedGrams, 150.5);
    },
  );
}
