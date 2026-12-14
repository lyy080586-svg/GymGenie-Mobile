import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';

class _Client extends Mock implements SupabaseClient {}

class _Auth extends Mock implements GoTrueClient {}

class _User extends Mock implements User {}

class _Executor implements TraineePlanQueryExecutor {
  final calls = <({String table, String traineeId, String columns})>[];
  Object? failure;
  Map<String, List<Map<String, dynamic>>> results = {};

  @override
  Future<List<Map<String, dynamic>>> fetchPlans({
    required String table,
    required String columns,
    required String traineeId,
  }) async {
    calls.add((table: table, traineeId: traineeId, columns: columns));
    if (failure case final error?) throw error;
    return results[table] ?? [];
  }
}

void main() {
  const traineeId = 'authenticated-trainee';
  late _Client client;
  late _Auth auth;
  late _User user;
  late _Executor executor;
  late TraineePlanService service;

  setUp(() {
    client = _Client();
    auth = _Auth();
    user = _User();
    executor = _Executor();
    when(() => client.auth).thenReturn(auth);
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.id).thenReturn(traineeId);
    when(() => user.isAnonymous).thenReturn(false);
    service = TraineePlanService(client, queryExecutor: executor);
  });

  test('both plan queries use only the authenticated user ID', () async {
    await service.workoutPlans();
    await service.nutritionPlans();

    expect(executor.calls.map((call) => call.table),
        ['workout_plans', 'diet_plans']);
    expect(
        executor.calls.map((call) => call.traineeId), [traineeId, traineeId]);
    expect(executor.calls.every((call) => call.columns.contains('trainee_id')),
        isTrue);
    final workoutColumns = executor.calls.first.columns;
    expect(
      workoutColumns,
      contains('exercise:exercises(id,name,description,image_url,video_url)'),
    );
    expect(workoutColumns, contains('notes'));
    expect(workoutColumns, isNot(contains('instructions')));
    expect(workoutColumns, isNot(contains('tips')));
    expect(workoutColumns, isNot(contains('thumbnail_url')));
  });

  test('the service API does not accept a trainee ID from presentation code',
      () {
    expect(
      () => Function.apply(service.workoutPlans, ['another-trainee']),
      throwsA(isA<NoSuchMethodError>()),
    );
    expect(
      () => Function.apply(service.nutritionPlans, ['another-trainee']),
      throwsA(isA<NoSuchMethodError>()),
    );
  });

  test('missing authentication fails without issuing a query', () async {
    when(() => auth.currentUser).thenReturn(null);
    await expectLater(
        service.workoutPlans(), throwsA(isA<TraineePlanFailure>()));
    expect(executor.calls, isEmpty);
  });

  test('backend query errors propagate to the caller', () async {
    executor.failure = StateError('network unavailable');
    await expectLater(service.nutritionPlans(), throwsA(isA<StateError>()));
  });

  test('workout day and exercise ordering follows saved sort_order', () async {
    executor.results['workout_plans'] = [
      {
        'workout_days': [
          {
            'sort_order': 9,
            'name': 'Later day',
            'workout_plan_exercises': [
              {'sort_order': 5, 'exercise_id': 'later'},
              {'sort_order': 1, 'exercise_id': 'first'},
            ],
          },
          {
            'sort_order': 2,
            'name': 'First day',
            'workout_plan_exercises': [],
          },
        ],
      }
    ];
    final plan = (await service.workoutPlans()).single;
    final days = plan['workout_days'] as List;
    expect(days.map((day) => day['name']), ['First day', 'Later day']);
    expect(
        (days[1]['workout_plan_exercises'] as List)
            .map((exercise) => exercise['exercise_id']),
        ['first', 'later']);
  });

  test('meal and food item ordering follows saved sort_order', () async {
    executor.results['diet_plans'] = [
      {
        'diet_plan_meals': [
          {
            'sort_order': 8,
            'name': 'Dinner',
            'diet_meal_items': [
              {'sort_order': 4, 'food_id': 'second'},
              {'sort_order': 0, 'food_id': 'first'},
            ],
          },
          {'sort_order': 1, 'name': 'Breakfast', 'diet_meal_items': []},
        ],
      }
    ];
    final plan = (await service.nutritionPlans()).single;
    final meals = plan['diet_plan_meals'] as List;
    expect(meals.map((meal) => meal['name']), ['Breakfast', 'Dinner']);
    expect((meals[1]['diet_meal_items'] as List).map((item) => item['food_id']),
        ['first', 'second']);
  });

  test('scales actual stored per-100g values by the assigned quantity', () {
    expect(
        TraineePlanService.macros({
          'calories_per_100g': 200,
          'protein_per_100g': 10,
          'carbs_per_100g': 30,
        }, 150),
        {'calories': 300, 'protein': 15, 'carbs': 45});
  });

  test('missing values and invalid quantities remain incomplete', () {
    expect(
        TraineePlanService.macros({
          'calories_per_100g': 100,
          'protein_per_100g': null,
          'carbs_per_100g': 20,
        }, 100),
        isNull);
    expect(
        TraineePlanService.macros({
          'calories_per_100g': 100,
          'protein_per_100g': 10,
          'carbs_per_100g': 20,
        }, null),
        isNull);
  });

  test('empty query results are returned as empty lists', () async {
    expect(await service.workoutPlans(), isEmpty);
    expect(await service.nutritionPlans(), isEmpty);
  });
}
