import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'dart:async';

extension _TestFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}

void main() {
  group('Trainer plan mutation persistence coordination', () {
    test('reloads saved child rows after successful mutation', () async {
      final store = _ControlledPlanStore();
      final runner = TrainerPlanMutationRunner();

      var days = await store.reloadWorkout('trainee-1');
      expect(days, isEmpty);
      await runner.run(
          'day-new',
          () => store.addDay('trainee-1', 'plan-1', 'day-1', 0),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(days.single, containsPair('workout_plan_id', 'plan-1'));
      await runner.run(
          'day-edit',
          () => store.updateDay('plan-1', 'day-1', 2, 1),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(days.single['day_of_week'], 2);
      await runner.run(
          'day-second',
          () => store.addDay('trainee-1', 'plan-1', 'day-2', 1),
          () async => days = await store.reloadWorkout('trainee-1'));
      await runner.run(
          'day-order',
          () => store.reorderDays('plan-1', ['day-2', 'day-1']),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(days.map((day) => day['id']), ['day-2', 'day-1']);

      await runner.run(
          'exercise-new',
          () => store.addExercise('trainee-1', 'day-1', 'exercise-1', 0),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(_day(days, 'day-1')['workout_plan_exercises'], hasLength(1));
      await runner.run(
          'exercise-second',
          () => store.addExercise('trainee-1', 'day-1', 'exercise-2', 1),
          () async => days = await store.reloadWorkout('trainee-1'));
      await runner.run(
          'exercise-order',
          () => store.reorderExercises('day-1', ['exercise-2', 'exercise-1']),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(
          (_day(days, 'day-1')['workout_plan_exercises'] as List)
              .map((item) => item['id']),
          ['exercise-2', 'exercise-1']);
      await runner.run(
          'exercise-edit',
          () => store.updateExercise('day-1', 'exercise-1', 4, 12),
          () async => days = await store.reloadWorkout('trainee-1'));
      final exercise = (_day(days, 'day-1')['workout_plan_exercises'] as List)
          .singleWhere((row) => row['id'] == 'exercise-1');
      expect(exercise['sets'], 4);
      expect(exercise['repetitions'], 12);
      await runner.run(
          'exercise-remove',
          () => store.removeExercise('day-1', 'exercise-1'),
          () async => days = await store.reloadWorkout('trainee-1'));
      await runner.run(
          'exercise-remove-second',
          () => store.removeExercise('day-1', 'exercise-2'),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(_day(days, 'day-1')['workout_plan_exercises'], isEmpty);
      await runner.run(
          'day-remove-second',
          () => store.removeDay('plan-1', 'day-2'),
          () async => days = await store.reloadWorkout('trainee-1'));
      await runner.run('day-remove', () => store.removeDay('plan-1', 'day-1'),
          () async => days = await store.reloadWorkout('trainee-1'));
      expect(days, isEmpty);
    });

    test('persists meal order and food quantities and reloads nutrition totals',
        () async {
      final store = _ControlledPlanStore();
      final runner = TrainerPlanMutationRunner();
      var meals = await store.reloadNutrition('trainee-1');
      await runner.run(
          'meal-a',
          () => store.addMeal('trainee-1', 'diet-1', 'meal-a', 0, 1),
          () async => meals = await store.reloadNutrition('trainee-1'));
      await runner.run(
          'meal-b',
          () => store.addMeal('trainee-1', 'diet-1', 'meal-b', 1, 1),
          () async => meals = await store.reloadNutrition('trainee-1'));
      await runner.run(
          'meal-order',
          () => store.reorderMeals('diet-1', ['meal-b', 'meal-a']),
          () async => meals = await store.reloadNutrition('trainee-1'));
      expect(meals.map((meal) => meal['id']), ['meal-b', 'meal-a']);
      await runner.run(
          'meal-edit',
          () => store.updateMeal('diet-1', 'meal-b', 'Breakfast'),
          () async => meals = await store.reloadNutrition('trainee-1'));
      expect(meals.first['name'], 'Breakfast');
      await runner.run(
          'food-add',
          () => store.addFood('meal-a', 'item-1', 100, _storedFood),
          () async => meals = await store.reloadNutrition('trainee-1'));
      await runner.run(
          'food-edit',
          () => store.updateFood('meal-a', 'item-1', 150),
          () async => meals = await store.reloadNutrition('trainee-1'));
      final savedMeal = meals.singleWhere((meal) => meal['id'] == 'meal-a');
      final totals = FoodMacros.sumItems(List<Map<String, dynamic>>.from(
          savedMeal['diet_meal_items'] as List));
      expect(totals.calories, 247.5);
      expect(totals.protein, 46.5);
      expect(totals.carbs, 0);
      await runner.run(
          'food-remove',
          () => store.removeFood('meal-a', 'item-1'),
          () async => meals = await store.reloadNutrition('trainee-1'));
      expect(store.reloads, greaterThanOrEqualTo(6));
      expect(
          FoodMacros.sumItems(List<Map<String, dynamic>>.from(
                  (meals.singleWhere(
                          (meal) => meal['id'] == 'meal-a')['diet_meal_items']
                      as List)))
              .calories,
          0);
      await runner.run(
          'meal-remove',
          () => store.removeMeal('diet-1', 'meal-b'),
          () async => meals = await store.reloadNutrition('trainee-1'));
      expect(meals.map((meal) => meal['id']), ['meal-a']);
    });

    test('failed mutations reconcile and repeated submissions are blocked',
        () async {
      final runner = TrainerPlanMutationRunner();
      var reloads = 0;
      final wait = Completer<void>();
      final first =
          runner.run('same-write', () => wait.future, () async => reloads++);
      await expectLater(
          runner.run('same-write', () async {}, () async => reloads++),
          throwsA(isA<TrainerPlanFailure>()));
      wait.completeError(const TrainerPlanFailure('write rejected'));
      await expectLater(first, throwsA(isA<TrainerPlanFailure>()));
      expect(reloads, 1,
          reason: 'failed writes must reconcile persisted state');
      for (final operation in ['create', 'update', 'delete', 'reorder']) {
        await expectLater(
            runner.run(
                '$operation-failure',
                () async => throw TrainerPlanFailure('$operation failed'),
                () async => reloads++),
            throwsA(isA<TrainerPlanFailure>()));
      }
      expect(reloads, 5);
    });

    test('rejects wrong trainee and parent identifiers in controlled store',
        () async {
      final store = _ControlledPlanStore();
      await expectLater(store.addDay('trainee-2', 'plan-1', 'day-1', 0),
          throwsA(isA<TrainerPlanFailure>()));
      await store.addDay('trainee-1', 'plan-1', 'day-1', 0);
      await expectLater(store.addExercise('trainee-1', 'day-other', 'ex-1', 0),
          throwsA(isA<TrainerPlanFailure>()));
      await expectLater(store.addFood('meal-other', 'item-1', 40, _storedFood),
          throwsA(isA<TrainerPlanFailure>()));
      await expectLater(store.addFood('meal-1', 'item-1', 0, _storedFood),
          throwsA(isA<TrainerPlanFailure>()));
    });
  });

  group('Trainer plan validation', () {
    test('rejects blank names, unsupported duration and reversed dates', () {
      expect(() => TrainerPlanService.validatePlan('', 'weekly', null, null),
          throwsA(isA<TrainerPlanFailure>()));
      expect(() => TrainerPlanService.validatePlan('Plan', 'daily', null, null),
          throwsA(isA<TrainerPlanFailure>()));
      expect(
          () => TrainerPlanService.validatePlan(
              'Plan', 'monthly', DateTime(2026, 3), DateTime(2026, 2)),
          throwsA(isA<TrainerPlanFailure>()));
    });

    test('validates week days and sets/repetitions', () {
      expect(() => TrainerPlanService.validateWeekday(7),
          throwsA(isA<TrainerPlanFailure>()));
      expect(() => TrainerPlanService.validateWeekday(0), returnsNormally);
      expect(() => TrainerPlanService.validateExercise(0, 10),
          throwsA(isA<TrainerPlanFailure>()));
      expect(() => TrainerPlanService.validateExercise(3, 8), returnsNormally);
    });
  });

  group('Food nutrition from stored per-100g values', () {
    const food = {
      'calories_per_100g': 165,
      'protein_per_100g': 31,
      'carbs_per_100g': 0
    };
    test('scales the actual record by a gram quantity', () {
      final macros = FoodMacros.forQuantity(food, 150);
      expect(macros.calories, 247.5);
      expect(macros.protein, 46.5);
      expect(macros.carbs, 0);
    });
    test('rejects missing nutrition values and non-positive quantities', () {
      expect(() => FoodMacros.forQuantity({'calories_per_100g': 10}, 100),
          throwsA(isA<TrainerPlanFailure>()));
      expect(() => FoodMacros.forQuantity(food, 0),
          throwsA(isA<TrainerPlanFailure>()));
    });
    test('does not define or estimate a fat value', () {
      expect(food.containsKey('fat_per_100g'), isFalse);
      expect(FoodMacros.forQuantity(food, 100).protein, 31);
    });

    test('aggregates meal values from persisted items and quantities', () {
      final items = [
        {'food': food, 'quantity_grams': 100},
        {'food': food, 'quantity_grams': 50},
      ];
      final totals = FoodMacros.sumItems(items);
      expect(totals.calories, 247.5);
      expect(totals.protein, 46.5);
      expect(totals.carbs, 0);
    });

    test('groups daily totals across saved meals without duplicate items', () {
      final totals = FoodMacros.totalsByWeekday([
        {
          'day_of_week': 1,
          'diet_meal_items': [
            {'food': food, 'quantity_grams': 100},
          ],
        },
        {
          'day_of_week': 1,
          'diet_meal_items': [
            {'food': food, 'quantity_grams': 50},
          ],
        },
        {
          'day_of_week': null,
          'diet_meal_items': [
            {'food': food, 'quantity_grams': 1000},
          ],
        },
      ]);

      expect(totals.keys, [1]);
      expect(totals[1]!.total.calories, 247.5);
      expect(totals[1]!.total.protein, 46.5);
      expect(totals[1]!.total.carbs, 0);
      expect(totals[1]!.incomplete, isFalse);
    });

    test('marks daily totals incomplete when any stored food value is absent',
        () {
      final totals = FoodMacros.totalsByWeekday([
        {
          'day_of_week': 2,
          'diet_meal_items': [
            {'food': food, 'quantity_grams': 100},
            {
              'food': {'calories_per_100g': null},
              'quantity_grams': 25,
            },
          ],
        },
      ]);

      expect(totals[2]!.total.calories, 165);
      expect(totals[2]!.incomplete, isTrue);
    });

    test('reordering is scoped to a supplied parent list and validates indices',
        () {
      expect(TrainerPlanService.reorderedIds(['a', 'b', 'c'], 0, 2),
          ['b', 'c', 'a']);
      expect(() => TrainerPlanService.reorderedIds(['a', 'b'], -1, 0),
          throwsA(isA<TrainerPlanFailure>()));
      expect(() => TrainerPlanService.reorderedIds(['a', 'a'], 0, 1),
          throwsA(isA<TrainerPlanFailure>()));
    });
  });

  group('Migrated exercises schema projection', () {
    test('selects only migrated 00001_initial_schema exercises columns', () {
      expect(
        TrainerPlanService.exerciseColumns,
        'id,name,description,image_url,video_url',
      );
      expect(
        TrainerPlanService.workoutPlanSelect,
        contains('exercise:exercises(id,name,description,image_url,video_url)'),
      );
      for (final legacyColumn in const [
        'muscle_group',
        'thumbnail_url',
        'reps',
        'youtube_url',
        'exercise_images',
      ]) {
        expect(TrainerPlanService.exerciseColumns, isNot(contains(legacyColumn)));
        expect(
          TrainerPlanService.workoutPlanSelect,
          isNot(contains(legacyColumn)),
        );
      }
    });
  });
}

const _storedFood = <String, dynamic>{
  'calories_per_100g': 165,
  'protein_per_100g': 31,
  'carbs_per_100g': 0,
};

Map<String, dynamic> _day(List<Map<String, dynamic>> days, String id) =>
    days.singleWhere((day) => day['id'] == id);

/// In-memory persistence double used to verify mutation/reload sequencing,
/// parent scoping, and computed values without contacting Supabase.
class _ControlledPlanStore {
  final Map<String, String> _planOwners = {'plan-1': 'trainee-1'};
  final Map<String, String> _dietOwners = {'diet-1': 'trainee-1'};
  final List<Map<String, dynamic>> _days = [];
  final List<Map<String, dynamic>> _exercises = [];
  final List<Map<String, dynamic>> _meals = [];
  final List<Map<String, dynamic>> _foodItems = [];
  int reloads = 0;

  Future<void> addDay(
      String traineeId, String planId, String id, int order) async {
    if (_planOwners[planId] != traineeId) {
      throw const TrainerPlanFailure('Wrong trainee or plan.');
    }
    _days.add({
      'id': id,
      'trainee_id': traineeId,
      'workout_plan_id': planId,
      'sort_order': order,
    });
  }

  Future<void> removeDay(String planId, String id) async {
    _days.removeWhere(
        (row) => row['id'] == id && row['workout_plan_id'] == planId);
    _exercises.removeWhere((row) => row['workout_day_id'] == id);
  }

  Future<void> updateDay(
      String planId, String id, int weekday, int order) async {
    final day = _days
        .where((row) => row['id'] == id && row['workout_plan_id'] == planId)
        .firstOrNull;
    if (day == null) throw const TrainerPlanFailure('Wrong day parent.');
    day['day_of_week'] = weekday;
    day['sort_order'] = order;
  }

  Future<void> reorderDays(String planId, List<String> ids) async =>
      _reorder(_days, 'workout_plan_id', planId, ids);

  Future<void> reorderExercises(String dayId, List<String> ids) async =>
      _reorder(_exercises, 'workout_day_id', dayId, ids);

  void _reorder(List<Map<String, dynamic>> rows, String parentKey,
      String parentId, List<String> ids) {
    final children = rows.where((row) => row[parentKey] == parentId).toList();
    if (children.length != ids.length ||
        !children.every((row) => ids.contains(row['id']))) {
      throw const TrainerPlanFailure('Wrong child parent.');
    }
    for (var index = 0; index < ids.length; index++) {
      rows.singleWhere((row) => row['id'] == ids[index])['sort_order'] = index;
    }
  }

  Future<void> addExercise(
      String traineeId, String dayId, String id, int order) async {
    final day = _days.where((row) => row['id'] == dayId).firstOrNull;
    if (day == null || day['trainee_id'] != traineeId) {
      throw const TrainerPlanFailure('Wrong trainee or workout day.');
    }
    _exercises.add({
      'id': id,
      'workout_day_id': dayId,
      'sets': 3,
      'repetitions': 10,
      'sort_order': order,
    });
  }

  Future<void> updateExercise(
      String dayId, String id, int sets, int repetitions) async {
    final row = _exercises
        .where((row) => row['id'] == id && row['workout_day_id'] == dayId)
        .firstOrNull;
    if (row == null) throw const TrainerPlanFailure('Wrong exercise parent.');
    row['sets'] = sets;
    row['repetitions'] = repetitions;
  }

  Future<void> removeExercise(String dayId, String id) async {
    _exercises.removeWhere(
        (row) => row['id'] == id && row['workout_day_id'] == dayId);
  }

  Future<void> addMeal(String traineeId, String planId, String id, int order,
      int weekday) async {
    if (_dietOwners[planId] != traineeId) {
      throw const TrainerPlanFailure('Wrong trainee or nutrition plan.');
    }
    _meals.add({
      'id': id,
      'trainee_id': traineeId,
      'diet_plan_id': planId,
      'sort_order': order,
      'day_of_week': weekday,
    });
  }

  Future<void> reorderMeals(String planId, List<String> ids) async {
    final rows = _meals.where((row) => row['diet_plan_id'] == planId).toList();
    if (rows.length != ids.length ||
        !rows.every((row) => ids.contains(row['id']))) {
      throw const TrainerPlanFailure('Wrong meal parent.');
    }
    for (var i = 0; i < ids.length; i++) {
      _meals.singleWhere((row) => row['id'] == ids[i])['sort_order'] = i;
    }
  }

  Future<void> updateMeal(String planId, String id, String name) async {
    final meal = _meals
        .where((row) => row['id'] == id && row['diet_plan_id'] == planId)
        .firstOrNull;
    if (meal == null) throw const TrainerPlanFailure('Wrong meal parent.');
    meal['name'] = name;
  }

  Future<void> removeMeal(String planId, String id) async {
    _meals
        .removeWhere((row) => row['id'] == id && row['diet_plan_id'] == planId);
    _foodItems.removeWhere((row) => row['meal_id'] == id);
  }

  Future<void> addFood(
      String mealId, String id, double grams, Map<String, dynamic> food) async {
    if (!_meals.any((row) => row['id'] == mealId)) {
      throw const TrainerPlanFailure('Wrong meal parent.');
    }
    if (!grams.isFinite || grams <= 0) {
      throw const TrainerPlanFailure('Quantity must be greater than zero.');
    }
    _foodItems.add({
      'id': id,
      'meal_id': mealId,
      'quantity_grams': grams,
      'food': food,
    });
  }

  Future<void> updateFood(String mealId, String id, double grams) async {
    final item = _foodItems
        .where((row) => row['id'] == id && row['meal_id'] == mealId)
        .firstOrNull;
    if (item == null || !grams.isFinite || grams <= 0) {
      throw const TrainerPlanFailure('Invalid food item or quantity.');
    }
    item['quantity_grams'] = grams;
  }

  Future<void> removeFood(String mealId, String id) async {
    _foodItems
        .removeWhere((row) => row['id'] == id && row['meal_id'] == mealId);
  }

  Future<List<Map<String, dynamic>>> reloadWorkout(String traineeId) async {
    reloads++;
    return _days
        .where((day) => day['trainee_id'] == traineeId)
        .map((day) => {
              ...day,
              'workout_plan_exercises': _exercises
                  .where((row) => row['workout_day_id'] == day['id'])
                  .toList()
                ..sort((a, b) =>
                    (a['sort_order'] as int).compareTo(b['sort_order'] as int)),
            })
        .toList()
      ..sort(
          (a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int));
  }

  Future<List<Map<String, dynamic>>> reloadNutrition(String traineeId) async {
    reloads++;
    return _meals
        .where((meal) => meal['trainee_id'] == traineeId)
        .map((meal) => {
              ...meal,
              'diet_meal_items': _foodItems
                  .where((item) => item['meal_id'] == meal['id'])
                  .toList(),
            })
        .toList()
      ..sort(
          (a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int));
  }
}
