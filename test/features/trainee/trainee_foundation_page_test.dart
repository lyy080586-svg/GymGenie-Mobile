import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _FakeReader implements TraineePlansReader {
  Future<List<Map<String, dynamic>>> Function()? workoutRequest;
  Future<List<Map<String, dynamic>>> Function()? nutritionRequest;
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans() {
    calls++;
    return workoutRequest?.call() ?? Future.value([]);
  }

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() =>
      nutritionRequest?.call() ?? Future.value([]);
}

Map<String, dynamic> workout({String name = 'Strength'}) => {
      'name': name,
      'duration_type': 'weekly',
      'workout_days': [
        {
          'name': 'Upper day',
          'day_of_week': DateTime.now().weekday % 7,
          'sort_order': 0,
          'workout_plan_exercises': [
            {
              'sets': 3,
              'repetitions': 10,
              'exercise': {'name': 'Bench press'},
            },
            {
              'sets': 3,
              'repetitions': 12,
              'exercise': {'name': 'Incline press'},
            },
          ],
        }
      ],
    };

Map<String, dynamic> nutrition() => {
      'name': 'Balanced plan',
      'daily_calorie_target': 2000,
      'daily_protein_target': 100,
      'daily_carbs_target': 220,
      'diet_plan_meals': [
        {
          'name': 'Breakfast',
          'diet_meal_items': [
            {
              'quantity_grams': 100,
              'food': {
                'name': 'Oats',
                'calories_per_100g': 380,
                'protein_per_100g': null,
                'carbs_per_100g': 68,
              }
            },
            {
              'quantity_grams': 50,
              'food': {
                'name': 'Banana',
                'calories_per_100g': 89,
                'protein_per_100g': 1.1,
                'carbs_per_100g': 22.8,
              }
            }
          ]
        },
        {'name': 'Lunch', 'diet_meal_items': []},
      ],
    };

void main() {
  testWidgets('dashboard displays loading state', (tester) async {
    final reader = _FakeReader()
      ..workoutRequest = () => Completer<List<Map<String, dynamic>>>().future;
    await tester.pumpWidget(_app(reader));
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('dashboard shows assigned plans and localized plural counts',
      (tester) async {
    final reader = _FakeReader()
      ..workoutRequest = () async {
        return [workout()];
      }
      ..nutritionRequest = () async {
        return [nutrition()];
      };
    await tester.pumpWidget(_app(reader));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('Upper day'), findsOneWidget);
    expect(find.text('Balanced plan'), findsOneWidget);
    expect(find.text('1 workout plan · 1 nutrition plan'), findsOneWidget);
  });

  testWidgets('dashboard shows empty states when no plans are assigned',
      (tester) async {
    await tester.pumpWidget(_app(_FakeReader()));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('No workout is scheduled for today.'), findsOneWidget);
    expect(find.text('No nutrition plan is assigned.'), findsOneWidget);
    expect(find.text('0 workout plans · 0 nutrition plans'), findsOneWidget);
  });

  testWidgets('workout screen displays exercises in saved order',
      (tester) async {
    final reader = _FakeReader()..workoutRequest = () async => [workout()];
    await tester.pumpWidget(_app(reader, section: 1));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Strength'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Upper day'));
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Incline press'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Bench press')).dy,
        lessThan(tester.getTopLeft(find.text('Incline press')).dy));
  });

  testWidgets('nutrition screen displays meals and foods in saved order',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final reader = _FakeReader()..nutritionRequest = () async => [nutrition()];
    await tester.pumpWidget(_app(reader, section: 2));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('Balanced plan'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Breakfast')).dy,
        lessThan(tester.getTopLeft(find.text('Lunch')).dy));
    // Meals are expanded by default so foods are visible at a glance in saved order.
    expect(find.text('Oats'), findsOneWidget);
    expect(find.text('Banana'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Oats')).dy,
        lessThan(tester.getTopLeft(find.text('Banana')).dy));
    // Single subtle incomplete-data note on day summary, and subtle inline hint on empty meal.
    expect(find.byKey(const ValueKey('nutrition-day-incomplete-hint')),
        findsOneWidget);
    expect(find.text('No foods added to this meal yet'), findsOneWidget);
  });

  testWidgets('error state offers retry and reloads plans', (tester) async {
    var requests = 0;
    final reader = _FakeReader()
      ..workoutRequest = () async {
        if (requests++ == 0) throw StateError('network');
        return [workout()];
      };
    await tester.pumpWidget(_app(reader));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('Plans could not be loaded.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Your training'), findsOneWidget);
    expect(reader.calls, greaterThan(1));
  });

  testWidgets('Arabic trainee copy is RTL and counts are translated',
      (tester) async {
    final reader = _FakeReader()
      ..workoutRequest = () async {
        return [workout()];
      }
      ..nutritionRequest = () async {
        return [nutrition()];
      };
    await tester.pumpWidget(_app(reader, locale: const Locale('ar')));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('تدريبك'), findsOneWidget);
    expect(find.text('1 خطة تمارين · 1 خطة تغذية'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('تدريبك'))),
        TextDirection.rtl);
  });

  testWidgets('trainee dashboard reads theme colors from dark theme',
      (tester) async {
    final reader = _FakeReader();
    await tester.pumpWidget(_app(reader, themeMode: ThemeMode.dark));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Your training'))).brightness,
      Brightness.dark,
    );
  });
}

