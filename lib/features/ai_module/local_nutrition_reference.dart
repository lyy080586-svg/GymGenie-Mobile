library;

/// A food item extracted from free text.
///
/// This value can come from Hugging Face or from the local fallback parser.
/// It intentionally contains only the parsed food name, quantity, and unit.
class ParsedFoodItem {
  const ParsedFoodItem({
    required this.name,
    required this.quantity,
    required this.unit,
  });

  final String name;
  final double quantity;
  final String unit;

  Map<String, Object> toJson() => {
        'name': name,
        'quantity': _jsonNumber(quantity),
        'unit': unit,
      };
}

/// Calories and macronutrients.
///
/// All macro values are expressed in grams.
class MacroTotals {
  const MacroTotals({
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fats,
  });

  static const zero = MacroTotals(
    calories: 0,
    protein: 0,
    carbs: 0,
    fats: 0,
  );

  final double calories;
  final double protein;
  final double carbs;
  final double fats;

  MacroTotals scale(double factor) => MacroTotals(
        calories: calories * factor,
        protein: protein * factor,
        carbs: carbs * factor,
        fats: fats * factor,
      );

  MacroTotals operator +(MacroTotals other) => MacroTotals(
        calories: calories + other.calories,
        protein: protein + other.protein,
        carbs: carbs + other.carbs,
        fats: fats + other.fats,
      );

  Map<String, num> toJson() => {
        'calories': _jsonNumber(calories),
        'protein': _jsonNumber(protein),
        'carbs': _jsonNumber(carbs),
        'fats': _jsonNumber(fats),
      };
}

/// Trusted nutrition data for one food.
///
/// [per100g] is the single source of truth for nutrition values. The
/// [gramsPerUnit] map only converts common household units into grams.
class NutritionReferenceEntry {
  const NutritionReferenceEntry({
    required this.name,
    required this.per100g,
    this.aliases = const [],
    this.gramsPerUnit = const {},
  });

  final String name;
  final MacroTotals per100g;
  final List<String> aliases;
  final Map<String, double> gramsPerUnit;
}

/// Nutrition calculated locally from the trusted reference.
class NutritionCalculation {
  const NutritionCalculation({
    required this.item,
    required this.grams,
    required this.macros,
  });

  final ParsedFoodItem item;
  final double grams;
  final MacroTotals macros;

  Map<String, Object> toJson() => {
        'item': item.toJson(),
        'grams': _jsonNumber(grams),
        'nutrition': macros.toJson(),
      };
}

class UnknownFoodException implements Exception {
  const UnknownFoodException(this.foodName);

  final String foodName;

  @override
  String toString() =>
      'UnknownFoodException: no nutrition reference for "$foodName".';
}

class UnsupportedUnitException implements Exception {
  const UnsupportedUnitException({
    required this.foodName,
    required this.unit,
  });

  final String foodName;
  final String unit;

  @override
  String toString() =>
      'UnsupportedUnitException: "$unit" is not supported for "$foodName".';
}

/// Local nutrition reference and calculator.
///
/// External AI must never provide calories or macros. It may only provide
/// [ParsedFoodItem] values, which this class then resolves locally.
class LocalNutritionReference {
  LocalNutritionReference({
    Iterable<NutritionReferenceEntry> entries = defaultEntries,
  }) : _entriesByName = _buildIndex(entries);

