import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/food_item_tile.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/trainee_nutrition_tab.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// ImageProvider that deterministically fails decoding to test error fallback.
class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider();

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FailingImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) {
    final completer = Completer<ui.Codec>();
    completer.completeError(Exception('Simulated image load failure'));
    return MultiFrameImageStreamCompleter(
      codec: completer.future,
      scale: 1.0,
    );
  }
}

Widget _wrap({
  required Widget child,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('NutritionPlanCalculator & models', () {
    test('calculates macros for quantity using value * quantity / 100', () {
      final macros = NutritionPlanCalculator.calculateForQuantity(
        caloriesPer100g: 165,
        proteinPer100g: 31,
        carbsPer100g: 0,
        fatPer100g: 3.6,
        quantityGrams: 150,
      );

      expect(macros, isNotNull);
      expect(macros!.calories, closeTo(247.5, 0.001));
      expect(macros.protein, closeTo(46.5, 0.001));
      expect(macros.carbs, closeTo(0, 0.001));
      expect(macros.fat, closeTo(5.4, 0.001));
      expect(macros.hasFat, isTrue);
    });

    test('handles absent fat_per_100g without fabricating values', () {
      final macros = NutritionPlanCalculator.calculateForQuantity(
        caloriesPer100g: 130,
        proteinPer100g: 2.7,
        carbsPer100g: 28,
        quantityGrams: 200,
      );

      expect(macros, isNotNull);
      expect(macros!.calories, closeTo(260, 0.001));
      expect(macros.protein, closeTo(5.4, 0.001));
      expect(macros.carbs, closeTo(56, 0.001));
      expect(macros.fat, isNull);
      expect(macros.hasFat, isFalse);
    });

    test('returns null for zero/negative quantity or missing required macros', () {
      expect(
        NutritionPlanCalculator.calculateForQuantity(
          caloriesPer100g: 100,
          proteinPer100g: 10,
          carbsPer100g: 10,
          quantityGrams: 0,
        ),
        isNull,
      );
      expect(
        NutritionPlanCalculator.calculateForQuantity(
          caloriesPer100g: null,
          proteinPer100g: 10,
          carbsPer100g: 10,
          quantityGrams: 100,
        ),
        isNull,
      );
    });

    test('aggregates day totals combining daily (null) and weekday-specific meals', () {
      final plan = NutritionPlanSummary.fromRow({
        'id': 'plan-1',
        'name': 'Lean Bulk',
        'daily_calorie_target': 2400,
        'daily_protein_target': 180,
        'daily_carbs_target': 260,
        'diet_plan_meals': [
          {
            'id': 'meal-daily',
            'name': 'Breakfast',
            'day_of_week': null,
            'sort_order': 0,
            'diet_meal_items': [
              {
                'id': 'i1',
                'food_id': 'f1',
                'quantity_grams': 100,
                'sort_order': 0,
                'food': {
                  'id': 'f1',
                  'name': 'Oats',
                  'calories_per_100g': 389,
                  'protein_per_100g': 16.9,
                  'carbs_per_100g': 66.3,
                },
              },
            ],
          },
          {
            'id': 'meal-mon',
            'name': 'Lunch',
            'day_of_week': 1, // Monday
            'sort_order': 1,
            'diet_meal_items': [
              {
                'id': 'i2',
                'food_id': 'f2',
                'quantity_grams': 200,
                'sort_order': 0,
                'food': {
                  'id': 'f2',
                  'name': 'Chicken Breast',
                  'calories_per_100g': 165,
                  'protein_per_100g': 31,
                  'carbs_per_100g': 0,
                },
              },
            ],
          },
          {
            'id': 'meal-tue',
            'name': 'Dinner',
            'day_of_week': 2, // Tuesday
            'sort_order': 2,
            'diet_meal_items': [
              {
                'id': 'i3',
                'food_id': 'f3',
                'quantity_grams': 100,
                'sort_order': 0,
                'food': {'id': 'f3', 'name': 'Mystery Food'},
              },
            ],
          },
        ],
      });

      final monday = plan.daySummary(1);
      expect(monday.meals.length, 2);
      expect(monday.hasIncompleteItems, isFalse);
      expect(monday.totals.calories, closeTo(389 + 330, 0.01));
      expect(monday.totals.protein, closeTo(16.9 + 62, 0.01));

      final tuesday = plan.daySummary(2);
      expect(tuesday.meals.length, 2);
      expect(tuesday.hasIncompleteItems, isTrue);
      expect(tuesday.totals.calories, closeTo(389, 0.01));

      final wednesday = plan.daySummary(3);
      expect(wednesday.meals.length, 1); // Only daily Breakfast
      expect(wednesday.hasIncompleteItems, isFalse);
    });

    test('progressRatio clamps safely and formatMacro never emits dashes', () {
      expect(NutritionPlanCalculator.progressRatio(1200, 2400), 0.5);
      expect(NutritionPlanCalculator.progressRatio(3000, 2000), 1.0);
      expect(NutritionPlanCalculator.progressRatio(500, null), 0.0);
      expect(NutritionPlanCalculator.progressRatio(500, 0), 0.0);
      expect(NutritionPlanCalculator.formatMacro(0), '0');
      expect(NutritionPlanCalculator.formatMacro(3.6), '3.6');
      expect(NutritionPlanCalculator.formatMacro(165.4), '165');
    });
  });

  group('FoodItemTile fallback image & bottom sheet', () {
    testWidgets('shows restaurant placeholder when imageUrl is null and opens detail sheet', (tester) async {
      final item = NutritionFoodItem.fromRow({
        'id': 'item-1',
        'food_id': 'food-1',
        'quantity_grams': 150,
        'sort_order': 0,
        'food': {
          'id': 'food-1',
          'name': 'Grilled Chicken',
          'description': 'Lean skinless breast',
          'image_url': null,
          'calories_per_100g': 165,
          'protein_per_100g': 31,
          'carbs_per_100g': 0,
        },
      });

      await tester.pumpWidget(_wrap(child: FoodItemTile(item: item)));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('food-thumbnail-placeholder')), findsOneWidget);
      expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
      expect(find.text('Grilled Chicken'), findsOneWidget);
      expect(find.text('150 g'), findsOneWidget);
      expect(find.text('248 kcal'), findsOneWidget);

      // Tap tile -> opens bottom sheet with per-100g and planned-quantity sections
      await tester.tap(find.byKey(const ValueKey('nutrition-food-tile-item-1')));
      await tester.pumpAndSettle();

      expect(find.text('For 150 g'), findsOneWidget);
      expect(find.text('Per 100g'), findsOneWidget);
      expect(find.text('Lean skinless breast'), findsOneWidget);
      expect(find.byKey(const ValueKey('food-detail-image-placeholder')), findsOneWidget);
    });

    testWidgets('falls back to placeholder icon when network image fails to load', (tester) async {
      final item = NutritionFoodItem.fromRow({
        'id': 'item-2',
        'food_id': 'food-2',
        'quantity_grams': 100,
        'sort_order': 0,
        'food': {
          'id': 'food-2',
          'name': 'Greek Yogurt',
          'image_url': 'https://example.com/broken-yogurt.jpg',
          'calories_per_100g': 97,
          'protein_per_100g': 9,
          'carbs_per_100g': 3.9,
        },
      });

      await tester.pumpWidget(
        _wrap(
          overrides: [
            exerciseImageProviderOverrideProvider.overrideWithValue(
              (url, {required bool isThumbnail}) => const _FailingImageProvider(),
            ),
          ],
          child: FoodItemTile(item: item),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('food-thumbnail-placeholder')), findsOneWidget);
      expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
    });
  });

  group('TraineeNutritionTab redesigned flow (Arabic RTL + dark mode)', () {
    testWidgets('localizes meal names, hides empty-day dashes, and toggles meal collapse', (tester) async {
      // Monday = 2026-12-14 (weekday 1 % 7 = 1)
      final monday = DateTime(2026, 12, 14, 12, 0);
      final plans = [
        {
          'id': 'plan-ar',
          'name': 'خطة التضخيم',
          'daily_calorie_target': 2500,
          'daily_protein_target': 170,
          'daily_carbs_target': 280,
          'diet_plan_meals': [
            {
              'id': 'm-lunch',
              'name': 'Lunch',
              'day_of_week': 1,
              'sort_order': 0,
              'diet_meal_items': [
                {
                  'id': 'fi-1',
                  'food_id': 'f-meat',
                  'quantity_grams': 100,
                  'sort_order': 0,
                  'food': {
                    'id': 'f-meat',
                    'name': 'لحم مشوي',
                    'image_url': null,
                    'calories_per_100g': 250,
                    'protein_per_100g': 26,
                    'carbs_per_100g': 0,
                  },
                },
              ],
            },
            {
              'id': 'm-snack',
              'name': 'Snack / post-workout',
              'day_of_week': 1,
              'sort_order': 1,
              'diet_meal_items': <Map<String, dynamic>>[],
            },
          ],
        },
      ];

      await tester.pumpWidget(
        _wrap(
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          child: TraineeNutritionTab(
            plans: plans,
            nowOverride: monday,
            onRefresh: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Raw English meal names are localized to Arabic
      expect(find.text('Lunch'), findsNothing);
      expect(find.text('Snack / post-workout'), findsNothing);
      expect(find.text('الغداء'), findsOneWidget);
      expect(find.text('وجبة خفيفة / بعد التمرين'), findsOneWidget);

      // No noisy "incomplete" warning badge for an empty meal; inline hint shown
      expect(find.text('بيانات التغذية غير مكتملة'), findsNothing);
      expect(find.text('لم تُضف أصناف غذائية لهذه الوجبة بعد'), findsOneWidget);

      // Expanded by default: food item is visible immediately
      expect(find.text('لحم مشوي'), findsOneWidget);

      // Collapse Lunch meal
      await tester.tap(find.byKey(const ValueKey('nutrition-meal-header-m-lunch')));
      await tester.pumpAndSettle();

      // Switch to Tuesday (day 2 — no meals scheduled) -> friendly empty state, no "—"
      await tester.tap(find.byKey(const ValueKey('nutrition-day-chip-2')));
      await tester.pumpAndSettle();

      expect(find.text('لا توجد وجبات مخططة لهذا اليوم'), findsOneWidget);
      expect(find.textContaining('—'), findsNothing);
    });
  });
}
