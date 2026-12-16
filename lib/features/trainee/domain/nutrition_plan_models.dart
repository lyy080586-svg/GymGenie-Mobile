import 'package:gym_genie/l10n/app_localizations.dart';

/// Immutable macro nutrient totals in kcal and grams.
///
/// [fat] is nullable because the current Supabase `public.foods` schema stores
/// `calories_per_100g`, `protein_per_100g`, and `carbs_per_100g` without a
/// `fat_per_100g` column. When `fat_per_100g` is present, [fat] is calculated
/// and summed automatically; otherwise fat chips/bars stay hidden rather than
/// displaying fake values or placeholder dashes.
class NutritionMacros {
  const NutritionMacros({
    required this.calories,
    required this.protein,
    required this.carbs,
    this.fat,
  });

  static const zero = NutritionMacros(calories: 0, protein: 0, carbs: 0);

  final double calories;
  final double protein;
  final double carbs;
  final double? fat;

  bool get hasFat => fat != null;

  NutritionMacros operator +(NutritionMacros other) {
    final combinedFat = (fat != null || other.fat != null)
        ? (fat ?? 0) + (other.fat ?? 0)
        : null;
    return NutritionMacros(
      calories: calories + other.calories,
      protein: protein + other.protein,
      carbs: carbs + other.carbs,
      fat: combinedFat,
    );
  }
}

enum NutritionMealKind {
  breakfast,
  lunch,
  dinner,
  preWorkout,
  postWorkout,
  snack,
  custom,
}

/// Parsed food entry inside a meal with per-100g and quantity-scaled macros.
class NutritionFoodItem {
  const NutritionFoodItem({
    required this.id,
    required this.foodId,
    required this.name,
    required this.sortOrder,
    required this.quantityGrams,
    this.description,
    this.imageUrl,
    this.per100g,
    this.calculated,
  });

  final String id;
  final String foodId;
  final String name;
  final String? description;
  final String? imageUrl;
  final int sortOrder;
  final double? quantityGrams;
  final NutritionMacros? per100g;
  final NutritionMacros? calculated;

  bool get isComplete => calculated != null;

  factory NutritionFoodItem.fromRow(Map<String, dynamic> row) {
    final rawFood = row['food'];
    final food = rawFood is Map
        ? Map<String, dynamic>.from(rawFood)
        : const <String, dynamic>{};

    final quantity = NutritionPlanCalculator.parsePositiveDouble(
      row['quantity_grams'],
    );
    final per100g = NutritionPlanCalculator.parsePer100g(food);
    final calculated = (per100g != null && quantity != null)
        ? NutritionPlanCalculator.scaleMacros(per100g, quantity)
        : null;

    final rawName = (food['name'] as String?)?.trim() ?? '';
    final rawDescription = (food['description'] as String?)?.trim();
    final rawImage = (food['image_url'] as String?)?.trim();

    return NutritionFoodItem(
      id: '${row['id'] ?? ''}',
      foodId: '${row['food_id'] ?? food['id'] ?? ''}',
      name: rawName,
      description:
          rawDescription != null && rawDescription.isNotEmpty ? rawDescription : null,
      imageUrl: rawImage != null && rawImage.isNotEmpty ? rawImage : null,
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
      quantityGrams: quantity,
      per100g: per100g,
      calculated: calculated,
    );
  }
}

/// Parsed meal belonging to a nutrition plan (either specific weekday or daily).
class NutritionMeal {
  const NutritionMeal({
    required this.id,
    required this.rawName,
    required this.kind,
    required this.sortOrder,
    required this.items,
    required this.totals,
    required this.hasIncompleteItems,
    this.dayOfWeek,
  });

  final String id;
  final String rawName;
  final NutritionMealKind kind;
  final int sortOrder;

  /// `0 = Sunday .. 6 = Saturday`, or `null` when the meal repeats every day.
  final int? dayOfWeek;

  final List<NutritionFoodItem> items;
  final NutritionMacros totals;
  final bool hasIncompleteItems;

