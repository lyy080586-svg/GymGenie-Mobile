library;

import 'package:gym_genie/features/ai_module/data/engines/diet_engine.dart';
import 'package:gym_genie/features/ai_module/data/services/food_parser_service.dart';
import 'package:gym_genie/features/ai_module/domain/entities/meal_nutrition.dart';

/// Result of a full meal analysis: nutrition calculations + backend metadata.
class MealAnalysisResult {
  const MealAnalysisResult({
    required this.meals,
    this.source = 'local',
    this.warnings = const [],
  });

  final List<MealNutrition> meals;

  /// Origin of the parse: `"ai"`, `"fallback"`, `"cache"`, or `"local"`.
  final String source;

  /// Backend warnings (e.g. `["ai_unavailable"]`).
  final List<String> warnings;

  bool get usedFallback => source == 'fallback';
  bool get hasWarnings => warnings.isNotEmpty;
}

class AnalyzeMealUseCase {
  const AnalyzeMealUseCase({
    required FoodParserService foodParserService,
    required DietEngine dietEngine,
  })  : _foodParserService = foodParserService,
        _dietEngine = dietEngine;

  final FoodParserService _foodParserService;
  final DietEngine _dietEngine;

  Future<MealAnalysisResult> execute(String mealText) async {
    final parseResult = await _foodParserService.parseFoodText(mealText);
    final meals = _dietEngine.calculateMealMacros(parseResult.items);
    return MealAnalysisResult(
      meals: meals,
      source: parseResult.source,
      warnings: parseResult.warnings,
    );
  }
}
