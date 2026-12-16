import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/data/trainee_progress_photos_repository.dart';
import 'package:gym_genie/features/trainee/data/workout_consistency_service.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/progress_photo_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_consistency_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_progress_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_history_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/trainee_progress_photos_controller.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

final Uint8List _validJpeg = Uint8List.fromList(const <int>[
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
]);

final Uint8List _validPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _MockUser extends Mock implements sb.User {}

class _MockStorageClient extends Mock implements sb.SupabaseStorageClient {}

class _MockStorageFileApi extends Mock implements sb.StorageFileApi {}

class _FakePostgrestFilterBuilder<T> extends Fake
    implements sb.PostgrestFilterBuilder<T> {
  _FakePostgrestFilterBuilder(this._result);
  final Future<T> _result;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) =>
      _result.then(onValue, onError: onError);
}

class _FakePicker implements ProgressPhotoPicker {
  _FakePicker(this.nextImage);

  PickedProgressImage? nextImage;
  final List<ImageSource> pickedSources = [];

  @override
  Future<PickedProgressImage?> pick(ImageSource source) async {
    pickedSources.add(source);
    return nextImage;
  }
}

class _InMemoryRollingPhotosRepo implements TraineeProgressPhotosRepository {
  _InMemoryRollingPhotosRepo({
    TraineeProgressPhotosSnapshot initial = TraineeProgressPhotosSnapshot.empty,
  }) : _snapshot = initial;

  TraineeProgressPhotosSnapshot _snapshot;
  final List<String> deletedStoragePaths = [];
  int uploadAttempts = 0;
  bool failNextUpload = false;
  int _counter = 0;

  @override
  bool get isConfigured => true;

  @override
  Future<TraineeProgressPhotosSnapshot> loadPhotos() async => _snapshot;

  @override
  Future<TraineeProgressPhotosSnapshot> uploadPhoto(
    PickedProgressImage image,
  ) async {
    uploadAttempts++;
    if (failNextUpload) {
      failNextUpload = false;
      throw const sb.PostgrestException(message: 'Simulated RPC failure');
    }

    _counter++;
    final newPath = 'uid-1/photo-$_counter.${image.extension}';
    final now = DateTime.utc(2026, 12, 10 + _counter);

    if (_snapshot.count == 0) {
      _snapshot = TraineeProgressPhotosSnapshot(
        before: TraineeProgressPhoto(
          id: 'p-$_counter',
          traineeId: 'uid-1',
          storagePath: newPath,
          slot: ProgressPhotoSlot.before,
          takenAt: now,
          createdAt: now,
          signedUrl: 'https://signed.example/$newPath',
        ),
      );
    } else if (_snapshot.count == 1) {
      _snapshot = TraineeProgressPhotosSnapshot(
        before: _snapshot.before,
        after: TraineeProgressPhoto(
          id: 'p-$_counter',
          traineeId: 'uid-1',
          storagePath: newPath,
          slot: ProgressPhotoSlot.after,
          takenAt: now,
          createdAt: now,
          signedUrl: 'https://signed.example/$newPath',
        ),
      );
    } else {
      deletedStoragePaths.add(_snapshot.before!.storagePath);
      _snapshot = TraineeProgressPhotosSnapshot(
        before: _snapshot.after!.copyWith(slot: ProgressPhotoSlot.before),
        after: TraineeProgressPhoto(
          id: 'p-$_counter',
          traineeId: 'uid-1',
          storagePath: newPath,
          slot: ProgressPhotoSlot.after,
          takenAt: now,
          createdAt: now,
          signedUrl: 'https://signed.example/$newPath',
        ),
      );
    }

    return _snapshot;
  }
}

class _FakeConsistencyDataSource implements WorkoutConsistencyDataSource {
  _FakeConsistencyDataSource({
    required this.weekSummary,
    required this.monthSummary,
  });

