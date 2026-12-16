import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/guided_workout_page.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../helpers/golden_helpers.dart';

class _SeededGuidedStore implements GuidedWorkoutLocalStore {
  _SeededGuidedStore([this._snapshot]);

  GuidedWorkoutState? _snapshot;

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async => _snapshot;

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    _snapshot = state;
  }

  @override
  Future<void> clear(String traineeId) async {
    _snapshot = null;
  }
}

class _MockUser extends Mock implements sb.User {}

class _StaticAuthNotifier extends StateNotifier<AppAuthState>
    implements AuthNotifier {
  _StaticAuthNotifier(sb.User user)
      : super(AppAuthState(status: AuthStatus.authenticated, user: user));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WorkoutPlanSelection _guidedSelection(bool isArabic) => WorkoutPlanSelection(
      planId: 'plan-guided-1',
      planName: isArabic ? 'برنامج القوة والتضخيم' : 'Strength & Hypertrophy',
      dayId: 'day-guided-1',
      dayName: isArabic ? 'الصدر والترايسبس' : 'Chest & Triceps',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'pe-1',
          exerciseId: 'ex-1',
          name: isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
          order: 0,
          sets: 4,
          repetitions: 12,
          notes: isArabic
              ? 'نزول بطيء لمدة 3 ثوانٍ مع ثبات الكتفين.'
              : '3-second eccentric with shoulder blades retracted.',
          description: isArabic
              ? 'اخفض البار ببطء نحو منتصف الصدر ثم ادفع للأعلى بثبات.'
              : 'Lower the barbell with control to mid-chest and press up cleanly.',
          imageUrl: 'https://lh3.googleusercontent.com/d/1DemoBenchPress00001',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-2',
          exerciseId: 'ex-2',
          name: isArabic ? 'ضغط مائل بالدمبل' : 'Incline Dumbbell Press',
          order: 1,
          sets: 3,
          repetitions: 10,
          imageUrl: 'https://lh3.googleusercontent.com/d/1DemoInclinePress0002',
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-3',
          exerciseId: 'ex-3',
          name: isArabic ? 'ترايسبس بالحبل' : 'Cable Tricep Pushdown',
          order: 2,
          sets: 3,
          repetitions: 15,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-4',
          exerciseId: 'ex-4',
          name: isArabic ? 'إحماء الكتف (بدون مجموعات)' : 'Shoulder Warmup',
          order: 3,
          sets: 0,
          repetitions: 0,
        ),
      ],
    );

