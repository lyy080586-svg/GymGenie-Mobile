library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/config/env_config.dart';
import 'package:gym_genie/features/ai_module/data/engines/diet_engine.dart';
import 'package:gym_genie/features/ai_module/data/engines/workout_engine.dart';
import 'package:gym_genie/features/ai_module/data/services/food_parser_service.dart';
import 'package:gym_genie/features/ai_module/domain/entities/meal_nutrition.dart';
import 'package:gym_genie/features/ai_module/domain/entities/workout_plan.dart';
import 'package:gym_genie/features/ai_module/domain/usecases/analyze_meal_usecase.dart';
import 'package:gym_genie/features/ai_module/domain/usecases/generate_workout_usecase.dart';
import 'package:gym_genie/features/ai_module/local_fallback_parser.dart';
import 'package:gym_genie/features/ai_module/local_nutrition_reference.dart';

final localNutritionReferenceProvider =
    Provider<LocalNutritionReference>((ref) {
  ref.keepAlive();
  return LocalNutritionReference();
});

final dietEngineProvider = Provider<DietEngine>((ref) {
  ref.keepAlive();
  return DietEngine(
    nutritionReference: ref.watch(localNutritionReferenceProvider),
  );
});

final foodParserServiceProvider = Provider<FoodParserService>((ref) {
  ref.keepAlive();

  // Reads from flutter_dotenv (.env) at runtime — not compile-time (B3 fix).
  return FoodParserService(
    endpoint: Uri.parse(EnvConfig.foodParserUrl),
    apiKey: EnvConfig.foodParserApiKey,
    fallbackParser: const LocalFallbackParser(),
  );
});

final analyzeMealUseCaseProvider = Provider<AnalyzeMealUseCase>((ref) {
  ref.keepAlive();
  return AnalyzeMealUseCase(
    foodParserService: ref.watch(foodParserServiceProvider),
    dietEngine: ref.watch(dietEngineProvider),
  );
});

final workoutEngineProvider = Provider<IWorkoutEngine>((ref) {
  ref.keepAlive();
  return const WorkoutEngineImpl();
});

final generateWorkoutUseCaseProvider = Provider<GenerateWorkoutUseCase>((ref) {
  ref.keepAlive();
  return GenerateWorkoutUseCase(
    workoutEngine: ref.watch(workoutEngineProvider),
  );
});

final workoutGeneratorNotifierProvider =
    AsyncNotifierProvider<WorkoutGeneratorNotifier, WorkoutPlan>(
  WorkoutGeneratorNotifier.new,
);

final mealAnalyzerNotifierProvider =
    AsyncNotifierProvider<MealAnalyzerNotifier, MealAnalysisResult>(
  MealAnalyzerNotifier.new,
);

final mealSummaryProvider = Provider<MealSummary>((ref) {
  ref.keepAlive();

  final mealState = ref.watch(mealAnalyzerNotifierProvider);
  return mealState.maybeWhen(
    data: (result) => MealSummary.fromMeals(result.meals),
    orElse: () => MealSummary.zero,
  );
});

class WorkoutGeneratorNotifier extends AsyncNotifier<WorkoutPlan> {
  late GenerateWorkoutUseCase _generateWorkoutUseCase;
  _WorkoutInputs? _lastInputs;

  @override
  WorkoutPlan build() {
    ref.keepAlive();
    _generateWorkoutUseCase = ref.watch(generateWorkoutUseCaseProvider);
    return _emptyWorkoutPlan;
  }

  Future<void> generateWorkout(
    WorkoutGoal goal,
    WorkoutLevel level,
  ) async {
    _lastInputs = _WorkoutInputs(goal: goal, level: level);
    state = const AsyncLoading<WorkoutPlan>();
    state = await AsyncValue.guard(
      () async => _generateWorkoutUseCase.execute(goal: goal, level: level),
    );
  }

  Future<void> retryLast() async {
    final inputs = _lastInputs ??
        const _WorkoutInputs(
          goal: WorkoutGoal.muscleGain,
          level: WorkoutLevel.beginner,
        );

    await generateWorkout(inputs.goal, inputs.level);
  }
}

class MealAnalyzerNotifier extends AsyncNotifier<MealAnalysisResult> {
  late AnalyzeMealUseCase _analyzeMealUseCase;
  String? _lastInput;

  @override
  MealAnalysisResult build() {
    ref.keepAlive();
    _analyzeMealUseCase = ref.watch(analyzeMealUseCaseProvider);
    return const MealAnalysisResult(meals: []);
  }

  Future<void> analyzeMeal(String text) async {
    final mealText = text.trim();
    if (mealText.isEmpty) {
      state = AsyncError<MealAnalysisResult>(
        ArgumentError.value(text, 'mealText', 'Meal text cannot be empty.'),
        StackTrace.current,
      );
      return;
    }

    _lastInput = mealText;
    state = const AsyncLoading<MealAnalysisResult>();
    state = await AsyncValue.guard(
      () async => _analyzeMealUseCase.execute(mealText),
    );
  }

  Future<void> retryLast() async {
    final mealText = _lastInput;
    if (mealText == null || mealText.isEmpty) {
      return;
    }

    await analyzeMeal(mealText);
  }
}

class MealSummary {
  const MealSummary({
    required this.totalCalories,
    required this.totalProtein,
    required this.totalCarbs,
    required this.totalFats,
  });

  static const zero = MealSummary(
    totalCalories: 0.0,
    totalProtein: 0.0,
    totalCarbs: 0.0,
    totalFats: 0.0,
  );

  final double totalCalories;
  final double totalProtein;
  final double totalCarbs;
  final double totalFats;

  factory MealSummary.fromMeals(List<MealNutrition> meals) {
    var totalCalories = 0.0;
    var totalProtein = 0.0;
    var totalCarbs = 0.0;
    var totalFats = 0.0;

    for (final meal in meals) {
      totalCalories += meal.totalCalories;
      totalProtein += meal.totalProtein;
      totalCarbs += meal.totalCarbs;
      totalFats += meal.totalFats;
    }

    return MealSummary(
      totalCalories: totalCalories,
      totalProtein: totalProtein,
      totalCarbs: totalCarbs,
      totalFats: totalFats,
    );
  }
}

class _WorkoutInputs {
  const _WorkoutInputs({
    required this.goal,
    required this.level,
  });

  final WorkoutGoal goal;
  final WorkoutLevel level;
}

const _emptyWorkoutPlan = WorkoutPlan(
  goal: WorkoutGoal.muscleGain,
  level: WorkoutLevel.beginner,
  routine: [],
);