  final WorkoutConsistencySummary weekSummary;
  final WorkoutConsistencySummary monthSummary;
  final List<ConsistencyPeriod> requestedPeriods = [];

  @override
  bool get isLive => true;

  @override
  Future<WorkoutConsistencySummary> load({
    required ConsistencyPeriod period,
    required DateTime now,
    required List<Map<String, dynamic>> workoutPlans,
  }) async {
    requestedPeriods.add(period);
    return period == ConsistencyPeriod.week ? weekSummary : monthSummary;
  }
}

class _FakePlansReader implements TraineePlansReader {
  _FakePlansReader(this._workouts);
  final List<Map<String, dynamic>> _workouts;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => _workouts;

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => const [];
}

class _NoopLocalStore implements WorkoutLocalStore {
  @override
  Future<String> getOrCreateStartRequestId(String traineeId) async => 'req';
  @override
  Future<void> clearStartRequestId(String traineeId) async {}
  @override
  Future<String> getOrCreateOperationRequestId(
    String traineeId,
    String key,
  ) async =>
      'op';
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

Widget _testApp({
  required Widget home,
  List<Override> overrides = const [],
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      progressPhotoImageProviderOverrideProvider.overrideWithValue(
        (_, __) => MemoryImage(_validPng),
      ),
      ...overrides,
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

WorkoutSession _makeSession({
  required String id,
  required DateTime startedAt,
  required Duration duration,
  required WorkoutSessionStatus status,
  String dayName = 'Push Day',
  int completedSets = 3,
  int plannedSets = 3,
  int repsPerSet = 10,
}) {
  final sets = [
    for (var i = 1; i <= plannedSets; i++)
      WorkoutSetPerformance(
        setNumber: i,
        targetRepetitions: repsPerSet,
        actualRepetitions: i <= completedSets ? repsPerSet : null,
        completed: i <= completedSets,
      ),
  ];

  return WorkoutSession(
    id: id,
    plan: WorkoutPlanSelection(
      planId: 'plan-1',
      planName: 'Hypertrophy',
      dayId: 'day-1',
      dayName: dayName,
      dayOfWeek: startedAt.weekday % 7,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-1',
          name: 'Bench Press',
          order: 0,
          sets: plannedSets,
          repetitions: repsPerSet,
        ),
      ],
    ),
    startedAt: startedAt,
    endedAt: startedAt.add(duration),
    status: status,
    exercises: [
      WorkoutSessionExercise(
        id: '$id-ex1',
        prescription: WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-1',
          name: 'Bench Press',
          order: 0,
          sets: plannedSets,
          repetitions: repsPerSet,
        ),
        status: completedSets == plannedSets
            ? WorkoutExerciseStatus.completed
            : WorkoutExerciseStatus.incomplete,
        sets: sets,
      ),
    ],
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(Uint8List(0));
    registerFallbackValue(const sb.FileOptions());
  });

  group('PickedProgressImage validation', () {
    test('rejects empty, oversized (>5 MB), and unsupported byte payloads', () {
      expect(
        () => PickedProgressImage.fromValidatedBytes(Uint8List(0)),
        throwsA(
          isA<ProgressPhotoValidationException>().having(
            (e) => e.issue,
            'issue',
            ProgressPhotoValidationIssue.empty,
          ),
        ),
      );
      expect(
        () => PickedProgressImage.fromValidatedBytes(
          Uint8List(PickedProgressImage.maxFileSizeBytes + 1),
        ),
        throwsA(
          isA<ProgressPhotoValidationException>().having(
            (e) => e.issue,
            'issue',
            ProgressPhotoValidationIssue.tooLarge,
          ),
        ),
      );
      expect(
        () => PickedProgressImage.fromValidatedBytes(
          Uint8List.fromList(const [0x00, 0x01, 0x02, 0x03]),
        ),
        throwsA(
          isA<ProgressPhotoValidationException>().having(
            (e) => e.issue,
            'issue',
            ProgressPhotoValidationIssue.unsupportedFormat,
          ),
        ),
      );
    });

    test('accepts JPEG and PNG magic bytes', () {
      final jpg = PickedProgressImage.fromValidatedBytes(_validJpeg);
      expect(jpg.extension, 'jpg');
      expect(jpg.mimeType, 'image/jpeg');

      final png = PickedProgressImage.fromValidatedBytes(_validPng);
      expect(png.extension, 'png');
      expect(png.mimeType, 'image/png');
    });
  });

  group('SupabaseTraineeProgressPhotosRepository rollback safety', () {
    test(
        'deletes just-uploaded storage object when register_progress_photo RPC fails',
        () async {
      final client = _MockSupabaseClient();
      final auth = _MockGoTrueClient();
      final user = _MockUser();
      final storage = _MockStorageClient();
      final bucket = _MockStorageFileApi();

      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentUser).thenReturn(user);
      when(() => user.id).thenReturn('trainee-uuid-1');
      when(() => client.storage).thenReturn(storage);
      when(() => storage.from('progress-photos')).thenReturn(bucket);
      when(
        () => bucket.uploadBinary(
          any(),
          any(),
          fileOptions: any(named: 'fileOptions'),
        ),
      ).thenAnswer((_) async => 'trainee-uuid-1/new-uuid.jpg');
      when(() => bucket.remove(any())).thenAnswer((_) async => const []);
      when(
        () => client.rpc<dynamic>(
          'register_progress_photo',
          params: any(named: 'params'),
        ),
      ).thenAnswer(
        (_) => _FakePostgrestFilterBuilder<dynamic>(
          Future<dynamic>.error(
            const sb.PostgrestException(message: 'RPC failed'),
          ),
        ),
      );

      final repo = SupabaseTraineeProgressPhotosRepository(
        client,
        generateUuid: () => 'new-uuid',
      );
      final image = PickedProgressImage.fromValidatedBytes(_validJpeg);

      await expectLater(
        repo.uploadPhoto(image),
        throwsA(isA<sb.PostgrestException>()),
      );

      verify(
        () => bucket.uploadBinary(
          'trainee-uuid-1/new-uuid.jpg',
          any(),
          fileOptions: any(named: 'fileOptions'),
        ),
      ).called(1);
      verify(() => bucket.remove(['trainee-uuid-1/new-uuid.jpg'])).called(1);
    });
  });

  group('TraineeProgressPage UI: 1st, 2nd, 3rd rolling upload & retry', () {
    testWidgets(
        'uploads 1st (before), 2nd (after), asks confirmation on 3rd, and supports retry on failure',
        (tester) async {
      final repo = _InMemoryRollingPhotosRepo();
      final picker = _FakePicker(
        PickedProgressImage.fromValidatedBytes(_validPng),
      );

      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: TraineeProgressPage(nowOverride: DateTime(2026, 12, 16)),
          ),
          overrides: [
            traineeProgressPhotosRepositoryProvider.overrideWithValue(repo),
            progressPhotoPickerProvider.overrideWithValue(picker),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Initially both empty states are shown.
      expect(find.text("No 'Before' photo yet"), findsOneWidget);
      expect(find.text("No 'After' photo yet"), findsOneWidget);

      // 1st upload -> Before
      final uploadBtn = find.byKey(const ValueKey('progress-upload-button'));
      await tester.ensureVisible(uploadBtn);
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('progress-source-gallery')));
      await tester.pumpAndSettle();

      expect(picker.pickedSources, [ImageSource.gallery]);
      expect(find.text("No 'Before' photo yet"), findsNothing);
      expect(find.text("No 'After' photo yet"), findsOneWidget);
      expect(
        find.byKey(const ValueKey('progress-upload-success-banner')),
        findsOneWidget,
      );

      // 2nd upload -> After (no replacement confirmation dialog yet)
      await tester.ensureVisible(uploadBtn);
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('progress-source-camera')));
      await tester.pumpAndSettle();

      expect(find.text('This will replace your oldest photo'), findsNothing);
      expect(find.text("No 'After' photo yet"), findsNothing);
      expect(repo.deletedStoragePaths, isEmpty);

      // 3rd upload (simulate failure first -> Retry succeeds, after confirmation)
      repo.failNextUpload = true;
      await tester.ensureVisible(uploadBtn);
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('progress-source-gallery')));
      await tester.pumpAndSettle();

      expect(find.text('This will replace your oldest photo'), findsOneWidget);
      await tester.tap(find.text('Replace & upload'));
      await tester.pumpAndSettle();

      // Failed RPC shows error banner with Retry.
      final retryBtn = find.text('Retry');
      expect(
        find.byKey(const ValueKey('progress-upload-error-banner')),
        findsOneWidget,
      );
      expect(retryBtn, findsOneWidget);
      expect(repo.deletedStoragePaths, isEmpty);

      // Tap Retry -> succeeds and deletes old 'before' path!
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('progress-upload-success-banner')),
        findsOneWidget,
      );
      expect(repo.deletedStoragePaths, ['uid-1/photo-1.png']);
    });
  });

  group('WorkoutConsistencyCalculator', () {
    // Wednesday 2026-12-16 (week is Sun 2026-12-13 .. Sat 2026-12-19)
    final wednesday = DateTime(2026, 12, 16, 14);
    final weeklyPlan = <Map<String, dynamic>>[
      {
        'id': 'plan-1',
        'name': 'Upper/Lower',
        'is_active': true,
        'workout_days': [
          {'id': 'd-sun', 'name': 'Push', 'day_of_week': 0},
          {'id': 'd-tue', 'name': 'Pull', 'day_of_week': 2},
          {'id': 'd-thu', 'name': 'Legs', 'day_of_week': 4},
        ],
      },
    ];

    test('computes Sunday-start weekly & monthly adherence, totals, and streak',
        () {
      final sessions = [
        // Prior Thursday (2026-12-10) completed -> part of streak & month
        _makeSession(
          id: 's-prev-thu',
          startedAt: DateTime(2026, 12, 10, 18),
          duration: const Duration(minutes: 40),
          status: WorkoutSessionStatus.completed,
          dayName: 'Legs',
          completedSets: 4,
          plannedSets: 4,
          repsPerSet: 10,
        ),
        // Sunday (2026-12-13) completed -> this week
        _makeSession(
          id: 's-sun',
          startedAt: DateTime(2026, 12, 13, 18),
          duration: const Duration(minutes: 45),
          status: WorkoutSessionStatus.completed,
          dayName: 'Push',
          completedSets: 3,
          plannedSets: 3,
          repsPerSet: 12,
        ),
        // Tuesday (2026-12-15) completed -> this week
        _makeSession(
          id: 's-tue',
          startedAt: DateTime(2026, 12, 15, 18),
          duration: const Duration(minutes: 30),
          status: WorkoutSessionStatus.completed,
          dayName: 'Pull',
          completedSets: 3,
          plannedSets: 3,
          repsPerSet: 10,
        ),
        // Wednesday (2026-12-16) partial (abandoned) -> sets/reps/time count, not completed workout
        _makeSession(
          id: 's-wed',
          startedAt: DateTime(2026, 12, 16, 10),
          duration: const Duration(minutes: 15),
          status: WorkoutSessionStatus.abandoned,
          dayName: 'Bonus Core',
          completedSets: 1,
          plannedSets: 3,
          repsPerSet: 15,
        ),
      ];

      final week = WorkoutConsistencyCalculator.computeFromLocalData(
        period: ConsistencyPeriod.week,
        now: wednesday,
        workoutPlans: weeklyPlan,
        sessions: sessions,
      );

      expect(week.scheduledWorkouts, 3); // Sun, Tue, Thu
      expect(week.completedWorkouts, 2); // Sun, Tue
      expect(week.partialWorkouts, 1); // Wed
      expect(week.adherencePercentage, closeTo(66.7, 0.1));
      expect(week.totalSets, 7); // 3 + 3 + 1
      expect(week.totalReps, 81); // 36 + 30 + 15
      expect(week.totalTrainingSeconds, 90 * 60); // 45 + 30 + 15
      expect(week.currentStreak, 3); // Tue, Sun, prev Thu
      expect(week.sessions.length, 3);

      final month = WorkoutConsistencyCalculator.computeFromLocalData(
        period: ConsistencyPeriod.month,
        now: wednesday,
        workoutPlans: weeklyPlan,
        sessions: sessions,
      );

      // Dec 2026 has 4 Sundays (6,13,20,27), 5 Tuesdays (1,8,15,22,29), 5 Thursdays (3,10,17,24,31) = 14
      expect(month.scheduledWorkouts, 14);
      expect(month.completedWorkouts, 3);
      expect(month.totalSets, 11);
      expect(month.sessions.length, 4);
    });

    test('today pending scheduled workout does not break prior streak', () {
      // Thursday 2026-12-17 is a scheduled day, not completed yet.
      final thursdayMorning = DateTime(2026, 12, 17, 8);
      final sessions = [
        _makeSession(
          id: 's-sun',
          startedAt: DateTime(2026, 12, 13, 18),
          duration: const Duration(minutes: 30),
          status: WorkoutSessionStatus.completed,
        ),
        _makeSession(
          id: 's-tue',
          startedAt: DateTime(2026, 12, 15, 18),
          duration: const Duration(minutes: 30),
          status: WorkoutSessionStatus.completed,
        ),
      ];

      final summary = WorkoutConsistencyCalculator.computeFromLocalData(
        period: ConsistencyPeriod.week,
        now: thursdayMorning,
        workoutPlans: weeklyPlan,
        sessions: sessions,
      );

      expect(summary.currentStreak, 2);
    });
  });

  group('TraineeHomeTab: Monthly photo reminder & My Consistency widget', () {
    testWidgets(
        'shows monthly reminder when no photo this month, hides when present, toggles week/month, and opens WorkoutHistoryPage on tap',
        (tester) async {
      final now = DateTime(2026, 12, 16);
      final emptyPhotosRepo = _InMemoryRollingPhotosRepo();
      final consistencySource = _FakeConsistencyDataSource(
        weekSummary: WorkoutConsistencySummary(
          period: ConsistencyPeriod.week,
          completedWorkouts: 2,
          partialWorkouts: 1,
          scheduledWorkouts: 4,
          adherencePercentage: 50,
          totalSets: 18,
          totalReps: 180,
          currentStreak: 3,
          totalTrainingSeconds: 5400,
          sessions: [
            ConsistencySessionItem(
              id: 'sess-1',
              planName: 'Strength',
              dayName: 'Push Day',
              status: WorkoutSessionStatus.completed,
              startedAt: DateTime(2026, 12, 15, 18),
              durationSeconds: 2700,
              setsCompleted: 9,
              setsPlanned: 9,
              repsCompleted: 90,
            ),
            ConsistencySessionItem(
              id: 'sess-2',
              planName: 'Strength',
              dayName: 'Pull Day',
              status: WorkoutSessionStatus.abandoned,
              startedAt: DateTime(2026, 12, 14, 18),
              durationSeconds: 1200,
              setsCompleted: 4,
              setsPlanned: 9,
              repsCompleted: 40,
            ),
          ],
        ),
        monthSummary: const WorkoutConsistencySummary(
          period: ConsistencyPeriod.month,
          completedWorkouts: 9,
          partialWorkouts: 2,
          scheduledWorkouts: 12,
          adherencePercentage: 75,
          totalSets: 90,
          totalReps: 950,
          currentStreak: 5,
          totalTrainingSeconds: 21600,
          sessions: [],
        ),
      );

      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: TraineeFoundationPage(section: 0, nowOverride: now),
          ),
          overrides: [
            traineePlansReaderProvider.overrideWithValue(
              _FakePlansReader(const []),
            ),
            traineeProgressPhotosRepositoryProvider
                .overrideWithValue(emptyPhotosRepo),
            workoutConsistencyDataSourceProvider
                .overrideWithValue(consistencySource),
            workoutExecutionControllerProvider.overrideWith(
              (_) => WorkoutExecutionController(
                repository: const BackendBlockedWorkoutSessionRepository(),
                localStore: _NoopLocalStore(),
                traineeId: 'uid-1',
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // Monthly photo reminder banner is visible because 0 photos uploaded this month.
      expect(
        find.byKey(const ValueKey('home-monthly-photo-reminder')),
        findsOneWidget,
      );

      // Weekly consistency metrics & sessions are rendered.
      expect(find.text('My consistency'), findsOneWidget);
      expect(find.text('2 / 4'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Push Day'), findsOneWidget);
      expect(find.text('Pull Day'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Partial'), findsOneWidget);

      // Toggle to "This month"
      await tester.ensureVisible(find.text('This month'));
      await tester.tap(find.text('This month'));
      await tester.pumpAndSettle();

      expect(find.text('9 / 12'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('consistency-empty-sessions')),
        findsOneWidget,
      );

      // Toggle back to "This week" and tap a session -> opens WorkoutHistoryPage
      await tester.tap(find.text('This week'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Push Day'));
      await tester.tap(find.text('Push Day'));
      await tester.pumpAndSettle();

      expect(find.byType(WorkoutHistoryPage), findsOneWidget);
    });

    testWidgets('hides monthly reminder when a photo exists in current month',
        (tester) async {
      final now = DateTime(2026, 12, 16);
      final currentMonthRepo = _InMemoryRollingPhotosRepo(
        initial: TraineeProgressPhotosSnapshot(
          before: TraineeProgressPhoto(
            id: 'p-dec',
            traineeId: 'uid-1',
            storagePath: 'uid-1/dec.jpg',
            slot: ProgressPhotoSlot.before,
            takenAt: DateTime(2026, 12, 2),
            createdAt: DateTime(2026, 12, 2),
            signedUrl: 'https://signed.example/uid-1/dec.jpg',
          ),
        ),
      );

      await tester.pumpWidget(
        _testApp(
          home: Scaffold(
            body: TraineeFoundationPage(section: 0, nowOverride: now),
          ),
          overrides: [
            traineePlansReaderProvider.overrideWithValue(
              _FakePlansReader(const []),
            ),
            traineeProgressPhotosRepositoryProvider
                .overrideWithValue(currentMonthRepo),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('home-monthly-photo-reminder')),
        findsNothing,
      );
    });

    testWidgets(
        'TraineeProgressPage and TraineeHomeTab render at 320dp and 1.3x Arabic RTL dark mode without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 12, 16);
      final repo = _InMemoryRollingPhotosRepo(
        initial: TraineeProgressPhotosSnapshot(
          before: TraineeProgressPhoto(
            id: 'p-1',
            traineeId: 'uid-1',
            storagePath: 'uid-1/1.png',
            slot: ProgressPhotoSlot.before,
            takenAt: DateTime(2026, 11, 1),
            createdAt: DateTime(2026, 11, 1),
            signedUrl: 'https://signed.example/1',
          ),
        ),
      );

      await tester.pumpWidget(
        _testApp(
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
          home: Scaffold(body: TraineeProgressPage(nowOverride: now)),
          overrides: [
            traineeProgressPhotosRepositoryProvider.overrideWithValue(repo),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _testApp(
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
          home: Scaffold(
            body: TraineeFoundationPage(section: 0, nowOverride: now),
          ),
          overrides: [
            traineePlansReaderProvider.overrideWithValue(
              _FakePlansReader(const []),
            ),
            traineeProgressPhotosRepositoryProvider.overrideWithValue(repo),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
