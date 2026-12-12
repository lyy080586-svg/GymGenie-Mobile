import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_execution_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_plans_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

bool _fontsLoaded = false;

Future<void> _loadRealFonts() async {
  if (_fontsLoaded) return;
  await initializeDateFormatting('en');
  await initializeDateFormatting('ar');

  Future<void> loadFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await loadFamily('Inter', const [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
    'assets/fonts/Inter-Bold.ttf',
  ]);
  await loadFamily('NotoSansArabic', const [
    'assets/fonts/NotoSansArabic-Regular.ttf',
    'assets/fonts/NotoSansArabic-Medium.ttf',
    'assets/fonts/NotoSansArabic-SemiBold.ttf',
    'assets/fonts/NotoSansArabic-Bold.ttf',
  ]);

  final materialIconsFile = _findMaterialIconsFont();
  if (materialIconsFile != null) {
    final loader = FontLoader('MaterialIcons');
    final bytes = materialIconsFile.readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  _fontsLoaded = true;
}

File? _findMaterialIconsFont() {
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    for (final candidate in [
      '$envRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      '$envRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]) {
      final file = File(candidate);
      if (file.existsSync()) return file;
    }
  }
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final rel in const [
      'artifacts/material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/MaterialIcons-Regular.otf',
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${dir.path}${Platform.pathSeparator}$rel');
      if (file.existsSync()) return file;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

class _MemoryWorkoutStore implements WorkoutLocalStore {
  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async => 'req-1';

  @override
  Future<void> clearStartRequestId(String traineeId) async {}

  @override
  Future<String> getOrCreateOperationRequestId(
    String traineeId,
    String key,
  ) async =>
      'op-1';

  @override
  Future<void> clearOperationRequestId(String traineeId, String key) async {}

  @override
  Future<WorkoutRestTimerState?> loadRestTimer(String sessionId) async => null;

  @override
  Future<void> saveRestTimer(
    String sessionId,
    WorkoutRestTimerState? timer,
  ) async {}
}

class _FailingWorkoutRepository implements WorkoutSessionRepository {
  const _FailingWorkoutRepository();

  @override
  Future<WorkoutSession?> findActiveSession() async =>
      throw Exception('Database temporarily unavailable');

  @override
  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  }) async =>
      throw Exception('Database temporarily unavailable');

  @override
  Future<WorkoutSession> saveSet({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  }) async =>
      throw Exception('Database temporarily unavailable');

  @override
  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async =>
      throw Exception('Database temporarily unavailable');

  @override
  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  }) async =>
      throw Exception('Database temporarily unavailable');

  @override
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  }) async =>
      throw Exception('Database temporarily unavailable');

  @override
  Future<List<WorkoutSession>> sessionHistory() async =>
      throw Exception('Database temporarily unavailable');
}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _GoldenTrainerPlanService extends TrainerPlanService {
  _GoldenTrainerPlanService({required this.isArabic})
      : super(_MockSupabaseClient());

  final bool isArabic;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans(String traineeId) async => [
        {
          'id': 'wp-1',
          'trainee_id': traineeId,
          'trainer_id': 'trainer-1',
          'name': isArabic
              ? 'برنامج القوة والتضخيم للأسبوع الأول'
              : 'Strength & Hypertrophy Block',
          'duration_type': 'weekly',
          'is_active': true,
          'workout_days': [
            {
              'id': 'day-1',
              'workout_plan_id': 'wp-1',
              'day_of_week': 1,
              'name': isArabic ? 'الصدر والترايسبس' : 'Chest & triceps',
              'sort_order': 0,
              'workout_plan_exercises': [
                {
                  'id': 'wpe-1',
                  'workout_day_id': 'day-1',
                  'exercise_id': 'ex-1',
                  'sets': 4,
                  'repetitions': 10,
                  'sort_order': 0,
                  'exercise': {
                    'id': 'ex-1',
                    'name': isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
                  },
                },
              ],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans(String traineeId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> searchExercises(String query) async =>
      throw const PostgrestException(message: 'permission denied', code: '42501');
}

WorkoutPlanSelection _sampleSelection(bool isArabic) => WorkoutPlanSelection(
      planId: 'plan-1',
      planName: isArabic ? 'م' : 'Strength Block',
      dayId: 'day-1',
      dayName: isArabic ? 'الصدر والترايسبس' : 'Chest & triceps',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'pe-1',
          exerciseId: 'ex-1',
          name: isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
          order: 0,
          sets: 4,
          repetitions: 10,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-2',
          exerciseId: 'ex-2',
          name: isArabic ? 'ضغط مائل بالدمبل' : 'Incline Dumbbell Press',
          order: 1,
          sets: 3,
          repetitions: 12,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-3',
          exerciseId: 'ex-3',
          name: isArabic ? 'ترايسبس بالحبل' : 'Tricep Rope Pushdown',
          order: 2,
          sets: 3,
          repetitions: 15,
        ),
      ],
    );

Widget _goldenApp({
  required Locale locale,
  required ThemeMode themeMode,
  required Widget home,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      theme: AppTheme.lightThemeFor(locale),
      darkTheme: AppTheme.darkThemeFor(locale),
      themeMode: themeMode,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: home,
    ),
  );
}

void main() {
  setUpAll(_loadRealFonts);

  group('Hotfix banner & error state goldens (real Inter + NotoSansArabic)', () {
    const variants = <(String, ThemeMode, Locale)>[
      ('light_en', ThemeMode.light, Locale('en')),
      ('light_ar', ThemeMode.light, Locale('ar')),
      ('dark_en', ThemeMode.dark, Locale('en')),
      ('dark_ar', ThemeMode.dark, Locale('ar')),
    ];

    for (final (suffix, themeMode, locale) in variants) {
      final isArabic = locale.languageCode == 'ar';

      testWidgets('workout_unavailable_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              workoutExecutionControllerProvider.overrideWith(
                (ref) => WorkoutExecutionController(
                  repository: const BackendBlockedWorkoutSessionRepository(),
                  localStore: _MemoryWorkoutStore(),
                  traineeId: 'trainee-1',
                ),
              ),
            ],
            home: WorkoutExecutionPage(selection: _sampleSelection(isArabic)),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/workout_unavailable_$suffix.png'),
        );
      });

      testWidgets('workout_error_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              workoutExecutionControllerProvider.overrideWith(
                (ref) => WorkoutExecutionController(
                  repository: const _FailingWorkoutRepository(),
                  localStore: _MemoryWorkoutStore(),
                  traineeId: 'trainee-1',
                ),
              ),
            ],
            home: WorkoutExecutionPage(selection: _sampleSelection(isArabic)),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/workout_error_$suffix.png'),
        );
      });
    }

    for (final (suffix, themeMode, locale) in const <(String, ThemeMode, Locale)>[
      ('light_en', ThemeMode.light, Locale('en')),
      ('dark_ar', ThemeMode.dark, Locale('ar')),
    ]) {
      final isArabic = locale.languageCode == 'ar';

      testWidgets('trainer_builder_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final service = _GoldenTrainerPlanService(isArabic: isArabic);
        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: TrainerPlansForTraineePage(
              trainee: {
                'id': 'trainee-1',
                'full_name': isArabic ? 'عمر خالد' : 'Omar Khaled',
              },
              service: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Expand plan, expand day, and trigger error SnackBar above FAB.
        await tester.tap(
          find.text(
            isArabic
                ? 'برنامج القوة والتضخيم للأسبوع الأول'
                : 'Strength & Hypertrophy Block',
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(isArabic ? 'الصدر والترايسبس' : 'Chest & triceps'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(isArabic ? 'إضافة تمرين' : 'Add exercise'));
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/trainer_builder_$suffix.png'),
        );
      });

      testWidgets('mandatory_reset_banner_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: const ResetPasswordPage(isMandatory: true),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/mandatory_reset_banner_$suffix.png'),
        );
      });
    }
  });
}
