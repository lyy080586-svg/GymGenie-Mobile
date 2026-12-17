import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

class TrainerPlanFailure implements Exception {
  const TrainerPlanFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Serializes a UI mutation, reloads persisted state only after the write
/// succeeds, and rejects a repeated submission while that mutation is pending.
class TrainerPlanMutationRunner {
  final Set<String> _pendingKeys = {};

  Future<T> run<T>(String key, Future<T> Function() mutation,
      Future<void> Function() reload) async {
    if (!_pendingKeys.add(key)) {
      throw const TrainerPlanFailure('This change is already being saved.');
    }
    try {
      try {
        final result = await mutation();
        await reload();
        return result;
      } catch (_) {
        // A transport error may arrive after the backend committed a write.
        // Reload to reconcile the screen, but retain the original failure.
        try {
          await reload();
        } catch (_) {}
        rethrow;
      }
    } finally {
      _pendingKeys.remove(key);
    }
  }
}

class FoodMacros {
  const FoodMacros(
      {required this.calories, required this.protein, required this.carbs});
  final double calories;
  final double protein;
  final double carbs;
  FoodMacros operator +(FoodMacros other) => FoodMacros(
        calories: calories + other.calories,
        protein: protein + other.protein,
        carbs: carbs + other.carbs,
      );
  static FoodMacros forQuantity(Map<String, dynamic> food, double grams) {
    if (grams <= 0 || !grams.isFinite) {
      throw const TrainerPlanFailure('Quantity must be greater than zero.');
    }
    const fields = ['calories_per_100g', 'protein_per_100g', 'carbs_per_100g'];
    final values = fields.map((field) => food[field]).toList();
    if (values
        .any((value) => value == null || num.tryParse('$value') == null)) {
      throw const TrainerPlanFailure(
          'Nutrition data is missing for this food.');
    }
    final factor = grams / 100;
    return FoodMacros(
      calories: (double.parse('${values[0]}') * factor),
      protein: (double.parse('${values[1]}') * factor),
      carbs: (double.parse('${values[2]}') * factor),
    );
  }

  static FoodMacros sumItems(Iterable<Map<String, dynamic>> items) {
    var total = const FoodMacros(calories: 0, protein: 0, carbs: 0);
    for (final item in items) {
      total += forQuantity(
        Map<String, dynamic>.from(item['food'] as Map),
        (item['quantity_grams'] as num).toDouble(),
      );
    }
    return total;
  }

  static Map<int, DailyFoodMacros> totalsByWeekday(
      Iterable<Map<String, dynamic>> meals) {
    final totals = <int, DailyFoodMacros>{};
    for (final meal in meals) {
      final rawDay = meal['day_of_week'];
      if (rawDay is! num) continue;
      final day = rawDay.toInt();
      if (day < 0 || day > 6) continue;
      final result = totals.putIfAbsent(day, DailyFoodMacros.new);
      for (final item in (meal['diet_meal_items'] as List? ?? const [])) {
        try {
          result.total += forQuantity(
            Map<String, dynamic>.from(item['food'] as Map),
            (item['quantity_grams'] as num).toDouble(),
          );
        } on Object {
          result.incomplete = true;
        }
      }
    }
    return totals;
  }
}

class DailyFoodMacros {
  FoodMacros total = const FoodMacros(calories: 0, protein: 0, carbs: 0);
  bool incomplete = false;
}

class TrainerPlanService {
  const TrainerPlanService(this.client);
  final SupabaseClient client;

  /// Migrated `public.exercises` columns shared with GymGenie-Web
  /// (`00001_initial_schema.sql`).
  static const String exerciseColumns =
      'id,name,description,image_url,video_url';

  /// Nested PostgREST projection for trainer workout plan reads.
  static const String workoutPlanSelect =
      'id,trainee_id,trainer_id,name,duration_type,is_active,start_date,'
      'end_date,created_at,workout_days(id,workout_plan_id,day_of_week,name,'
      'sort_order,workout_plan_exercises(id,workout_day_id,exercise_id,sets,'
      'repetitions,sort_order,notes,exercise:exercises($exerciseColumns)))';