  static const defaultEntries = <NutritionReferenceEntry>[
    NutritionReferenceEntry(
      name: 'chicken',
      aliases: ['chicken breast', 'grilled chicken', 'cooked chicken'],
      per100g: MacroTotals(
        calories: 165,
        protein: 31,
        carbs: 0,
        fats: 3.6,
      ),
      gramsPerUnit: {
        'cup': 140,
        'piece': 120,
        'serving': 120,
      },
    ),
    NutritionReferenceEntry(
      name: 'rice',
      aliases: ['white rice', 'cooked rice'],
      per100g: MacroTotals(
        calories: 130,
        protein: 2.7,
        carbs: 28.2,
        fats: 0.3,
      ),
      gramsPerUnit: {
        'cup': 158,
        'serving': 158,
      },
    ),
    NutritionReferenceEntry(
      name: 'brown rice',
      aliases: ['cooked brown rice'],
      per100g: MacroTotals(
        calories: 111,
        protein: 2.6,
        carbs: 23,
        fats: 0.9,
      ),
      gramsPerUnit: {
        'cup': 195,
        'serving': 195,
      },
    ),
    NutritionReferenceEntry(
      name: 'egg',
      aliases: ['eggs', 'whole egg'],
      per100g: MacroTotals(
        calories: 155,
        protein: 13,
        carbs: 1.1,
        fats: 11,
      ),
      gramsPerUnit: {
        'piece': 50,
        'serving': 50,
      },
    ),
    NutritionReferenceEntry(
      name: 'oats',
      aliases: ['oatmeal', 'rolled oats'],
      per100g: MacroTotals(
        calories: 389,
        protein: 16.9,
        carbs: 66.3,
        fats: 6.9,
      ),
      gramsPerUnit: {
        'cup': 80,
        'serving': 40,
      },
    ),
    NutritionReferenceEntry(
      name: 'banana',
      aliases: ['bananas'],
      per100g: MacroTotals(
        calories: 89,
        protein: 1.1,
        carbs: 22.8,
        fats: 0.3,
      ),
      gramsPerUnit: {
        'piece': 118,
        'serving': 118,
      },
    ),
    NutritionReferenceEntry(
      name: 'apple',
      aliases: ['apples'],
      per100g: MacroTotals(
        calories: 52,
        protein: 0.3,
        carbs: 13.8,
        fats: 0.2,
      ),
      gramsPerUnit: {
        'piece': 182,
        'serving': 182,
      },
    ),
    NutritionReferenceEntry(
      name: 'milk',
      aliases: ['whole milk'],
      per100g: MacroTotals(
        calories: 61,
        protein: 3.2,
        carbs: 4.8,
        fats: 3.3,
      ),
      gramsPerUnit: {
        'cup': 244,
        'serving': 244,
      },
    ),
    NutritionReferenceEntry(
      name: 'greek yogurt',
      aliases: ['yogurt', 'plain greek yogurt'],
      per100g: MacroTotals(
        calories: 59,
        protein: 10.3,
        carbs: 3.6,
        fats: 0.4,
      ),
      gramsPerUnit: {
        'cup': 245,
        'serving': 170,
      },
    ),
    NutritionReferenceEntry(
      name: 'bread',
      aliases: ['white bread', 'wheat bread'],
      per100g: MacroTotals(
        calories: 265,
        protein: 9,
        carbs: 49,
        fats: 3.2,
      ),
      gramsPerUnit: {
        'slice': 25,
        'piece': 25,
        'serving': 50,
      },
    ),
    NutritionReferenceEntry(
      name: 'beef',
      aliases: ['lean beef', 'ground beef'],
      per100g: MacroTotals(
        calories: 250,
        protein: 26,
        carbs: 0,
        fats: 15,
      ),
      gramsPerUnit: {
        'cup': 150,
        'serving': 120,
      },
    ),
    NutritionReferenceEntry(
      name: 'salmon',
      aliases: ['cooked salmon'],
      per100g: MacroTotals(
        calories: 208,
        protein: 20,
        carbs: 0,
        fats: 13,
      ),
      gramsPerUnit: {
        'piece': 178,
        'serving': 120,
      },
    ),
    NutritionReferenceEntry(
      name: 'potato',
      aliases: ['potatoes', 'boiled potato', 'baked potato'],
      per100g: MacroTotals(
        calories: 87,
        protein: 1.9,
        carbs: 20.1,
        fats: 0.1,
      ),
      gramsPerUnit: {
        'cup': 150,
        'piece': 173,
        'serving': 173,
      },
    ),
    NutritionReferenceEntry(
      name: 'broccoli',
      aliases: ['steamed broccoli'],
      per100g: MacroTotals(
        calories: 35,
        protein: 2.4,
        carbs: 7.2,
        fats: 0.4,
      ),
      gramsPerUnit: {
        'cup': 91,
        'serving': 91,
      },
    ),
    NutritionReferenceEntry(
      name: 'pasta',
      aliases: ['cooked pasta'],
      per100g: MacroTotals(
        calories: 131,
        protein: 5,
        carbs: 25,
        fats: 1.1,
      ),
      gramsPerUnit: {
        'cup': 140,
        'serving': 140,
      },
    ),
    NutritionReferenceEntry(
      name: 'tuna',
      aliases: ['canned tuna'],
      per100g: MacroTotals(
        calories: 132,
        protein: 28,
        carbs: 0,
        fats: 1,
      ),
      gramsPerUnit: {
        'can': 165,
        'serving': 120,
      },
    ),
  ];

