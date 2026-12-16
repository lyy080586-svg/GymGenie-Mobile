import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/trainee_workout_tab.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/exercise_thumbnail.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

final Uint8List _testPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider(this.id);
  final String id;

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FailingImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(Exception('Simulated thumbnail load failure')),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _FailingImageProvider && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

Widget _wrap({
  required Widget child,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  ExerciseImageProviderOverride? imageOverride,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      if (imageOverride != null)
        exerciseImageProviderOverrideProvider.overrideWithValue(imageOverride),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.lightThemeFor(locale),
      darkTheme: AppTheme.darkThemeFor(locale),
      themeMode: themeMode,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, childWidget) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: childWidget!,
      ),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  group('WorkoutPlanDisplayHelper unit tests', () {
    test('resolveThumbnail mirrors image > YouTube > external video > placeholder',
        () {
      // 1. Google Drive image + YouTube video -> prefers image, marks hasVideo
      final driveWithVideo = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: 'https://drive.google.com/file/d/1AbCdEfGhIjKlMnOpQrStUvWx/view',
        videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
      );
      expect(driveWithVideo.kind, WorkoutThumbnailKind.image);
      expect(driveWithVideo.hasImage, isTrue);
      expect(driveWithVideo.hasVideo, isTrue);
      expect(
        driveWithVideo.primaryUrl,
        'https://lh3.googleusercontent.com/d/1AbCdEfGhIjKlMnOpQrStUvWx=w240',
      );
      expect(
        driveWithVideo.fallbackUrl,
        'https://drive.google.com/thumbnail?id=1AbCdEfGhIjKlMnOpQrStUvWx&sz=w240',
      );

      // 2. No image + YouTube video -> YouTube static thumbnail
      final ytOnly = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: null,
        videoUrl: 'https://youtu.be/dQw4w9WgXcQ?t=12',
      );
      expect(ytOnly.kind, WorkoutThumbnailKind.youtubeVideo);
      expect(ytOnly.hasImage, isFalse);
      expect(ytOnly.hasVideo, isTrue);
      expect(
        ytOnly.primaryUrl,
        'https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
      );
      expect(
        ytOnly.fallbackUrl,
        'https://img.youtube.com/vi/dQw4w9WgXcQ/default.jpg',
      );

      // 3. No image + non-YouTube HTTPS video -> externalVideo placeholder
      final externalVideo = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: 'http://insecure.example.com/img.png',
        videoUrl: 'https://vimeo.com/123456789',
      );
      expect(externalVideo.kind, WorkoutThumbnailKind.externalVideo);
      expect(externalVideo.hasImage, isFalse);
      expect(externalVideo.hasVideo, isTrue);
      expect(externalVideo.primaryUrl, isNull);

      // 4. Neither valid image nor valid video -> dumbbell placeholder
      final none = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: 'javascript:alert(1)',
        videoUrl: 'http://youtube.com/watch?v=dQw4w9WgXcQ',
      );
      expect(none.kind, WorkoutThumbnailKind.placeholder);
      expect(none.hasImage, isFalse);
      expect(none.hasVideo, isFalse);
      expect(none.primaryUrl, isNull);
    });

    test('WorkoutPlanDisplaySummary computes totals, today selection, and preview strip',
        () {
      // Monday: DateTime(2026, 12, 14).weekday % 7 == 1
      final monday = DateTime(2026, 12, 14);
      final planRow = <String, dynamic>{
        'id': 'plan-1',
        'name': 'Push Pull Legs',
        'duration_type': 'weekly',
        'is_active': true,
        'estimated_duration_minutes': 50,
        'workout_days': [
          {
            'id': 'day-sun',
            'name': 'Pull Day',
            'day_of_week': 0,
            'sort_order': 0,
            'workout_plan_exercises': [
              {
                'id': 'wpe-0',
                'exercise_id': 'ex-0',
                'sets': 3,
                'repetitions': 12,
                'sort_order': 0,
                'exercise': {
                  'id': 'ex-0',
                  'name': 'Lat Pulldown',
                  'muscle_group': 'back',
                  'image_url': null,
                  'video_url': null,
                },
              },
            ],
          },
          {
            'id': 'day-mon',
            'name': 'Push Day',
            'day_of_week': 1,
            'sort_order': 1,
            'workout_plan_exercises': [
              {
                'id': 'wpe-1',
                'exercise_id': 'ex-1',
                'sets': 4,
                'repetitions': 10,
                'rest_seconds': 90,
                'sort_order': 0,
                'exercise': {
                  'id': 'ex-1',
                  'name': 'Bench Press',
                  'muscle_group': 'chest',
                  'image_url': 'https://cdn.example.com/bench.jpg',
                  'video_url': 'https://youtu.be/dQw4w9WgXcQ',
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
                  'name': 'Incline Press',
                  'muscle_group': 'Chest',
                  'image_url': 'https://cdn.example.com/bench.jpg', // duplicate URL
                  'video_url': null,
                },
              },
              {
                'id': 'wpe-3',
                'exercise_id': 'ex-3',
                'sets': 3,
                'repetitions': 15,
                'sort_order': 2,
                'exercise': {
                  'id': 'ex-3',
                  'name': 'Tricep Pushdown',
                  'muscle_group': 'triceps',
                  'image_url': null,
                  'video_url': 'https://www.youtube.com/watch?v=abcdefghijk',
                },
              },
            ],
          },
        ],
      };

      final summary = WorkoutPlanDisplaySummary.fromRow(planRow, now: monday);
      expect(summary.totalExercises, 4);
      expect(summary.days.length, 2);
      expect(summary.hasTodayWorkout, isTrue);
      expect(summary.todayDayIndex, 1);
      expect(summary.defaultSelectedDayIndex, 1);
      expect(summary.estimatedDurationMinutes, 50);

      final pushDay = summary.days[1];
      expect(pushDay.isToday, isTrue);
      expect(pushDay.exerciseCount, 3);
      expect(pushDay.totalSets, 10);
      // Muscle groups deduplicated case-insensitively
      expect(pushDay.muscleGroups, ['chest', 'triceps']);
      expect(pushDay.items.first.restSeconds, 90);

      // Preview strip prioritizes real thumbnails & deduplicates identical URLs
      expect(summary.previewMedia.length, 3);
      expect(summary.previewMedia[0].primaryUrl, 'https://cdn.example.com/bench.jpg');
      expect(
        summary.previewMedia[1].primaryUrl,
        'https://img.youtube.com/vi/abcdefghijk/hqdefault.jpg',
      );
      expect(summary.previewMedia[2].kind, WorkoutThumbnailKind.placeholder);
    });

    test('localizes muscle groups and plurals cleanly in EN and AR', () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      final ar = await AppLocalizations.delegate.load(const Locale('ar'));

      expect(WorkoutPlanDisplayHelper.localizeMuscleGroup('back', en), 'Back');
      expect(WorkoutPlanDisplayHelper.localizeMuscleGroup('back', ar), 'الظهر');
      expect(WorkoutPlanDisplayHelper.localizeMuscleGroup('chest', ar), 'الصدر');
      expect(WorkoutPlanDisplayHelper.formatDayCount(1, ar), 'يوم واحد');
      expect(WorkoutPlanDisplayHelper.formatDayCount(2, ar), 'يومان');
      expect(WorkoutPlanDisplayHelper.formatDayCount(5, ar), '5 أيام');
      expect(WorkoutPlanDisplayHelper.formatSetCount(1, en), '1 set');
      expect(WorkoutPlanDisplayHelper.formatSetCount(12, ar), '12 مجموعة');
      expect(WorkoutPlanDisplayHelper.formatRestDuration(120, en), '2 min rest');
      expect(WorkoutPlanDisplayHelper.formatRestDuration(90, ar), 'راحة 90 ث');
    });
  });

  group('WorkoutExerciseThumbnail fallback states', () {
    testWidgets('shows image + play overlay when both image and video exist',
        (tester) async {
      final media = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: 'https://cdn.example.com/squat.jpg',
        videoUrl: 'https://youtu.be/dQw4w9WgXcQ',
      );
      await tester.pumpWidget(
        _wrap(
          imageOverride: (_, {required isThumbnail}) => MemoryImage(_testPng),
          child: WorkoutExerciseThumbnail(
            media: media,
            semanticLabel: 'Back Squat',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey(
            'workout-thumbnail-image:https://cdn.example.com/squat.jpg',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workout-thumbnail-play-badge')),
        findsOneWidget,
      );
    });

    testWidgets('shows YouTube thumbnail + play overlay when only YouTube video exists',
        (tester) async {
      final media = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: null,
        videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
      );
      await tester.pumpWidget(
        _wrap(
          imageOverride: (_, {required isThumbnail}) => MemoryImage(_testPng),
          child: WorkoutExerciseThumbnail(
            media: media,
            semanticLabel: 'Pull Up',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey(
            'workout-thumbnail-image:https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workout-thumbnail-play-badge')),
        findsOneWidget,
      );
    });

    testWidgets('shows video placeholder when external HTTPS video has no image',
        (tester) async {
      final media = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: null,
        videoUrl: 'https://vimeo.com/987654321',
      );
      await tester.pumpWidget(
        _wrap(
          child: WorkoutExerciseThumbnail(
            media: media,
            semanticLabel: 'Row',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('workout-thumbnail-video-placeholder')),
        findsOneWidget,
      );
    });

    testWidgets('shows dumbbell placeholder when neither image nor video exists',
        (tester) async {
      final media = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: null,
        videoUrl: null,
      );
      await tester.pumpWidget(
        _wrap(
          child: WorkoutExerciseThumbnail(
            media: media,
            semanticLabel: 'Plank',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('workout-thumbnail-placeholder')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workout-thumbnail-play-badge')),
        findsNothing,
      );
    });

    testWidgets('falls back cleanly to dumbbell placeholder when image fails to load',
        (tester) async {
      final media = WorkoutPlanDisplayHelper.resolveThumbnail(
        imageUrl: 'https://cdn.example.com/broken.jpg',
        videoUrl: null,
      );
      await tester.pumpWidget(
        _wrap(
          imageOverride: (url, {required isThumbnail}) =>
              _FailingImageProvider(url),
          child: WorkoutExerciseThumbnail(
            media: media,
            semanticLabel: 'Broken Image Exercise',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('workout-thumbnail-placeholder')),
        findsOneWidget,
      );
    });
  });

  group('TraineeWorkoutTab redesigned display & preserved callbacks', () {
    testWidgets(
        'defaults to today, switches days/plans, and invokes exact unchanged callbacks',
        (tester) async {
      WorkoutPlanSelection? openedWorkout;
      WorkoutExercisePrescription? openedExercise;
      final monday = DateTime(2026, 12, 14); // weekday % 7 == 1

      final plans = <Map<String, dynamic>>[
        {
          'id': 'plan-1',
          'name': 'Strength Block',
          'duration_type': 'weekly',
          'is_active': true,
          'workout_days': [
            {
              'id': 'day-sun',
              'name': 'Rest & Mobility',
              'day_of_week': 0,
              'sort_order': 0,
              'workout_plan_exercises': const <Map<String, dynamic>>[],
            },
            {
              'id': 'day-mon',
              'name': 'Upper Push',
              'day_of_week': 1,
              'sort_order': 1,
              'workout_plan_exercises': [
                {
                  'id': 'wpe-1',
                  'exercise_id': 'ex-1',
                  'sets': 4,
                  'repetitions': 8,
                  'sort_order': 0,
                  'notes': 'Slow eccentric',
                  'exercise': {
                    'id': 'ex-1',
                    'name': 'Barbell Bench Press',
                    'description': 'Mid-chest touch.',
                    'image_url': 'https://cdn.example.com/bench.jpg',
                    'video_url': 'https://youtu.be/dQw4w9WgXcQ',
                  },
                },
              ],
            },
          ],
        },
        {
          'id': 'plan-2',
          'name': 'Empty Plan',
          'duration_type': 'monthly',
          'is_active': true,
          'workout_days': const <Map<String, dynamic>>[],
        },
      ];

      await tester.pumpWidget(
        _wrap(
          imageOverride: (_, {required isThumbnail}) => MemoryImage(_testPng),
          child: TraineeWorkoutTab(
            plans: plans,
            nowOverride: monday,
            onRefresh: () async {},
            onOpenWorkout: (selection) => openedWorkout = selection,
            onOpenExercise: (prescription) => openedExercise = prescription,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Today's workout (Monday -> Upper Push) is selected by default
      expect(find.text('Strength Block'), findsOneWidget);
      expect(find.text('Barbell Bench Press'), findsOneWidget);

      // Tapping exercise invokes onOpenExercise with exact prescription
      await tester.tap(find.text('Barbell Bench Press'));
      await tester.pumpAndSettle();
      expect(openedExercise, isNotNull);
      expect(openedExercise!.planExerciseId, 'wpe-1');
      expect(openedExercise!.exerciseId, 'ex-1');
      expect(openedExercise!.sets, 4);
      expect(openedExercise!.repetitions, 8);

      // Pressing Start workout invokes onOpenWorkout with exact selection
      await tester.tap(find.text('Start workout'));
      await tester.pumpAndSettle();
      expect(openedWorkout, isNotNull);
      expect(openedWorkout!.planId, 'plan-1');
      expect(openedWorkout!.dayId, 'day-mon');
      expect(openedWorkout!.exercises.length, 1);

      // Switching to an empty day shows friendly empty state (no dashes)
      await tester.tap(find.text('Rest & Mobility'));
      await tester.pumpAndSettle();
      expect(find.text('No exercises planned for this day'), findsOneWidget);

      // Switching to a plan with no days shows friendly message
      await tester.tap(find.text('Empty Plan'));
      await tester.pumpAndSettle();
      expect(find.text('No workout days in this plan yet'), findsOneWidget);
    });

    testWidgets(
        'renders cleanly without overflow in Arabic RTL dark mode (320dp @ 1.3x) and wide web (1200dp)',
        (tester) async {
      final monday = DateTime(2026, 12, 14);
      final plans = <Map<String, dynamic>>[
        {
          'id': 'plan-1',
          'name': 'خطة القوة الأساسية',
          'duration_type': 'monthly',
          'is_active': true,
          'workout_days': [
            {
              'id': 'day-1',
              'name': 'الصدر والترايسبس',
              'day_of_week': 1,
              'sort_order': 0,
              'workout_plan_exercises': [
                {
                  'id': 'wpe-1',
                  'exercise_id': 'ex-1',
                  'sets': 4,
                  'repetitions': 10,
                  'sort_order': 0,
                  'exercise': {
                    'id': 'ex-1',
                    'name': 'ضغط صدر بالبار',
                    'image_url': 'https://cdn.example.com/bench.jpg',
                    'video_url': 'https://youtu.be/dQw4w9WgXcQ',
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
                    'name': 'دفع الترايسبس بالكابل',
                    'image_url': null,
                    'video_url': null,
                  },
                },
              ],
            },
          ],
        },
      ];

      // 1. Compact 320dp Arabic RTL dark mode at 1.3x text scale
      tester.view.physicalSize = const ui.Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
          imageOverride: (_, {required isThumbnail}) => MemoryImage(_testPng),
          child: TraineeWorkoutTab(
            plans: plans,
            nowOverride: monday,
            onRefresh: () async {},
            onOpenWorkout: (_) {},
            onOpenExercise: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('شهري'), findsOneWidget);
      expect(find.text('ضغط صدر بالبار'), findsOneWidget);

      // 2. Wide 1200dp screen (two-column exercise grid)
      tester.view.physicalSize = const ui.Size(1200, 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