  /// Normalizes Arabic-Indic (`٠-٩`), Eastern Arabic-Indic (`۰-۹`), and Arabic
  /// decimal separator (`٫`) digits to ASCII so numeric inputs work in Arabic.
  static String normalizeNumericInput(String raw) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const easternArabic = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (final rune in raw.trim().runes) {
      final ch = String.fromCharCode(rune);
      final idxArabic = arabicIndic.indexOf(ch);
      if (idxArabic >= 0) {
        buffer.write(idxArabic);
        continue;
      }
      final idxEastern = easternArabic.indexOf(ch);
      if (idxEastern >= 0) {
        buffer.write(idxEastern);
        continue;
      }
      if (ch == '٫' || ch == ',') {
        buffer.write('.');
        continue;
      }
      buffer.write(ch);
    }
    return buffer.toString();
  }

  static int? parseNormalizedInt(String raw) =>
      int.tryParse(normalizeNumericInput(raw));

  static double? parseNormalizedDouble(String raw) =>
      double.tryParse(normalizeNumericInput(raw));

  static List<String> reorderedIds(List<String> ids, int from, int to) {
    if (ids.toSet().length != ids.length ||
        from < 0 ||
        from >= ids.length ||
        to < 0 ||
        to >= ids.length) {
      throw const TrainerPlanFailure('The requested order is invalid.');
    }
    final result = [...ids];
    final moved = result.removeAt(from);
    result.insert(to, moved);
    return result;
  }