Widget _goldenApp({
  required Locale locale,
  required ThemeMode themeMode,
  required Widget home,
  required _SeededGuidedStore store,
  required DateTime now,
  required Uint8List demoImageBytes,
  required sb.User user,
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authNotifierProvider.overrideWith((_) => _StaticAuthNotifier(user)),
      workoutPersistenceEnabledProvider.overrideWithValue(false),
      guidedWorkoutLocalStoreProvider.overrideWithValue(store),
      guidedWorkoutClockProvider.overrideWithValue(() => now),
      restEndedFeedbackProvider.overrideWithValue(() async {}),
      exerciseImageProviderOverrideProvider.overrideWithValue(
        (url, {required isThumbnail}) {
          if (url.contains('img.youtube.com')) return null;
          return MemoryImage(demoImageBytes);
        },
      ),
      exerciseYoutubePlayerBuilderProvider.overrideWithValue(
        (_, videoId, {required startMuted}) => AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            color: const Color(0xFF0F172A),
            alignment: Alignment.center,
            child: Text(
              'YouTube · $videoId',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ),
      ),
    ],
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

Future<void> _precacheRenderedImages(WidgetTester tester) async {
  final images = tester.widgetList<Image>(find.byType(Image)).toList();
  if (images.isEmpty) return;
  await tester.runAsync(() async {
    final ctx = tester.element(find.byType(GuidedWorkoutPage));
    for (final img in images) {
      await precacheImage(img.image, ctx);
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  late Uint8List demoImageBytes;
  late _MockUser user;
  final fixedNow = DateTime(2026, 12, 15, 10, 0);

  setUpAll(() async {
    await loadRealGoldenFonts();
    demoImageBytes = generateExerciseDemoPng();
  });

  setUp(() {
    user = _MockUser();
    when(() => user.id).thenReturn('trainee-golden-1');
  });

  group('Guided workout goldens (real fonts + in-memory test image bytes)', () {
    const allFour = <(String, ThemeMode, Locale)>[
      ('light_en', ThemeMode.light, Locale('en')),
      ('light_ar', ThemeMode.light, Locale('ar')),
      ('dark_en', ThemeMode.dark, Locale('en')),
      ('dark_ar', ThemeMode.dark, Locale('ar')),
    ];

    for (final (suffix, themeMode, locale) in allFour) {
      final isArabic = locale.languageCode == 'ar';
      testWidgets('guided_set_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final selection = _guidedSelection(isArabic);
        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: GuidedWorkoutPage(selection: selection),
            store: _SeededGuidedStore(),
            now: fixedNow,
            demoImageBytes: demoImageBytes,
            user: user,
          ),
        );
        await tester.pumpAndSettle();
        await _precacheRenderedImages(tester);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/guided_set_$suffix.png'),
        );
      });

      testWidgets('guided_video_card_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final selection = _guidedSelection(isArabic);
        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: GuidedWorkoutPage(selection: selection),
            store: _SeededGuidedStore(),
            now: fixedNow,
            demoImageBytes: demoImageBytes,
            user: user,
          ),
        );
        await tester.pumpAndSettle();
        await _precacheRenderedImages(tester);

        // Scroll down so the full YouTube thumbnail placeholder card sits
        // inside the Expanded scroll area while counters stay pinned on top
        // and Complete set stays pinned below with zero overlap.
        await tester.drag(
          find.byKey(const ValueKey('guided-set-scroll-view')),
          const Offset(0, -320),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/guided_video_card_$suffix.png'),
        );
      });
    }

    const pairVariants = <(String, ThemeMode, Locale)>[
      ('light_en', ThemeMode.light, Locale('en')),
      ('dark_ar', ThemeMode.dark, Locale('ar')),
    ];

    for (final (suffix, themeMode, locale) in pairVariants) {
      final isArabic = locale.languageCode == 'ar';

      testWidgets('guided_rest_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final selection = _guidedSelection(isArabic);
        // Seed rest snapshot with 1:30 remaining out of 2:00.
        final started = GuidedWorkoutEngine.start(
          selection,
          nowUtc: fixedNow.subtract(const Duration(seconds: 30)).toUtc(),
          nowLocal: fixedNow,
        )!;
        final resting = GuidedWorkoutEngine.completeSet(
          started,
          fixedNow.subtract(const Duration(seconds: 30)).toUtc(),
        );

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: GuidedWorkoutPage(selection: selection),
            store: _SeededGuidedStore(resting),
            now: fixedNow,
            demoImageBytes: demoImageBytes,
            user: user,
          ),
        );
        await tester.pumpAndSettle();
        await _precacheRenderedImages(tester);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/guided_rest_$suffix.png'),
        );
      });

      testWidgets('guided_overview_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final selection = _guidedSelection(isArabic);
        // Complete all 4 sets of Exercise 1 so overview shows Done, Current, Pending, and No sets.
        var snapshot = GuidedWorkoutEngine.start(
          selection,
          nowUtc: fixedNow.subtract(const Duration(minutes: 10)).toUtc(),
          nowLocal: fixedNow,
        )!;
        for (var i = 0; i < 4; i++) {
          snapshot = GuidedWorkoutEngine.endRest(
            GuidedWorkoutEngine.completeSet(
              snapshot,
              fixedNow.subtract(Duration(minutes: 9 - i)).toUtc(),
            ),
          );
        }

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: GuidedWorkoutPage(selection: selection),
            store: _SeededGuidedStore(snapshot),
            now: fixedNow,
            demoImageBytes: demoImageBytes,
            user: user,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('guided-overview-button')));
        await tester.pumpAndSettle();
        await _precacheRenderedImages(tester);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/guided_overview_$suffix.png'),
        );
      });

      testWidgets('guided_summary_$suffix', (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final selection = _guidedSelection(isArabic);
        var snapshot = GuidedWorkoutEngine.start(
          selection,
          nowUtc: fixedNow.subtract(const Duration(minutes: 24)).toUtc(),
          nowLocal: fixedNow,
        )!;
        for (var i = 0; i < 4; i++) {
          snapshot = GuidedWorkoutEngine.endRest(
            GuidedWorkoutEngine.completeSet(
              snapshot,
              fixedNow.subtract(Duration(minutes: 20 - i)).toUtc(),
            ),
          );
        }

        await tester.pumpWidget(
          _goldenApp(
            locale: locale,
            themeMode: themeMode,
            home: GuidedWorkoutPage(selection: selection),
            store: _SeededGuidedStore(snapshot),
            now: fixedNow,
            demoImageBytes: demoImageBytes,
            user: user,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('guided-end-button')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(isArabic ? 'إنهاء التمرين' : 'End workout'),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/guided_summary_$suffix.png'),
        );
      });
    }

    testWidgets('guided_set_compact_light_en (320x568 at 1.3x text scale)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final selection = _guidedSelection(false);
      await tester.pumpWidget(
        _goldenApp(
          locale: const Locale('en'),
          themeMode: ThemeMode.light,
          home: GuidedWorkoutPage(selection: selection),
          store: _SeededGuidedStore(),
          now: fixedNow,
          demoImageBytes: demoImageBytes,
          user: user,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      await _precacheRenderedImages(tester);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/guided_set_compact_light_en.png'),
      );
    });
  });
}
