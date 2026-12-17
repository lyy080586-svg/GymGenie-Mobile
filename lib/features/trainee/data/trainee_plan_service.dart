import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

class TraineePlanFailure implements Exception {
  const TraineePlanFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract interface class TraineePlansReader {
  Future<List<Map<String, dynamic>>> workoutPlans();
  Future<List<Map<String, dynamic>>> nutritionPlans();
}

/// Read-only plan queries scoped to the authenticated trainee. The ID is never
/// accepted from presentation code; deployed RLS remains authoritative.
class TraineePlanService implements TraineePlansReader {
  TraineePlanService(this._client, {TraineePlanQueryExecutor? queryExecutor})
      : _queryExecutor =
            queryExecutor ?? SupabaseTraineePlanQueryExecutor(_client);

  final SupabaseClient _client;
  final TraineePlanQueryExecutor _queryExecutor;

  String get _traineeId {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const TraineePlanFailure('Sign in as a trainee.');
    }
    return user.id;
  }

  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async {
    final rows = await _queryExecutor.fetchPlans(
      table: 'workout_plans',
      columns:
          'id,trainee_id,trainer_id,name,duration_type,is_active,start_date,end_date,created_at,workout_days(id,workout_plan_id,day_of_week,name,sort_order,workout_plan_exercises(id,workout_day_id,exercise_id,sets,repetitions,sort_order,notes,exercise:exercises(id,name,description,image_url,video_url)))',
      traineeId: _traineeId,
    );
    final plans = List<Map<String, dynamic>>.from(rows);
    for (final plan in plans) {
      final days = _orderedChildren(plan['workout_days']);
      for (final day in days) {
        day['workout_plan_exercises'] =
            _orderedChildren(day['workout_plan_exercises']);
      }
      plan['workout_days'] = days;
    }
    return plans;
  }

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async {
    final rows = await _queryExecutor.fetchPlans(
      table: 'diet_plans',
      columns:
          'id,trainee_id,trainer_id,name,daily_calorie_target,daily_protein_target,daily_carbs_target,is_active,start_date,end_date,created_at,diet_plan_meals(id,diet_plan_id,name,sort_order,day_of_week,diet_meal_items(id,meal_id,food_id,quantity_grams,sort_order,food:foods(id,name,description,image_url,calories_per_100g,protein_per_100g,carbs_per_100g)))',
      traineeId: _traineeId,
    );
    final plans = List<Map<String, dynamic>>.from(rows);
    for (final plan in plans) {
      final meals = _orderedChildren(plan['diet_plan_meals']);
      for (final meal in meals) {
        meal['diet_meal_items'] = _orderedChildren(meal['diet_meal_items']);
      }
      plan['diet_plan_meals'] = meals;
    }
    return plans;
  }

  static List<Map<String, dynamic>> _orderedChildren(Object? rows) {
    final children = List<Map<String, dynamic>>.from(rows as List? ?? const []);
    children.sort((a, b) => ((a['sort_order'] as num?)?.toInt() ?? 0)
        .compareTo((b['sort_order'] as num?)?.toInt() ?? 0));
    return children;
  }

  static Map<String, num>? macros(Map<String, dynamic> food, num? grams) {
    if (grams == null || grams <= 0) return null;
    final calories = num.tryParse('${food['calories_per_100g'] ?? ''}');
    final protein = num.tryParse('${food['protein_per_100g'] ?? ''}');
    final carbs = num.tryParse('${food['carbs_per_100g'] ?? ''}');
    if (calories == null || protein == null || carbs == null) return null;
    final factor = grams / 100;
    return {
      'calories': calories * factor,
      'protein': protein * factor,
      'carbs': carbs * factor,
    };
  }
}

abstract interface class TraineePlanQueryExecutor {
  Future<List<Map<String, dynamic>>> fetchPlans({
    required String table,
    required String columns,
    required String traineeId,
  });
}

class SupabaseTraineePlanQueryExecutor implements TraineePlanQueryExecutor {
  const SupabaseTraineePlanQueryExecutor(this._client);
  final SupabaseClient _client;

  @override
  Future<List<Map<String, dynamic>>> fetchPlans({
    required String table,
    required String columns,
    required String traineeId,
  }) async {
    final rows = await _client
        .from(table)
        .select(columns)
        .eq('trainee_id', traineeId)
        .eq('is_active', true)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
}

final traineePlansReaderProvider = Provider<TraineePlansReader>((ref) {
  watchSessionUserId(ref);
  return TraineePlanService(ref.watch(supabaseClientProvider));
});
