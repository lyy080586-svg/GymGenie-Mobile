library;

import 'package:equatable/equatable.dart';

/// Final calculated nutrition for one logged meal item.
class MealNutrition extends Equatable {
  const MealNutrition({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.totalCalories,
    required this.totalProtein,
    required this.totalCarbs,
    required this.totalFats,
    this.isUnknown = false,
  });

  final String name;
  final double quantity;
  final String unit;
  final double totalCalories;
  final double totalProtein;
  final double totalCarbs;
  final double totalFats;
  final bool isUnknown;

  factory MealNutrition.unknown({
    required String name,
    required double quantity,
    required String unit,
  }) =>
      MealNutrition(
        name: name,
        quantity: quantity,
        unit: unit,
        totalCalories: 0.0,
        totalProtein: 0.0,
        totalCarbs: 0.0,
        totalFats: 0.0,
        isUnknown: true,
      );

  Map<String, Object> toJson() => {
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'totalCalories': totalCalories,
        'totalProtein': totalProtein,
        'totalCarbs': totalCarbs,
        'totalFats': totalFats,
        'isUnknown': isUnknown,
      };

  @override
  List<Object?> get props => [
        name,
        quantity,
        unit,
        totalCalories,
        totalProtein,
        totalCarbs,
        totalFats,
        isUnknown,
      ];
}