  final Map<String, NutritionReferenceEntry> _entriesByName;

  NutritionReferenceEntry? findEntry(String foodName) =>
      _entriesByName[_normalizeFoodName(foodName)];

  double gramsFor(ParsedFoodItem item) {
    final entry = findEntry(item.name);
    if (entry == null) {
      throw UnknownFoodException(item.name);
    }

    final unit = _normalizeUnit(item.unit);
    final gramsPerUnit = _gramsPerUnit(unit, entry);
    if (gramsPerUnit == null) {
      throw UnsupportedUnitException(foodName: item.name, unit: item.unit);
    }

    return item.quantity * gramsPerUnit;
  }

  MacroTotals calculate(ParsedFoodItem item) {
    final entry = findEntry(item.name);
    if (entry == null) {
      throw UnknownFoodException(item.name);
    }

    final grams = gramsFor(item);
    return entry.per100g.scale(grams / 100);
  }

  NutritionCalculation calculateItem(ParsedFoodItem item) {
    final grams = gramsFor(item);
    final entry = findEntry(item.name);
    if (entry == null) {
      throw UnknownFoodException(item.name);
    }

    return NutritionCalculation(
      item: item,
      grams: grams,
      macros: entry.per100g.scale(grams / 100),
    );
  }

  List<NutritionCalculation> calculateItems(Iterable<ParsedFoodItem> items) =>
      items.map(calculateItem).toList(growable: false);

  MacroTotals calculateTotals(Iterable<ParsedFoodItem> items) {
    var total = MacroTotals.zero;

    for (final item in items) {
      total += calculate(item);
    }

    return total;
  }

  static Map<String, NutritionReferenceEntry> _buildIndex(
    Iterable<NutritionReferenceEntry> entries,
  ) {
    final index = <String, NutritionReferenceEntry>{};

    for (final entry in entries) {
      index[_normalizeFoodName(entry.name)] = entry;
      for (final alias in entry.aliases) {
        index[_normalizeFoodName(alias)] = entry;
      }
    }

    return Map.unmodifiable(index);
  }

  static double? _gramsPerUnit(
    String unit,
    NutritionReferenceEntry entry,
  ) {
    switch (unit) {
      case 'g':
        return 1;
      case 'kg':
        return 1000;
      case 'mg':
        return 0.001;
      case 'oz':
        return 28.3495;
      case 'lb':
        return 453.592;
      default:
        return entry.gramsPerUnit[unit];
    }
  }
}

String _normalizeFoodName(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _normalizeUnit(String value) {
  switch (value.toLowerCase().trim()) {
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
      return value.toLowerCase().trim();
  }
}

num _jsonNumber(double value) {
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.roundToDouble() ? rounded.toInt() : rounded;
}
