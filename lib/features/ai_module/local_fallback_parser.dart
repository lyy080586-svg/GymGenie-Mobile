library;

import 'package:gym_genie/features/ai_module/local_nutrition_reference.dart';

/// Local parser used when the external food parser is unavailable.
///
/// This parser only extracts food names, quantities, and units. Nutrition
/// values must still be calculated by [LocalNutritionReference].
class LocalFallbackParser {
  const LocalFallbackParser();

  ParsedFoodLog parse(String input) {
    final cleanedInput = _cleanInput(input);
    if (cleanedInput.isEmpty) {
      return const ParsedFoodLog(items: []);
    }

    final items = cleanedInput
        .split(_separatorPattern)
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .map(_parsePart)
        .whereType<ParsedFoodItem>()
        .toList(growable: false);

    return ParsedFoodLog(items: items);
  }

  ParsedFoodItem? _parsePart(String value) {
    final leadingMatch = _leadingQuantityPattern.firstMatch(value);
    if (leadingMatch != null) {
      return _fromLeadingMatch(leadingMatch);
    }

    final trailingMatch = _trailingQuantityPattern.firstMatch(value);
    if (trailingMatch != null) {
      return _fromTrailingMatch(trailingMatch);
    }

    final name = _cleanFoodName(value);
    if (name.isEmpty) {
      return null;
    }

    return ParsedFoodItem(name: name, quantity: 1, unit: 'serving');
  }

  ParsedFoodItem? _fromLeadingMatch(RegExpMatch match) {
    final quantity = _parseQuantity(match.group(1));
    if (quantity == null) {
      return null;
    }

    var unit = match.group(2);
    var name = match.group(3) ?? '';

    if (unit != null && !_isKnownUnit(unit)) {
      name = '$unit $name';
      unit = null;
    }

    name = _cleanFoodName(name);
    if (name.isEmpty) {
      return null;
    }

    return ParsedFoodItem(
      name: name,
      quantity: quantity,
      unit: _normalizeParsedUnit(unit, name),
    );
  }

  ParsedFoodItem? _fromTrailingMatch(RegExpMatch match) {
    final quantity = _parseQuantity(match.group(2));
    if (quantity == null) {
      return null;
    }

    final name = _cleanFoodName(match.group(1) ?? '');
    if (name.isEmpty) {
      return null;
    }

    final unit = match.group(3);
    return ParsedFoodItem(
      name: name,
      quantity: quantity,
      unit: _normalizeParsedUnit(unit, name),
    );
  }
}

/// Result returned by the local fallback parser.
class ParsedFoodLog {
  const ParsedFoodLog({required this.items});

  final List<ParsedFoodItem> items;

  Map<String, Object> toJson() => {
        'items': items.map((item) => item.toJson()).toList(growable: false),
      };
}

final _separatorPattern = RegExp(r'\s*(?:\+|,|\band\b)\s*');

final _leadingQuantityPattern = RegExp(
  r'^(\d+(?:\.\d+)?(?:\s+\d+\/\d+)?|\d+\/\d+|a|an|half|one|two|three|four|five|six|seven|eight|nine|ten)\s*([a-zA-Z]+)?\s+(?:of\s+)?(.+)$',
);

final _trailingQuantityPattern = RegExp(
  r'^(.+?)\s+(\d+(?:\.\d+)?(?:\s+\d+\/\d+)?|\d+\/\d+|a|an|half|one|two|three|four|five|six|seven|eight|nine|ten)\s*([a-zA-Z]+)?$',
);

const _numberWords = <String, double>{
  'a': 1,
  'an': 1,
  'half': 0.5,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
};

const _unitAliases = <String, String>{
  'g': 'g',
  'gram': 'g',
  'grams': 'g',
  'kg': 'kg',
  'kilogram': 'kg',
  'kilograms': 'kg',
  'mg': 'mg',
  'milligram': 'mg',
  'milligrams': 'mg',
  'oz': 'oz',
  'ounce': 'oz',
  'ounces': 'oz',
  'lb': 'lb',
  'lbs': 'lb',
  'pound': 'lb',
  'pounds': 'lb',
  'cup': 'cup',
  'cups': 'cup',
  'piece': 'piece',
  'pieces': 'piece',
  'slice': 'slice',
  'slices': 'slice',
  'can': 'can',
  'cans': 'can',
  'serving': 'serving',
  'servings': 'serving',
};

String _cleanInput(String input) => input
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(RegExp(r'[.!?;:]'), ' ')
    .replaceAll(RegExp(r'\b(i\s+)?(ate|had|consumed|eat|have)\b'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _cleanFoodName(String value) {
  final cleaned = value
      .replaceAll(RegExp(r'\b(of|my|the|a|an)\b'), ' ')
      .replaceAll(
        RegExp(r'\b(cooked|grilled|boiled|baked|roasted|steamed|plain)\b'),
        ' ',
      )
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  if (cleaned.endsWith('ies') && cleaned.length > 3) {
    return '${cleaned.substring(0, cleaned.length - 3)}y';
  }

  if (cleaned.endsWith('s') &&
      cleaned.length > 3 &&
      !cleaned.endsWith('ss') &&
      cleaned != 'oats') {
    return cleaned.substring(0, cleaned.length - 1);
  }

  return cleaned;
}

double? _parseQuantity(String? value) {
  if (value == null) {
    return null;
  }

  final normalized = value.toLowerCase().trim();
  final wordValue = _numberWords[normalized];
  if (wordValue != null) {
    return wordValue;
  }

  if (normalized.contains(' ')) {
    final parts = normalized.split(RegExp(r'\s+'));
    if (parts.length == 2) {
      final whole = double.tryParse(parts.first);
      final fraction = _parseFraction(parts.last);
      if (whole != null && fraction != null) {
        return whole + fraction;
      }
    }
  }

  return _parseFraction(normalized) ?? double.tryParse(normalized);
}

double? _parseFraction(String value) {
  final parts = value.split('/');
  if (parts.length != 2) {
    return null;
  }

  final numerator = double.tryParse(parts.first);
  final denominator = double.tryParse(parts.last);
  if (numerator == null || denominator == null || denominator == 0) {
    return null;
  }

  return numerator / denominator;
}

String _normalizeParsedUnit(String? unit, String foodName) {
  if (unit == null || unit.trim().isEmpty) {
    return _looksCountable(foodName) ? 'piece' : 'serving';
  }

  return _unitAliases[unit.toLowerCase().trim()] ?? unit.toLowerCase().trim();
}

bool _isKnownUnit(String unit) =>
    _unitAliases.containsKey(unit.toLowerCase().trim());

bool _looksCountable(String foodName) {
  const countableFoods = {
    'apple',
    'banana',
    'egg',
    'potato',
    'salmon',
    'bread',
  };

  return countableFoods.contains(foodName);
}
