import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../helpers/golden_helpers.dart';

class _MockAuthService extends Mock implements AuthService {}

class _GoldenTraineePlansReader implements TraineePlansReader {
  const _GoldenTraineePlansReader({required this.isArabic});
  final bool isArabic;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => [
        {
          'id': 'plan-1',
          'name': isArabic ? 'خطة القوة الأساسية' : 'Strength Foundation',
          'duration_type': 'weekly',
          'workout_days': [
            {
              'id': 'day-1',
              'name': isArabic ? 'الصدر والترايسبس' : 'Chest & Triceps',
              'day_of_week': 1,
              'sort_order': 0,
              'workout_plan_exercises': [
                {
                  'id': 'wpe-1',
                  'exercise_id': 'ex-1',
                  'sets': 4,
                  'repetitions': 8,
                  'sort_order': 0,
                  'notes': isArabic ? 'نزول بطيء مع ثبات' : 'Controlled tempo',
                  'exercise': {
                    'id': 'ex-1',
                    'name': isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
                    'description': isArabic
                        ? 'اخفض البار ببطء نحو منتصف الصدر ثم ادفع للأعلى بثبات.'
                        : 'Lower the barbell with control to mid-chest and press up cleanly.',
                    'image_url':
                        'https://lh3.googleusercontent.com/d/1DemoBenchPressImage0001',
                    'video_url':
                        'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
                  },
                },
                {
                  'id': 'wpe-2',
                  'exercise_id': 'ex-2',
                  'sets': 3,
                  'repetitions': 12,
                  'sort_order': 1,
                  'exercise': {
                    'id': 'ex-2',
                    'name': isArabic ? 'ترايسبس بالحبل' : 'Cable Tricep Pushdown',
                    'description': null,
                    'image_url': null,
                    'video_url': null,
                  },
                },
              ],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => const [];
}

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
  late Uint8List demoImageBytes;
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;

  setUpAll(() async {
    await loadRealGoldenFonts();
    demoImageBytes = generateExerciseDemoPng();
  });

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    when(() => authService.currentSession).thenReturn(null);
    when(() => authService.currentUser).thenReturn(null);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => authStream.stream);
  });

  tearDown(() async {
    await authStream.close();
  });

  group('Phase 3a visual goldens (real fonts + in-memory test image bytes)', () {
    const variants = <(String, ThemeMode, Locale)>[
      ('light_en', ThemeMode.light, Locale('en')),
      ('dark_ar', ThemeMode.dark, Locale('ar')),
    ];

    for (final (suffix, themeMode, locale) in variants) {
      final isArabic = locale.languageCode == 'ar';

      testWidgets('login_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              authServiceProvider.overrideWithValue(authService),
            ],
            home: const LoginPage(),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/login_$suffix.png'),
        );
      });

      testWidgets('trainee_workout_media_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              traineePlansReaderProvider.overrideWithValue(
                _GoldenTraineePlansReader(isArabic: isArabic),
              ),
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) => MemoryImage(demoImageBytes),
              ),
            ],
            home: Scaffold(
              appBar: AppBar(title: Text(isArabic ? 'التمرين' : 'Workout')),
              body: const TraineeFoundationPage(section: 1),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.text(isArabic ? 'خطة القوة الأساسية' : 'Strength Foundation'),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(isArabic ? 'الصدر والترايسبس' : 'Chest & Triceps'),
        );
        await tester.pumpAndSettle();

        // Ensure the in-memory test PNG finishes native codec decoding before snapshot.
        final imageWidgets = tester.widgetList<Image>(find.byType(Image)).toList();
        await tester.runAsync(() async {
          final ctx = tester.element(find.byType(TraineeFoundationPage));
          for (final img in imageWidgets) {
            await precacheImage(img.image, ctx);
          }
        });
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/trainee_workout_media_$suffix.png'),
        );
      });

      testWidgets('exercise_detail_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prescription = WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-1',
          name: isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
          order: 0,
          sets: 4,
          repetitions: 8,
          notes: isArabic
              ? 'نزول بطيء لمدة 3 ثوانٍ مع ثبات الكتفين.'
              : '3-second eccentric with shoulder blades retracted.',
          description: isArabic
              ? 'اخفض البار ببطء نحو منتصف الصدر ثم ادفع للأعلى مع الحفاظ على ثبات الجذع.'
              : 'Lower the barbell with control to mid-chest, pause briefly, and press up with a braced core.',
          imageUrl:
              'https://lh3.googleusercontent.com/d/1DemoBenchPressImage0001',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        );

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            overrides: [
              exerciseImageProviderOverrideProvider.overrideWithValue(
                (url, {required isThumbnail}) => MemoryImage(demoImageBytes),
              ),
              exerciseYoutubePlayerBuilderProvider.overrideWithValue(
                (context, videoId, {required startMuted}) => AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Container(
                    color: const Color(0xFF0F172A),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2563EB),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'YouTube · $videoId',
                          style: const TextStyle(
                            color: Color(0xFFE2E8F0),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            home: TraineeExerciseDetailPage(prescription: prescription),
          ),
        );
        await tester.pumpAndSettle();

        final detailImages = tester.widgetList<Image>(find.byType(Image)).toList();
        await tester.runAsync(() async {
          final ctx = tester.element(find.byType(TraineeExerciseDetailPage));
          for (final img in detailImages) {
            await precacheImage(img.image, ctx);
          }
        });
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/exercise_detail_$suffix.png'),
        );
      });
    }
  });
}
