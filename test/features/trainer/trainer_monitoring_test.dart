import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/data/trainer_monitoring_repository.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_performance_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_progress_photos_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _FakeTrainerMonitoringRepository implements TrainerMonitoringRepository {
  _FakeTrainerMonitoringRepository({
    this.trainees = const [],
    Map<String, TrainerPerformanceReport>? reports,
    Map<String, TrainerProgressPhotoPair>? photos,
    this.performanceError,
    this.photosError,
  })  : _reports = reports ?? const {},
        _photos = photos ?? const {};

  List<AssignedTraineeSummary> trainees;
  final Map<String, TrainerPerformanceReport> _reports;
  final Map<String, TrainerProgressPhotoPair> _photos;
  Object? performanceError;
  Object? photosError;

  int performanceCalls = 0;
  int photosCalls = 0;

  @override
  Future<List<AssignedTraineeSummary>> fetchAssignedTrainees() async => trainees;

  @override
  Future<TrainerPerformanceReport> fetchPerformanceReport(
    String traineeId, {
    int days = 30,
    int? year,
  }) async {
    performanceCalls++;
    if (performanceError != null) throw performanceError!;
    return _reports[traineeId] ??
        TrainerPerformanceReport.empty(traineeId, year: year ?? 2026);
  }

  @override
  Future<TrainerProgressPhotoPair> fetchProgressPhotos(String traineeId) async {
    photosCalls++;
    if (photosError != null) throw photosError!;
    return _photos[traineeId] ?? TrainerProgressPhotoPair.empty;
  }
}