  bool get isEmpty => items.isEmpty;

  /// Returns a localized display name for canonical English/Arabic meal types
  /// (e.g. "Lunch" -> "الغداء" in Arabic), falling back to custom trainer names.
  String localizedName(AppLocalizations l10n) {
    final normalized = _normalizeMealName(rawName);
    return switch (normalized) {
      'breakfast' || 'الإفطار' || 'الافطار' || 'فطور' => l10n.text('Breakfast'),
      'lunch' || 'الغداء' || 'غداء' => l10n.text('Lunch'),
      'dinner' || 'العشاء' || 'عشاء' => l10n.text('Dinner'),
      'snack / post-workout' ||
      'snack/post-workout' ||
      'post-workout / snack' ||
      'وجبة خفيفة / بعد التمرين' =>
        l10n.text('Snack / post-workout'),
      'pre-workout' || 'pre workout' || 'قبل التمرين' => l10n.text('Pre-workout'),
      'post-workout' || 'post workout' || 'بعد التمرين' =>
        l10n.text('Post-workout'),
      'snack' || 'snacks' || 'وجبة خفيفة' => l10n.text('Snack'),
      _ => rawName.trim().isEmpty ? l10n.text('Meal') : rawName.trim(),
    };
  }

  factory NutritionMeal.fromRow(Map<String, dynamic> row) {
    final rawName = (row['name'] as String?)?.trim() ?? '';
    final rawItems = row['diet_meal_items'] as List? ?? const [];
    final items = rawItems
        .whereType<Map>()
        .map((m) => NutritionFoodItem.fromRow(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final aggregation = NutritionPlanCalculator.aggregateItems(items);
    final rawDay = (row['day_of_week'] as num?)?.toInt();
    final dayOfWeek =
        (rawDay != null && rawDay >= 0 && rawDay <= 6) ? rawDay : null;

    return NutritionMeal(
      id: '${row['id'] ?? ''}',
      rawName: rawName,
      kind: NutritionPlanCalculator.classifyMealKind(rawName),
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
      dayOfWeek: dayOfWeek,
      items: List<NutritionFoodItem>.unmodifiable(items),
      totals: aggregation.totals,
      hasIncompleteItems: aggregation.hasIncompleteItems,
    );
  }
}

/// Aggregated meals and nutrition totals for a single weekday (`0..6`).
class NutritionDaySummary {
  const NutritionDaySummary({
    required this.dayOfWeek,
    required this.meals,
    required this.totals,
    required this.hasIncompleteItems,
  });

  final int dayOfWeek;
  final List<NutritionMeal> meals;
  final NutritionMacros totals;
  final bool hasIncompleteItems;

  bool get hasMeals => meals.isNotEmpty;
  bool get hasAnyFoods => meals.any((m) => m.items.isNotEmpty);
}

/// Complete parsed view model for a trainee's nutrition plan.
class NutritionPlanSummary {
  const NutritionPlanSummary({
    required this.id,
    required this.name,
    required this.allMeals,
    this.description,
    this.trainerName,
    this.startDate,
    this.endDate,
    this.targetCalories,
    this.targetProtein,
    this.targetCarbs,
    this.targetFat,
  });

  final String id;
  final String name;
  final String? description;
  final String? trainerName;
  final DateTime? startDate;
  final DateTime? endDate;
  final double? targetCalories;
  final double? targetProtein;
  final double? targetCarbs;
  final double? targetFat;
  final List<NutritionMeal> allMeals;

  bool get hasFatTarget => targetFat != null && targetFat! > 0;

  /// Returns meals scheduled for [dayOfWeek] (`0 = Sunday .. 6 = Saturday`),
  /// including daily meals where `dayOfWeek == null`, plus aggregated totals.
  NutritionDaySummary daySummary(int dayOfWeek) {
    final matching = allMeals
        .where((m) => m.dayOfWeek == null || m.dayOfWeek == dayOfWeek)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    var totals = NutritionMacros.zero;
    var hasIncomplete = false;
    for (final meal in matching) {
      totals = totals + meal.totals;
      if (meal.hasIncompleteItems) {
        hasIncomplete = true;
      }
    }

    return NutritionDaySummary(
      dayOfWeek: dayOfWeek,
      meals: List<NutritionMeal>.unmodifiable(matching),
      totals: totals,
      hasIncompleteItems: hasIncomplete,
    );
  }

  /// Number of meals scheduled on [dayOfWeek] (including daily meals).
  int mealCountForDay(int dayOfWeek) => allMeals
      .where((m) => m.dayOfWeek == null || m.dayOfWeek == dayOfWeek)
      .length;

  factory NutritionPlanSummary.fromRow(Map<String, dynamic> row) {
    final rawMeals = row['diet_plan_meals'] as List? ?? const [];
    final meals = rawMeals
        .whereType<Map>()
        .map((m) => NutritionMeal.fromRow(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final rawTrainer = row['trainer'];
    final trainerName = rawTrainer is Map
        ? (rawTrainer['full_name'] as String?)?.trim()
        : null;
    final rawDesc = (row['description'] as String?)?.trim();

    return NutritionPlanSummary(
      id: '${row['id'] ?? ''}',
      name: (row['name'] as String?)?.trim() ?? '',
      description: rawDesc != null && rawDesc.isNotEmpty ? rawDesc : null,
      trainerName:
          trainerName != null && trainerName.isNotEmpty ? trainerName : null,
      startDate: DateTime.tryParse('${row['start_date'] ?? ''}'),
      endDate: DateTime.tryParse('${row['end_date'] ?? ''}'),
      targetCalories:
          NutritionPlanCalculator.parsePositiveDouble(row['daily_calorie_target']),
      targetProtein:
          NutritionPlanCalculator.parsePositiveDouble(row['daily_protein_target']),
      targetCarbs:
          NutritionPlanCalculator.parsePositiveDouble(row['daily_carbs_target']),
      targetFat:
          NutritionPlanCalculator.parsePositiveDouble(row['daily_fat_target']),
      allMeals: List<NutritionMeal>.unmodifiable(meals),
    );
  }
}

/// Pure, unit-testable nutrition calculation & formatting helper.
abstract final class NutritionPlanCalculator {
  /// Parses a non-negative finite number, returning `null` if absent/invalid.
  static double? parseNonNegativeDouble(Object? raw) {
    if (raw == null) return null;
    final parsed = raw is num ? raw.toDouble() : double.tryParse('$raw'.trim());
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return parsed;
  }

  /// Parses a strictly positive finite number (`> 0`), returning `null` otherwise.
  static double? parsePositiveDouble(Object? raw) {
    final parsed = parseNonNegativeDouble(raw);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  /// Extracts per-100g macros from a `foods` row; returns `null` if required
  /// calories/protein/carbs values are missing or negative.
  static NutritionMacros? parsePer100g(Map<String, dynamic> food) {
    final calories = parseNonNegativeDouble(food['calories_per_100g']);
    final protein = parseNonNegativeDouble(food['protein_per_100g']);
    final carbs = parseNonNegativeDouble(food['carbs_per_100g']);
    if (calories == null || protein == null || carbs == null) return null;
    final fat = parseNonNegativeDouble(food['fat_per_100g']);
    return NutritionMacros(
      calories: calories,
      protein: protein,
      carbs: carbs,
      fat: fat,
    );
  }

  /// Scales [per100g] values to [quantityGrams] using `value * quantity / 100`.
  static NutritionMacros scaleMacros(
    NutritionMacros per100g,
    double quantityGrams,
  ) {
    final factor = quantityGrams / 100.0;
    return NutritionMacros(
      calories: per100g.calories * factor,
      protein: per100g.protein * factor,
      carbs: per100g.carbs * factor,
      fat: per100g.fat != null ? per100g.fat! * factor : null,
    );
  }

  /// Calculates macros directly from raw per-100g fields and [quantityGrams].
  static NutritionMacros? calculateForQuantity({
    required Object? caloriesPer100g,
    required Object? proteinPer100g,
    required Object? carbsPer100g,
    Object? fatPer100g,
    required Object? quantityGrams,
  }) {
    final grams = parsePositiveDouble(quantityGrams);
    if (grams == null) return null;
    final per100g = parsePer100g({
      'calories_per_100g': caloriesPer100g,
      'protein_per_100g': proteinPer100g,
      'carbs_per_100g': carbsPer100g,
      'fat_per_100g': fatPer100g,
    });
    if (per100g == null) return null;
    return scaleMacros(per100g, grams);
  }

  /// Sums all complete food items and reports whether any food item had missing
  /// or invalid nutrition/quantity data.
  static ({NutritionMacros totals, bool hasIncompleteItems}) aggregateItems(
    List<NutritionFoodItem> items,
  ) {
    var totals = NutritionMacros.zero;
    var hasIncomplete = false;
    for (final item in items) {
      final calc = item.calculated;
      if (calc == null) {
        hasIncomplete = true;
        continue;
      }
      totals = totals + calc;
    }
    return (totals: totals, hasIncompleteItems: hasIncomplete);
  }

  /// Safe clamped progress ratio in `[0.0, 1.0]`. Returns `0.0` if [target] is
  /// null or non-positive.
  static double progressRatio(double actual, double? target) {
    if (target == null || !target.isFinite || target <= 0) return 0.0;
    if (!actual.isFinite || actual <= 0) return 0.0;
    return (actual / target).clamp(0.0, 1.0);
  }

  /// Formats a macro number cleanly without trailing `.0` and never as `"—"`.
  static String formatMacro(double value) {
    if (!value.isFinite || value <= 0) return '0';
    if (value >= 10 || value == value.roundToDouble()) {
      return value.round().toString();
    }
    final formatted = value.toStringAsFixed(1);
    return formatted.endsWith('.0')
        ? formatted.substring(0, formatted.length - 2)
        : formatted;
  }

  /// Formats a gram quantity cleanly (e.g. `100`, `125.5`).
  static String formatQuantity(double grams) {
    if (!grams.isFinite || grams <= 0) return '0';
    if (grams == grams.roundToDouble()) return grams.round().toString();
    final formatted = grams.toStringAsFixed(1);
    return formatted.endsWith('.0')
        ? formatted.substring(0, formatted.length - 2)
        : formatted;
  }

  /// Classifies a meal name into a semantic [NutritionMealKind] for icons.
  static NutritionMealKind classifyMealKind(String rawName) {
    final normalized = _normalizeMealName(rawName);
    if (normalized.contains('breakfast') ||
        normalized.contains('إفطار') ||
        normalized.contains('افطار') ||
        normalized.contains('فطور')) {
      return NutritionMealKind.breakfast;
    }
    if (normalized.contains('lunch') || normalized.contains('غداء')) {
      return NutritionMealKind.lunch;
    }
    if (normalized.contains('dinner') || normalized.contains('عشاء')) {
      return NutritionMealKind.dinner;
    }
    if (normalized.contains('pre-workout') ||
        normalized.contains('pre workout') ||
        normalized.contains('قبل التمرين')) {
      return NutritionMealKind.preWorkout;
    }
    if (normalized.contains('post-workout') ||
        normalized.contains('post workout') ||
        normalized.contains('بعد التمرين')) {
      return NutritionMealKind.postWorkout;
    }
    if (normalized.contains('snack') || normalized.contains('وجبة خفيفة')) {
      return NutritionMealKind.snack;
    }
    return NutritionMealKind.custom;
  }

  /// Canonical weekday localization keys ordered `0 = Sunday .. 6 = Saturday`.
  static const List<String> weekdayKeys = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  /// Short weekday labels (abbreviated in English; concise in Arabic).
  static const List<String> shortWeekdayKeys = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];
}

String _normalizeMealName(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
