library;

import 'package:gym_genie/features/ai_module/domain/entities/meal_nutrition.dart';
import 'package:gym_genie/features/ai_module/local_nutrition_reference.dart';

/// Local nutrition engine.
///
/// This class never makes network calls. It calculates calories and macros
/// only through [LocalNutritionReference].
class DietEngine {
  const DietEngine({
    required LocalNutritionReference nutritionReference,
  }) : _nutritionReference = nutritionReference;

  final LocalNutritionReference _nutritionReference;

  String normalizeFoodName(String foodName) {
    final cleaned = foodName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.isEmpty) {
      return cleaned;
    }

    final directOverride = _foodNameOverrides[cleaned];
    if (directOverride != null) {
      return directOverride;
    }

    final stripped = cleaned
        .split(' ')
        .where((word) => !_adjectivesToStrip.contains(word))
        .join(' ')
        .trim();

    return _foodNameOverrides[stripped] ?? stripped;
  }

  List<MealNutrition> calculateMealMacros(
      Iterable<ParsedFoodItem> parsedItems) {
    return parsedItems.map(_calculateMealItem).toList(growable: false);
  }

  MacroTotals calculateDailyTargets(
    double weight,
    double height,
    double age,
    String gender,
    String goal,
  ) {
    final bmr = _calculateBmr(
      weight: weight,
      height: height,
      age: age,
      gender: gender,
    );

    final targetCalories = _applyGoalAdjustment(bmr, goal);
    final targetProtein = weight * 2.0;
    final targetFats = (targetCalories * 0.25) / 9.0;
    final proteinCalories = targetProtein * 4.0;
    final fatCalories = targetFats * 9.0;
    final targetCarbs = ((targetCalories - proteinCalories - fatCalories) / 4.0)
        .clamp(0.0, double.infinity)
        .toDouble();

    return MacroTotals(
      calories: targetCalories,
      protein: targetProtein,
      carbs: targetCarbs,
      fats: targetFats,
    );
  }

  MacroTotals evaluateProgress(
    MacroTotals consumedMacros,
    MacroTotals targetMacros,
  ) =>
      MacroTotals(
        calories: targetMacros.calories - consumedMacros.calories,
        protein: targetMacros.protein - consumedMacros.protein,
        carbs: targetMacros.carbs - consumedMacros.carbs,
        fats: targetMacros.fats - consumedMacros.fats,
      );

  MacroTotals totalConsumedMacros(Iterable<MealNutrition> meals) {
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

    return MacroTotals(
      calories: totalCalories,
      protein: totalProtein,
      carbs: totalCarbs,
      fats: totalFats,
    );
  }

  MealNutrition _calculateMealItem(ParsedFoodItem item) {
    final normalizedName = normalizeFoodName(item.name);
    final displayName =
        normalizedName.isEmpty ? item.name.trim() : normalizedName;
    final entry = _nutritionReference.findEntry(normalizedName);

    if (entry == null) {
      return MealNutrition.unknown(
        name: displayName,
        quantity: item.quantity,
        unit: _normalizeUnit(item.unit),
      );
    }

    final safeItem = _withSupportedUnit(
      ParsedFoodItem(
        name: normalizedName,
        quantity: item.quantity,
        unit: item.unit,
      ),
    );
    final macros = _nutritionReference.calculate(safeItem);

    return MealNutrition(
      name: displayName,
      quantity: safeItem.quantity,
      unit: safeItem.unit,
      totalCalories: macros.calories,
      totalProtein: macros.protein,
      totalCarbs: macros.carbs,
      totalFats: macros.fats,
    );
  }

  ParsedFoodItem _withSupportedUnit(ParsedFoodItem item) {
    final normalizedUnit = _normalizeUnit(item.unit);
    final guardedItem = ParsedFoodItem(
      name: item.name,
      quantity: item.quantity,
      unit: normalizedUnit,
    );

    try {
      _nutritionReference.gramsFor(guardedItem);
      return guardedItem;
    } on UnsupportedUnitException {
      return ParsedFoodItem(
        name: item.name,
        quantity: item.quantity,
        unit: 'g',
      );
    }
  }

  double _calculateBmr({
    required double weight,
    required double height,
    required double age,
    required String gender,
  }) {
    final base = (10.0 * weight) + (6.25 * height) - (5.0 * age);
    return _isFemale(gender) ? base - 161.0 : base + 5.0;
  }

  double _applyGoalAdjustment(double bmr, String goal) {
    switch (goal.toLowerCase().trim()) {
      case 'lose':
      case 'loss':
      case 'cut':
      case 'fat_loss':
      case 'weight_loss':
        return bmr - 500.0;
      case 'gain':
      case 'bulk':
      case 'muscle_gain':
      case 'weight_gain':
        return bmr + 300.0;
      case 'maintain':
      case 'maintenance':
      default:
        return bmr;
    }
  }

  bool _isFemale(String gender) {
    final normalizedGender = gender.toLowerCase().trim();
    return normalizedGender == 'female' || normalizedGender == 'woman';
  }

  String _normalizeUnit(String unit) {
    switch (unit.toLowerCase().trim()) {
      case 'gram':
      case 'grams':
        return 'g';
      case 'kilogram':
      case 'kilograms':
        return 'kg';
      case 'milligram':
      case 'milligrams':
        return 'mg';
      case 'ounce':
      case 'ounces':
        return 'oz';
      case 'pound':
      case 'pounds':
      case 'lbs':
        return 'lb';
      case 'cups':
        return 'cup';
      case 'pieces':
        return 'piece';
      case 'slices':
        return 'slice';
      case 'cans':
        return 'can';
      case 'servings':
        return 'serving';
      default:
        return unit.toLowerCase().trim();
    }
  }
}

const _foodNameOverrides = <String, String>{
  'chicken breast': 'chicken',
  'grilled chicken': 'chicken',
  'cooked chicken': 'chicken',
  'white rice': 'rice',
  'cooked rice': 'rice',
  'whole egg': 'egg',
  'eggs': 'egg',
  'rolled oats': 'oats',
  'oatmeal': 'oats',
  'bananas': 'banana',
  'apples': 'apple',
  'whole milk': 'milk',
  'plain greek yogurt': 'greek yogurt',
  'white bread': 'bread',
  'wheat bread': 'bread',
  'lean beef': 'beef',
  'ground beef': 'beef',
  'cooked salmon': 'salmon',
  'boiled potato': 'potato',
  'baked potato': 'potato',
  'potatoes': 'potato',
  'steamed broccoli': 'broccoli',
  'cooked pasta': 'pasta',
  'canned tuna': 'tuna',
};

const _adjectivesToStrip = <String>{
  'fresh',
  'raw',
  'plain',
  'cooked',
  'grilled',
  'boiled',
  'baked',
  'roasted',
  'steamed',
  'fried',
  'white',
  'lean',
  'ground',
  'canned',
};