Widget _app(_FakeReader reader,
        {int section = 0,
        Locale locale = const Locale('en'),
        ThemeMode themeMode = ThemeMode.light}) =>
    ProviderScope(
      overrides: [traineePlansReaderProvider.overrideWithValue(reader)],
      child: MaterialApp(
        locale: locale,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          _ImmediateL10nDelegate(),
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(body: TraineeFoundationPage(section: section)),
      ),
    );

class _ImmediateL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _ImmediateL10nDelegate();

  static const _english = <String, String>{
    'Plans could not be loaded.': 'Plans could not be loaded.',
    'Retry': 'Retry',
    'Your training': 'Your training',
    'Today’s workout': "Today's workout",
    'No workout is scheduled for today.': 'No workout is scheduled for today.',
    'Nutrition plan': 'Nutrition plan',
    'No nutrition plan is assigned.': 'No nutrition plan is assigned.',
    'Assigned plans': 'Assigned plans',
    '{count} workout plan': '{count} workout plan',
    '{count} workout plans': '{count} workout plans',
    '{count} nutrition plan': '{count} nutrition plan',
    '{count} nutrition plans': '{count} nutrition plans',
    'Workout plan': 'Workout plan',
    'Exercise unavailable': 'Exercise unavailable',
    'Daily targets': 'Daily targets',
    'kcal': 'kcal',
    'g': 'g',
    'Meal': 'Meal',
    'Food unavailable': 'Food unavailable',
    'Protein': 'Protein',
    'Carbohydrates': 'Carbohydrates',
    'Nutrition totals incomplete': 'Nutrition totals incomplete',
    'Some nutrition values are incomplete':
        'Some nutrition values are incomplete',
    'No foods added to this meal yet': 'No foods added to this meal yet',
    'weekly': 'weekly',
  };
  static const _arabic = <String, String>{
    'Plans could not be loaded.': 'تعذر تحميل الخطط.',
    'Retry': 'إعادة المحاولة',
    'Your training': 'تدريبك',
    'Today’s workout': 'تمرين اليوم',
    'No workout is scheduled for today.': 'لا يوجد تمرين مجدول لهذا اليوم.',
    'Nutrition plan': 'خطة التغذية',
    'No nutrition plan is assigned.': 'لم يتم تعيين خطة تغذية.',
    'Assigned plans': 'الخطط المعينة',
    '{count} workout plan': '{count} خطة تمارين',
    '{count} workout plans': '{count} خطط تمارين',
    '{count} nutrition plan': '{count} خطة تغذية',
    '{count} nutrition plans': '{count} خطط تغذية',
    'Workout plan': 'خطة التمارين',
    'Exercise unavailable': 'التمرين غير متاح',
    'Daily targets': 'الأهداف اليومية',
    'kcal': 'سعرة حرارية',
    'g': 'غ',
    'Meal': 'وجبة',
    'Food unavailable': 'الطعام غير متاح',
    'Protein': 'البروتين',
    'Carbohydrates': 'الكربوهيدرات',
    'Nutrition totals incomplete': 'بيانات التغذية غير مكتملة',
    'weekly': 'أسبوعي',
  };

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'ar';

  @override
  Future<AppLocalizations> load(Locale locale) => SynchronousFuture(
        AppLocalizations(
            locale, locale.languageCode == 'ar' ? _arabic : _english),
      );

  @override
  bool shouldReload(_ImmediateL10nDelegate old) => false;
}