  String get _trainerId {
    final user = client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const TrainerPlanFailure('Sign in as a trainer.');
    }
    return user.id;
  }

  Future<void> requireAssigned(String traineeId) async {
    final row = await client
        .from('trainer_assignments')
        .select('id')
        .eq('trainer_id', _trainerId)
        .eq('trainee_id', traineeId)
        .eq('is_active', true)
        .maybeSingle();
    if (row == null) {
      throw const TrainerPlanFailure(
          'This trainee is not actively assigned to you.');
    }
  }

  Future<List<Map<String, dynamic>>> assignedTrainees() async {
    final assignments = await client
        .from('trainer_assignments')
        .select('trainee_id')
        .eq('trainer_id', _trainerId)
        .eq('is_active', true);
    final ids = (assignments as List)
        .map((row) => row['trainee_id'] as String)
        .toList();
    if (ids.isEmpty) {
      return [];
    }
    final rows = await client
        .from('profiles')
        .select('id,full_name,email,avatar_url,is_active')
        .inFilter('id', ids)
        .order('full_name');
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Resolves a single assigned active trainee by ID (used when deep-linking
  /// directly to `/trainer/trainees/:traineeId`). Returns `null` if the
  /// trainee is not actively assigned to this trainer, is inactive, or does
  /// not exist.
  Future<Map<String, dynamic>?> assignedTraineeById(String traineeId) async {
    final cleanId = traineeId.trim();
    if (cleanId.isEmpty) return null;
    final assignment = await client
        .from('trainer_assignments')
        .select('id')
        .eq('trainer_id', _trainerId)
        .eq('trainee_id', cleanId)
        .eq('is_active', true)
        .maybeSingle();
    if (assignment == null) return null;

    final profile = await client
        .from('profiles')
        .select('id,full_name,email,avatar_url,is_active')
        .eq('id', cleanId)
        .maybeSingle();
    if (profile == null || profile['is_active'] != true) return null;
    return Map<String, dynamic>.from(profile);
  }

  /// Fetches which listed trainees currently have at least one active workout
  /// plan and/or active nutrition plan using exactly ONE batched query per
  /// plan type (zero N+1 queries).
  Future<({Set<String> workoutTraineeIds, Set<String> nutritionTraineeIds})>
      activePlanTraineeIds(List<String> traineeIds) async {
    final ids = traineeIds.where((id) => id.trim().isNotEmpty).toSet().toList();
    if (ids.isEmpty) {
      return (
        workoutTraineeIds: const <String>{},
        nutritionTraineeIds: const <String>{},
      );
    }

    final results = await Future.wait<List<dynamic>>([
      client
          .from('workout_plans')
          .select('trainee_id')
          .eq('trainer_id', _trainerId)
          .inFilter('trainee_id', ids)
          .eq('is_active', true),
      client
          .from('diet_plans')
          .select('trainee_id')
          .eq('trainer_id', _trainerId)
          .inFilter('trainee_id', ids)
          .eq('is_active', true),
    ]);

    final workoutIds = results[0]
        .whereType<Map>()
        .map((row) => row['trainee_id'] as String?)
        .whereType<String>()
        .toSet();
    final nutritionIds = results[1]
        .whereType<Map>()
        .map((row) => row['trainee_id'] as String?)
        .whereType<String>()
        .toSet();

    return (
      workoutTraineeIds: workoutIds,
      nutritionTraineeIds: nutritionIds,
    );
  }

  Future<List<Map<String, dynamic>>> workoutPlans(String traineeId) async {
    await requireAssigned(traineeId);
    final rows = await client
        .from('workout_plans')
        .select(workoutPlanSelect)
        .eq('trainee_id', traineeId)
        .eq('trainer_id', _trainerId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> saveWorkoutPlan(
      {String? id,
      required String traineeId,
      required String name,
      required String durationType,
      DateTime? start,
      DateTime? end}) async {
    await requireAssigned(traineeId);
    validatePlan(name, durationType, start, end);
    final payload = {
      'name': name.trim(),
      'duration_type': durationType,
      'start_date': _date(start),
      'end_date': _date(end)
    };
    if (id == null) {
      return await client
          .from('workout_plans')
          .insert({
            ...payload,
            'trainee_id': traineeId,
            'trainer_id': _trainerId,
            'is_active': true
          })
          .select(
              'id,trainee_id,trainer_id,name,duration_type,is_active,start_date,end_date')
          .single();
    }
    final rows = await client
        .from('workout_plans')
        .update(payload)
        .eq('id', id)
        .eq('trainee_id', traineeId)
        .eq('trainer_id', _trainerId)
        .select(
            'id,trainee_id,trainer_id,name,duration_type,is_active,start_date,end_date');
    if ((rows as List).length != 1) {
      throw const TrainerPlanFailure('Plan update was not confirmed.');
    }
    return Map<String, dynamic>.from(rows.first);
  }

  Future<void> saveWorkoutDay(
      {String? id,
      required String planId,
      required int weekday,
      String? name,
      required int order}) async {
    validateWeekday(weekday);
    final plan = await client
        .from('workout_plans')
        .select('id,trainee_id')
        .eq('id', planId)
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Workout plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final payload = {
      'day_of_week': weekday,
      'name': name?.trim().isEmpty == true ? null : name?.trim(),
      'sort_order': order
    };
    if (id == null) {
      await client
          .from('workout_days')
          .insert({...payload, 'workout_plan_id': planId});
    } else {
      final rows = await client
          .from('workout_days')
          .update(payload)
          .eq('id', id)
          .eq('workout_plan_id', planId)
          .select('id');
      if ((rows as List).length != 1) {
        throw const TrainerPlanFailure('Workout day update was not confirmed.');
      }
    }
  }

  Future<void> removeWorkoutDay(String id, String planId) async {
    final plan = await client
        .from('workout_plans')
        .select('id,trainee_id')
        .eq('id', planId)
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Workout plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    await client
        .from('workout_days')
        .delete()
        .eq('id', id)
        .eq('workout_plan_id', planId);
  }

  Future<void> reorderWorkoutDays(
      String planId, List<String> orderedIds) async {
    final plan = await client
        .from('workout_plans')
        .select('trainee_id')
        .eq('id', planId)
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Workout plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final rows = await client
        .from('workout_days')
        .select('id')
        .eq('workout_plan_id', planId)
        .order('sort_order');
    final current = List<Map<String, dynamic>>.from(rows)
        .map((e) => e['id'] as String)
        .toSet();
    if (current.length != orderedIds.length ||
        !current.containsAll(orderedIds.toSet())) {
      throw const TrainerPlanFailure(
          'Workout day order does not match this plan.');
    }
    for (var i = 0; i < orderedIds.length; i++) {
      final changed = await client
          .from('workout_days')
          .update({'sort_order': i})
          .eq('id', orderedIds[i])
          .eq('workout_plan_id', planId)
          .select('id');
      if ((changed as List).length != 1) {
        throw const TrainerPlanFailure(
            'Workout day order was not fully saved.');
      }
    }
  }

  Future<void> reorderWorkoutExercises(
      String dayId, List<String> orderedIds) async {
    final day = await client
        .from('workout_days')
        .select('workout_plan_id')
        .eq('id', dayId)
        .maybeSingle();
    if (day == null) {
      throw const TrainerPlanFailure('Workout day is unavailable.');
    }
    final plan = await client
        .from('workout_plans')
        .select('trainee_id')
        .eq('id', day['workout_plan_id'])
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Workout plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final rows = await client
        .from('workout_plan_exercises')
        .select('id')
        .eq('workout_day_id', dayId)
        .order('sort_order');
    final current = List<Map<String, dynamic>>.from(rows)
        .map((e) => e['id'] as String)
        .toSet();
    if (current.length != orderedIds.length ||
        !current.containsAll(orderedIds.toSet())) {
      throw const TrainerPlanFailure('Exercise order does not match this day.');
    }
    for (var i = 0; i < orderedIds.length; i++) {
      final changed = await client
          .from('workout_plan_exercises')
          .update({'sort_order': i})
          .eq('id', orderedIds[i])
          .eq('workout_day_id', dayId)
          .select('id');
      if ((changed as List).length != 1) {
        throw const TrainerPlanFailure('Exercise order was not fully saved.');
      }
    }
  }

  Future<void> saveWorkoutExercise(
      {String? id,
      required String dayId,
      required String exerciseId,
      required int sets,
      required int reps,
      required int order,
      String? instructions}) async {
    validateExercise(sets, reps);
    final row = await client
        .from('workout_days')
        .select('workout_plan_id')
        .eq('id', dayId)
        .maybeSingle();
    if (row == null) {
      throw const TrainerPlanFailure('Workout day is unavailable.');
    }
    final plan = await client
        .from('workout_plans')
        .select('id,trainee_id')
        .eq('id', row['workout_plan_id'])
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Workout plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final payload = {
      'exercise_id': exerciseId,
      'sets': sets,
      'repetitions': reps,
      'sort_order': order,
      'notes':
          instructions?.trim().isEmpty == true ? null : instructions?.trim()
    };
    if (id == null) {
      await client
          .from('workout_plan_exercises')
          .insert({...payload, 'workout_day_id': dayId});
    } else {
      final rows = await client
          .from('workout_plan_exercises')
          .update(payload)
          .eq('id', id)
          .eq('workout_day_id', dayId)
          .select('id');
      if ((rows as List).length != 1) {
        throw const TrainerPlanFailure('Exercise update was not confirmed.');
      }
    }
  }

  Future<void> removeWorkoutExercise(String id, String dayId) async {
    final day = await client
        .from('workout_days')
        .select('workout_plan_id')
        .eq('id', dayId)
        .maybeSingle();
    if (day == null) {
      throw const TrainerPlanFailure('Workout day is unavailable.');
    }
    final plan = await client
        .from('workout_plans')
        .select('id,trainee_id')
        .eq('id', day['workout_plan_id'])
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Workout plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final rows = await client
        .from('workout_plan_exercises')
        .delete()
        .eq('id', id)
        .eq('workout_day_id', dayId)
        .select('id');
    if ((rows as List).length != 1) {
      throw const TrainerPlanFailure('Exercise removal was not confirmed.');
    }
  }

  Future<List<Map<String, dynamic>>> searchFoods(String query) async {
    final rows = await client
        .from('foods')
        .select('id,name,calories_per_100g,protein_per_100g,carbs_per_100g')
        .ilike('name', '%${query.trim()}%')
        .order('name')
        .limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> nutritionPlans(String traineeId) async {
    await requireAssigned(traineeId);
    final rows = await client
        .from('diet_plans')
        .select(
            'id,trainee_id,trainer_id,name,daily_calorie_target,daily_protein_target,daily_carbs_target,is_active,start_date,end_date,created_at,diet_plan_meals(id,diet_plan_id,name,sort_order,day_of_week,diet_meal_items(id,meal_id,food_id,quantity_grams,sort_order,food:foods(id,name,calories_per_100g,protein_per_100g,carbs_per_100g)))')
        .eq('trainee_id', traineeId)
        .eq('trainer_id', _trainerId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> saveNutritionPlan(
      {String? id,
      required String traineeId,
      required String name,
      DateTime? start,
      DateTime? end,
      double? calories,
      double? protein,
      double? carbs}) async {
    await requireAssigned(traineeId);
    validatePlan(name, 'weekly', start, end);
    final payload = {
      'name': name.trim(),
      'start_date': _date(start),
      'end_date': _date(end),
      'daily_calorie_target': calories,
      'daily_protein_target': protein,
      'daily_carbs_target': carbs
    };
    if (id == null) {
      return await client
          .from('diet_plans')
          .insert({
            ...payload,
            'trainee_id': traineeId,
            'trainer_id': _trainerId,
            'is_active': true
          })
          .select(
              'id,trainee_id,trainer_id,name,daily_calorie_target,daily_protein_target,daily_carbs_target,is_active,start_date,end_date')
          .single();
    }
    final rows = await client
        .from('diet_plans')
        .update(payload)
        .eq('id', id)
        .eq('trainee_id', traineeId)
        .eq('trainer_id', _trainerId)
        .select(
            'id,trainee_id,trainer_id,name,daily_calorie_target,daily_protein_target,daily_carbs_target,is_active,start_date,end_date');
    if ((rows as List).length != 1) {
      throw const TrainerPlanFailure(
          'Nutrition plan update was not confirmed.');
    }
    return Map<String, dynamic>.from(rows.first);
  }

  Future<void> saveMeal(
      {String? id,
      required String planId,
      required String name,
      required int order,
      int? weekday}) async {
    if (name.trim().isEmpty) {
      throw const TrainerPlanFailure('Meal name is required.');
    }
    if (weekday != null) {
      validateWeekday(weekday);
    }
    final plan = await client
        .from('diet_plans')
        .select('id,trainee_id')
        .eq('id', planId)
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Nutrition plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final payload = {
      'name': name.trim(),
      'sort_order': order,
      'day_of_week': weekday
    };
    if (id == null) {
      await client
          .from('diet_plan_meals')
          .insert({...payload, 'diet_plan_id': planId});
    } else {
      final rows = await client
          .from('diet_plan_meals')
          .update(payload)
          .eq('id', id)
          .eq('diet_plan_id', planId)
          .select('id');
      if ((rows as List).length != 1) {
        throw const TrainerPlanFailure('Meal update was not confirmed.');
      }
    }
  }

  Future<void> removeMeal(String id, String planId) async {
    final plan = await client
        .from('diet_plans')
        .select('id,trainee_id')
        .eq('id', planId)
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Nutrition plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final rows = await client
        .from('diet_plan_meals')
        .delete()
        .eq('id', id)
        .eq('diet_plan_id', planId)
        .select('id');
    if ((rows as List).length != 1) {
      throw const TrainerPlanFailure('Meal removal was not confirmed.');
    }
  }

  Future<void> reorderMeals(String planId, List<String> orderedIds) async {
    final plan = await client
        .from('diet_plans')
        .select('trainee_id')
        .eq('id', planId)
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Nutrition plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final rows = await client
        .from('diet_plan_meals')
        .select('id')
        .eq('diet_plan_id', planId)
        .order('sort_order');
    final current = List<Map<String, dynamic>>.from(rows)
        .map((e) => e['id'] as String)
        .toSet();
    if (current.length != orderedIds.length ||
        !current.containsAll(orderedIds.toSet())) {
      throw const TrainerPlanFailure('Meal order does not match this plan.');
    }
    for (var i = 0; i < orderedIds.length; i++) {
      final changed = await client
          .from('diet_plan_meals')
          .update({'sort_order': i})
          .eq('id', orderedIds[i])
          .eq('diet_plan_id', planId)
          .select('id');
      if ((changed as List).length != 1) {
        throw const TrainerPlanFailure('Meal order was not fully saved.');
      }
    }
  }

  Future<void> saveMealFood(
      {String? id,
      required String mealId,
      required String foodId,
      required double grams,
      required int order}) async {
    if (!grams.isFinite || grams <= 0) {
      throw const TrainerPlanFailure('Quantity must be greater than zero.');
    }
    final meal = await client
        .from('diet_plan_meals')
        .select('diet_plan_id')
        .eq('id', mealId)
        .maybeSingle();
    if (meal == null) {
      throw const TrainerPlanFailure('Meal is unavailable.');
    }
    final plan = await client
        .from('diet_plans')
        .select('id,trainee_id')
        .eq('id', meal['diet_plan_id'])
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Nutrition plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final payload = {
      'food_id': foodId,
      'quantity_grams': grams,
      'sort_order': order
    };
    if (id == null) {
      await client
          .from('diet_meal_items')
          .insert({...payload, 'meal_id': mealId});
    } else {
      final rows = await client
          .from('diet_meal_items')
          .update(payload)
          .eq('id', id)
          .eq('meal_id', mealId)
          .select('id');
      if ((rows as List).length != 1) {
        throw const TrainerPlanFailure(
            'Food quantity update was not confirmed.');
      }
    }
  }

  Future<void> removeMealFood(String id, String mealId) async {
    final meal = await client
        .from('diet_plan_meals')
        .select('diet_plan_id')
        .eq('id', mealId)
        .maybeSingle();
    if (meal == null) {
      throw const TrainerPlanFailure('Meal is unavailable.');
    }
    final plan = await client
        .from('diet_plans')
        .select('id,trainee_id')
        .eq('id', meal['diet_plan_id'])
        .eq('trainer_id', _trainerId)
        .maybeSingle();
    if (plan == null) {
      throw const TrainerPlanFailure('Nutrition plan is unavailable.');
    }
    await requireAssigned(plan['trainee_id'] as String);
    final rows = await client
        .from('diet_meal_items')
        .delete()
        .eq('id', id)
        .eq('meal_id', mealId)
        .select('id');
    if ((rows as List).length != 1) {
      throw const TrainerPlanFailure('Food item removal was not confirmed.');
    }
  }

  Future<List<Map<String, dynamic>>> searchExercises(String query) async {
    final rows = await client
        .from('exercises')
        .select(exerciseColumns)
        .ilike('name', '%${query.trim()}%')
        .order('name')
        .limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  static void validatePlan(
      String name, String duration, DateTime? start, DateTime? end) {
    if (name.trim().isEmpty) {
      throw const TrainerPlanFailure('Plan name is required.');
    }
    if (duration != 'weekly' && duration != 'monthly') {
      throw const TrainerPlanFailure('Select a supported plan duration.');
    }
    if (start != null && end != null && end.isBefore(start)) {
      throw const TrainerPlanFailure(
          'End date must be on or after the start date.');
    }
  }

  static void validateWeekday(int day) {
    if (day < 0 || day > 6) {
      throw const TrainerPlanFailure('Select a valid day of the week.');
    }
  }

  static void validateExercise(int sets, int reps) {
    if (sets < 1 || reps < 1) {
      throw const TrainerPlanFailure(
          'Sets and repetitions must be at least one.');
    }
  }

  static String? _date(DateTime? value) => value == null
      ? null
      : '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}

final trainerPlanServiceProvider = Provider<TrainerPlanService>((ref) {
  watchSessionUserId(ref);
  return TrainerPlanService(ref.watch(supabaseClientProvider));
});