void main() {
  group('TrainerPerformanceCalculator unit tests', () {
    test('fromRpcMap sanitizes nulls/NaN and sorts monthly summaries', () {
      final report = TrainerPerformanceCalculator.fromRpcMap(
        {
          'trainee_id': 't-1',
          'window_days': 30,
          'year': 2026,
          'completed_sessions': 6,
          'abandoned_sessions': 1,
          'scheduled_sessions': 8,
          'missed_sessions': 1,
          'adherence_rate': double.nan,
          'total_sets': 42,
          'total_reps': 410,
          'execution_breakdown': {
            'completed': 6,
            'partial': 1,
            'missed': 1,
            'completed_exercises': 18,
            'incomplete_exercises': 2,
            'skipped_exercises': 1,
          },
          'monthly_summaries': [
            {'month': 4, 'year': 2026, 'adherence_percentage': 90},
            {'month': 2, 'year': 2026, 'adherence_percentage': 75.5},
          ],
          'recent_sessions': const [],
        },
        fallbackTraineeId: 't-1',
      );

      expect(report.completedSessions, 6);
      expect(report.abandonedSessions, 1);
      expect(report.roundedAdherenceRate, 0); // NaN sanitized to 0
      expect(report.totalSets, 42);
      expect(report.totalReps, 410);
      expect(report.monthlySummaries.map((m) => m.month).toList(), [2, 4]);
    });

    test('aggregateFromRawTables mirrors Web calculation accurately', () {
      // Fixed Wednesday 2026-06-10 (weekday = 3 => JS dow = 3).
      final now = DateTime(2026, 6, 10, 12, 0);
      final report = TrainerPerformanceCalculator.aggregateFromRawTables(
        traineeId: 't-1',
        days: 7,
        year: 2026,
        now: now,
        rawActivePlans: [
          {
            'id': 'plan-1',
            'start_date': '2026-06-01',
            'end_date': null,
            'workout_days': [
              {'id': 'd-mon', 'day_of_week': 1},
              {'id': 'd-wed', 'day_of_week': 3},
            ],
          },
        ],
        rawSessions: [
          {
            'id': 'sess-1',
            'status': 'completed',
            'day_name_snapshot': 'Upper Body',
            'started_at': '2026-06-10T08:00:00Z',
            'ended_at': '2026-06-10T08:45:00Z',
            'exercise_logs': [
              {
                'id': 'el-1',
                'status': 'completed',
                'prescribed_sets': 3,
                'exercise': {'name': 'Bench Press'},
                'sort_order': 0,
                'set_logs': [
                  {
                    'id': 's-1',
                    'set_number': 1,
                    'actual_repetitions': 10,
                    'weight_kg': 60,
                    'is_completed': true,
                  },
                  {
                    'id': 's-2',
                    'set_number': 2,
                    'actual_repetitions': 10,
                    'weight_kg': 60,
                    'is_completed': true,
                  },
                  {
                    'id': 's-3',
                    'set_number': 3,
                    'actual_repetitions': 8,
                    'weight_kg': 60,
                    'is_completed': true,
                  },
                ],
              },
            ],
          },
        ],
        rawSummaries: [
          {'month': 6, 'year': 2026, 'adherence_percentage': 50},
        ],
      );

      // In a 7-day window there is 1 Monday and 1 Wednesday => 2 scheduled days.
      expect(report.scheduledSessions, 2);
      expect(report.completedSessions, 1);
      expect(report.abandonedSessions, 0);
      expect(report.missedSessions, 1);
      expect(report.adherenceRate, 50.0);
      expect(report.totalSets, 3);
      expect(report.totalReps, 28);
      expect(report.recentSessions.single.durationSeconds, 2700);
      expect(report.recentSessions.single.exercises.single.name, 'Bench Press');

      final donut = TrainerPerformanceCalculator.buildDonut(report);
      expect(donut.useSessionBreakdown, isTrue);
      expect(donut.total, 2);
      expect(donut.slices[0].value, 1);
      expect(donut.slices[2].value, 1);
    });

    test('buildDonut falls back to exercise breakdown when no scheduled days',
        () {
      const report = TrainerPerformanceReport(
        traineeId: 't-1',
        windowDays: 30,
        year: 2026,
        scheduledSessions: 0,
        executionBreakdown: ExecutionBreakdown(
          completedExercises: 4,
          incompleteExercises: 1,
          skippedExercises: 1,
        ),
      );

      final donut = TrainerPerformanceCalculator.buildDonut(report);
      expect(donut.useSessionBreakdown, isFalse);
      expect(donut.total, 6);
      expect(donut.slices[0].labelKey, 'Completed exercises');
      expect(donut.slices[1].labelKey, 'Incomplete exercises');
      expect(donut.slices[2].labelKey, 'Skipped exercises');
    });
  });

  group('TrainerProgressPhotoMapper unit tests', () {
    test('maps explicit before/after slots and validates storage paths', () {
      expect(
        TrainerProgressPhotoMapper.isValidStoragePath('t-1/uuid.jpg'),
        isTrue,
      );
      expect(
        TrainerProgressPhotoMapper.isValidStoragePath('../secret.jpg'),
        isFalse,
      );
      expect(
        TrainerProgressPhotoMapper.isValidStoragePath('t-1//uuid.jpg'),
        isFalse,
      );

      final pair = TrainerProgressPhotoMapper.mapRowsToSlots([
        {
          'id': 'p-1',
          'trainee_id': 't-1',
          'storage_path': 't-1/old.jpg',
          'slot': 'before',
          'taken_at': '2026-04-01T10:00:00Z',
        },
        {
          'id': 'p-2',
          'trainee_id': 't-1',
          'storage_path': 't-1/new.jpg',
          'slot': 'after',
          'taken_at': '2026-05-01T10:00:00Z',
        },
      ]);

      expect(pair.hasBoth, isTrue);
      expect(pair.before?.storagePath, 't-1/old.jpg');
      expect(pair.after?.storagePath, 't-1/new.jpg');
    });

    test('falls back chronologically for legacy rows without slot column', () {
      final pair = TrainerProgressPhotoMapper.mapRowsToSlots([
        {
          'id': 'p-3',
          'trainee_id': 't-1',
          'storage_path': 't-1/3.jpg',
          'uploaded_at': '2026-05-01T10:00:00Z',
        },
        {
          'id': 'p-1',
          'trainee_id': 't-1',
          'storage_path': 't-1/1.jpg',
          'uploaded_at': '2026-03-01T10:00:00Z',
        },
        {
          'id': 'p-2',
          'trainee_id': 't-1',
          'storage_path': 't-1/2.jpg',
          'uploaded_at': '2026-04-01T10:00:00Z',
        },
      ]);

      expect(pair.before?.storagePath, 't-1/2.jpg');
      expect(pair.after?.storagePath, 't-1/3.jpg');
    });
  });

  group('TrainerPerformancePage & TrainerProgressPhotosPage widget tests', () {
    const trainees = [
      AssignedTraineeSummary(
        id: 't-1',
        fullName: 'Omar Hassan',
        email: 'omar@gym.test',
      ),
      AssignedTraineeSummary(
        id: 't-2',
        fullName: 'Sara Ali',
        email: 'sara@gym.test',
      ),
    ];

    Widget wrapScreen({
      required Widget child,
      required TrainerMonitoringRepository repo,
      Locale locale = const Locale('en'),
      ThemeMode themeMode = ThemeMode.light,
      double textScale = 1.0,
    }) {
      return ProviderScope(
        overrides: [
          trainerMonitoringRepositoryProvider.overrideWithValue(repo),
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
          builder: (context, widget) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: widget!,
          ),
          home: Scaffold(body: child),
        ),
      );
    }

    testWidgets('Performance empty state shows zeros, retention note, and No data yet',
        (tester) async {
      final repo = _FakeTrainerMonitoringRepository(trainees: trainees);

      await tester.pumpWidget(
        wrapScreen(
          child: const TrainerPerformancePage(
            yearOverride: 2026,
            showModeSwitcher: false,
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Performance Monitoring'), findsOneWidget);
      expect(find.text('Omar Hassan'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('0'), findsNWidgets(3));
      expect(find.textContaining('30-day window active'), findsOneWidget);
      expect(find.text('No data yet'), findsNWidgets(2));
      expect(find.text('No monthly summaries yet.'), findsOneWidget);
      expect(find.text('NaN'), findsNothing);
      expect(find.text('—'), findsNothing);
    });

    testWidgets('Performance populated state expands recent session and switches trainee',
        (tester) async {
      final repo = _FakeTrainerMonitoringRepository(
        trainees: trainees,
        reports: {
          't-1': TrainerPerformanceReport(
            traineeId: 't-1',
            windowDays: 30,
            year: 2026,
            completedSessions: 5,
            abandonedSessions: 1,
            scheduledSessions: 8,
            missedSessions: 2,
            adherenceRate: 62.5,
            totalSets: 36,
            totalReps: 360,
            executionBreakdown: const ExecutionBreakdown(
              completed: 5,
              partial: 1,
              missed: 2,
            ),
            monthlySummaries: const [
              MonthlyAdherencePoint(
                month: 5,
                year: 2026,
                adherencePercentage: 88,
              ),
              MonthlyAdherencePoint(
                month: 6,
                year: 2026,
                adherencePercentage: 63,
              ),
            ],
            recentSessions: [
              PerformanceRecentSession(
                id: 's-1',
                dayName: 'Push Day',
                status: 'completed',
                startedAt: DateTime(2026, 6, 8, 9, 0),
                durationSeconds: 1800,
                setsPlanned: 4,
                setsCompleted: 4,
                exercisesPlanned: 1,
                exercisesCompleted: 1,
                repsCompleted: 40,
                exercises: const [
                  PerformanceSessionExercise(
                    id: 'ex-1',
                    name: 'Incline Press',
                    status: 'completed',
                    prescribedSets: 4,
                    prescribedRepetitions: 10,
                    completedSets: 4,
                    completedReps: 40,
                    sortOrder: 0,
                    sets: [
                      PerformanceSessionSet(
                        id: 'set-1',
                        setNumber: 1,
                        actualRepetitions: 10,
                        weightKg: 50,
                        isCompleted: true,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          't-2': const TrainerPerformanceReport(
            traineeId: 't-2',
            windowDays: 30,
            year: 2026,
            completedSessions: 9,
            adherenceRate: 90,
            totalSets: 90,
            totalReps: 900,
          ),
        },
      );

      await tester.pumpWidget(
        wrapScreen(
          child: const TrainerPerformancePage(
            yearOverride: 2026,
            showModeSwitcher: false,
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('63%'), findsOneWidget);
      expect(find.text('36'), findsOneWidget);
      expect(find.text('360'), findsOneWidget);

      // Expand recent session to see exercise & set log.
      final sessionTitle = find.text('Push Day');
      await tester.ensureVisible(sessionTitle);
      await tester.tap(sessionTitle);
      await tester.pumpAndSettle();
      expect(find.text('Incline Press'), findsOneWidget);
      expect(find.text('Set 1: 10 reps · 50 kg'), findsOneWidget);

      // Switch trainee via searchable bottom sheet.
      final selector = find.byKey(const ValueKey('trainer-trainee-selector'));
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('trainee-selector-search')),
        'Sara',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sara Ali'));
      await tester.pumpAndSettle();

      expect(find.text('90%'), findsOneWidget);
      expect(find.text('900'), findsOneWidget);
    });

    testWidgets('Performance error state shows Retry and recovers',
        (tester) async {
      final repo = _FakeTrainerMonitoringRepository(
        trainees: trainees,
        performanceError: const NetworkException(),
      );

      await tester.pumpWidget(
        wrapScreen(
          child: const TrainerPerformancePage(
            yearOverride: 2026,
            showModeSwitcher: false,
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load performance data.'), findsOneWidget);
      repo.performanceError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repo.performanceCalls, 2);
      expect(find.text('Completed sessions'), findsOneWidget);
    });

    testWidgets('Progress Photos empty state shows confidential banner and Web-matching copy',
        (tester) async {
      final repo = _FakeTrainerMonitoringRepository(trainees: trainees);

      await tester.pumpWidget(
        wrapScreen(
          child: const TrainerProgressPhotosPage(showModeSwitcher: false),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('trainer-photos-confidential-banner')),
        findsOneWidget,
      );
      expect(find.text('No progress photos uploaded yet'), findsOneWidget);
      expect(find.text('Rolling 2-photo limit'), findsOneWidget);
      expect(find.text('No Before photo yet'), findsOneWidget);
      expect(find.text('No After photo yet'), findsOneWidget);
      expect(
        find.text(
          'The trainee can upload their progress photos through the GymGenie Mobile app.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Progress Photos renders cleanly on narrow (390px) and wide (1200px) and Arabic RTL dark mode',
        (tester) async {
      final repo = _FakeTrainerMonitoringRepository(
        trainees: trainees,
        photos: {
          't-1': TrainerProgressPhotoPair(
            before: TrainerProgressPhotoItem(
              id: 'p-1',
              traineeId: 't-1',
              storagePath: 't-1/before.jpg',
              slot: 'before',
              takenAt: DateTime(2026, 4, 5),
              signedUrl: 'https://example.invalid/before.jpg',
            ),
            after: TrainerProgressPhotoItem(
              id: 'p-2',
              traineeId: 't-1',
              storagePath: 't-1/after.jpg',
              slot: 'after',
              takenAt: DateTime(2026, 5, 5),
              signedUrl: 'https://example.invalid/after.jpg',
            ),
          ),
        },
      );

      // 1. Wide desktop/tablet viewport (1200x800).
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        wrapScreen(
          child: TrainerProgressPhotosPage(
            showModeSwitcher: false,
            imageBuilder: (_, item) => ColoredBox(
              color: item.slot == 'before' ? Colors.blueGrey : Colors.teal,
            ),
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('trainer-photo-slider-button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // 2. Narrow phone viewport in Arabic RTL dark mode with 1.3x text scale.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(
        wrapScreen(
          child: TrainerProgressPhotosPage(
            showModeSwitcher: false,
            imageBuilder: (_, item) => ColoredBox(
              color: item.slot == 'before' ? Colors.blueGrey : Colors.teal,
            ),
          ),
          repo: repo,
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('Progress Photos error state shows Retry and recovers',
        (tester) async {
      final repo = _FakeTrainerMonitoringRepository(
        trainees: trainees,
        photosError: const ServerException(message: 'Temporary error'),
      );

      await tester.pumpWidget(
        wrapScreen(
          child: const TrainerProgressPhotosPage(showModeSwitcher: false),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load progress photos.'), findsOneWidget);
      repo.photosError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repo.photosCalls, 2);
      expect(find.text('No progress photos uploaded yet'), findsOneWidget);
    });
  });
}
