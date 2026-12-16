import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/guided_workout_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/guided_workout_controller.dart';
import 'package:gym_genie/features/trainee/presentation/providers/workout_execution_controller.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

final Uint8List _testPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _MemoryGuidedStore implements GuidedWorkoutLocalStore {
  final Map<String, GuidedWorkoutState> data = {};

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async => data[traineeId];

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    data[traineeId] = state;
  }

  @override
  Future<void> clear(String traineeId) async {
    data.remove(traineeId);
  }
}

class _MemoryLegacyStore implements WorkoutLocalStore {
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

class _MockUser extends Mock implements sb.User {}

class _StaticAuthNotifier extends StateNotifier<AppAuthState>
    implements AuthNotifier {
  _StaticAuthNotifier(sb.User? user)
      : super(
          user == null
              ? const AppAuthState(status: AuthStatus.unauthenticated)
              : AppAuthState(status: AuthStatus.authenticated, user: user),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WorkoutPlanSelection _fiveExercises() => const WorkoutPlanSelection(
      planId: 'plan-1',
      planName: 'Hypertrophy',
      dayId: 'day-1',
      dayName: 'Upper Push',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'pe-1',
          exerciseId: 'ex-1',
          name: 'Barbell Bench Press',
          order: 0,
          sets: 4,
          repetitions: 12,
          notes: 'Pause at chest',
          description: 'Control the descent and press cleanly.',
          imageUrl: 'https://lh3.googleusercontent.com/d/1DemoBenchPress00001',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-2',
          exerciseId: 'ex-2',
          name: 'Incline Dumbbell Press',
          order: 1,
          sets: 3,
          repetitions: 10,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-3',
          exerciseId: 'ex-3',
          name: 'Lateral Raise',
          order: 2,
          sets: 3,
          repetitions: 15,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-4',
          exerciseId: 'ex-4',
          name: 'Cable Fly',
          order: 3,
          sets: 2,
          repetitions: 12,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-5',
          exerciseId: 'ex-5',
          name: 'Tricep Pushdown',
          order: 4,
          sets: 2,
          repetitions: 15,
        ),
      ],
    );

Widget _buildGuidedApp({
  required WorkoutPlanSelection selection,
  required _MemoryGuidedStore store,
  required DateTime Function() clock,
  required Future<void> Function() onRestEnded,
  sb.User? user,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  bool persistenceEnabled = false,
  ExerciseYoutubePlayerHooks? youtubeHooks,
  bool useVideoThumbnailPlaceholder = false,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      authNotifierProvider.overrideWith((_) => _StaticAuthNotifier(user)),
      workoutPersistenceEnabledProvider.overrideWithValue(persistenceEnabled),
      guidedWorkoutLocalStoreProvider.overrideWithValue(store),
      guidedWorkoutClockProvider.overrideWithValue(clock),
      restEndedFeedbackProvider.overrideWithValue(onRestEnded),
      exerciseImageProviderOverrideProvider.overrideWithValue(
        (url, {required isThumbnail}) {
          if (useVideoThumbnailPlaceholder && url.contains('img.youtube.com')) {
            return null;
          }
          return MemoryImage(_testPng);
        },
      ),
      exerciseYoutubePlayerBuilderProvider.overrideWithValue(
        (_, videoId, {required startMuted}) => Container(
          key: ValueKey('yt-$videoId-$startMuted'),
          height: 160,
          alignment: Alignment.center,
          child: Text('YT $videoId'),
        ),
      ),
      if (youtubeHooks != null)
        exerciseYoutubePlayerHooksProvider.overrideWithValue(youtubeHooks),
      workoutExecutionControllerProvider.overrideWith(
        (_) => WorkoutExecutionController(
          repository: const BackendBlockedWorkoutSessionRepository(),
          localStore: _MemoryLegacyStore(),
          traineeId: user?.id,
        ),
      ),
    ],
    child: MaterialApp(
      navigatorKey: navigatorKey,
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
      home: GuidedWorkoutPage(selection: selection),
    ),
  );
}

void main() {
  late _MockUser user;

  setUp(() {
    user = _MockUser();
    when(() => user.id).thenReturn('trainee-1');
  });

  testWidgets(
      'full guided progression: 1 of 5, set 1 of 4, rest 2:00/+30/-30/skip, natural expiry haptic, undo, overview jump, end confirmation & summary',
      (tester) async {
    var now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();
    var haptics = 0;

    await tester.pumpWidget(
      _buildGuidedApp(
        selection: _fiveExercises(),
        store: store,
        clock: () => now,
        onRestEnded: () async => haptics++,
        user: user,
      ),
    );
    await tester.pumpAndSettle();

    // Initial set view
    expect(find.text('Exercise 1 of 5'), findsOneWidget);
    expect(find.text('Set 1 of 4'), findsOneWidget);
    expect(find.text('Target: 12 reps'), findsOneWidget);
    expect(find.text('Barbell Bench Press'), findsOneWidget);

    // Buttons are at least 56 dp tall
    final completeBtn = find.byKey(const ValueKey('guided-complete-set-button'));
    final undoBtn = find.byKey(const ValueKey('guided-undo-button'));
    expect(tester.getSize(completeBtn).height, greaterThanOrEqualTo(56));
    expect(tester.getSize(undoBtn).height, greaterThanOrEqualTo(56));

    // Complete set 1 -> rest view shows 02:00 and timer semantics label
    await tester.tap(completeBtn);
    await tester.pumpAndSettle();
    expect(find.text('02:00'), findsOneWidget);
    final timerSemantics = tester.widget<Semantics>(
      find.byKey(const ValueKey('guided-rest-timer-semantics')),
    );
    expect(
      timerSemantics.properties.label,
      'Rest time remaining: 2 min 0 s',
    );

    // +30s -> 02:30, -30s -> 02:00, Skip -> Set 2 of 4 immediately, 0 haptics
    await tester.tap(find.byKey(const ValueKey('guided-rest-plus30-button')));
    await tester.pumpAndSettle();
    expect(find.text('02:30'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guided-rest-minus30-button')));
    await tester.pumpAndSettle();
    expect(find.text('02:00'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guided-skip-rest-button')));
    await tester.pumpAndSettle();
    expect(find.text('Set 2 of 4'), findsOneWidget);
    expect(haptics, 0);

    // Complete set 2 -> advance fake clock past deadline + pump(1s) -> advances & vibrates once
    await tester.tap(completeBtn);
    await tester.pumpAndSettle();
    now = now.add(const Duration(seconds: 120));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Set 3 of 4'), findsOneWidget);
    expect(haptics, 1);

    // Undo goes back to Set 2 of 4
    await tester.tap(undoBtn);
    await tester.pumpAndSettle();
    expect(find.text('Set 2 of 4'), findsOneWidget);

    // Open overview sheet and jump to Exercise 3 (Lateral Raise)
    await tester.tap(find.byKey(const ValueKey('guided-overview-button')));
    await tester.pumpAndSettle();
    expect(find.text('Workout overview'), findsOneWidget);
    expect(find.text('Lateral Raise'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('guided-overview-row-2')));
    await tester.pumpAndSettle();
    expect(find.text('Exercise 3 of 5'), findsOneWidget);
    expect(find.text('Lateral Raise'), findsOneWidget);

    // End workout with confirmation -> summary shows not-saved banner & history unavailable
    await tester.tap(find.byKey(const ValueKey('guided-end-button')));
    await tester.pumpAndSettle();
    expect(find.text('End workout?'), findsOneWidget);
    await tester.tap(find.text('End workout'));
    await tester.pumpAndSettle();

    expect(find.text('Workout ended early'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('guided-summary-not-saved-banner')),
      findsOneWidget,
    );

    // Tapping Workout history opens unavailable history screen (no fake entries)
    await tester.ensureVisible(
      find.byKey(const ValueKey('guided-summary-history-button')),
    );
    await tester.tap(
      find.byKey(const ValueKey('guided-summary-history-button')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Workout history is not available until the backend is ready.'),
      findsOneWidget,
    );
  });

  testWidgets('completing the very last set goes straight to summary with no rest',
      (tester) async {
    final now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();
    const singleSetPlan = WorkoutPlanSelection(
      planId: 'p-last',
      planName: 'Quick',
      dayId: 'd-last',
      dayName: 'Finisher',
      dayOfWeek: 2,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'pe-1',
          exerciseId: 'ex-1',
          name: 'Plank',
          order: 0,
          sets: 1,
          repetitions: 1,
        ),
      ],
    );

    await tester.pumpWidget(
      _buildGuidedApp(
        selection: singleSetPlan,
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: user,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('guided-complete-set-button')));
    await tester.pumpAndSettle();

    expect(find.text('Workout complete'), findsOneWidget);
    expect(find.byKey(const ValueKey('guided-rest-countdown-text')), findsNothing);
    expect(
      find.byKey(const ValueKey('guided-summary-not-saved-banner')),
      findsOneWidget,
    );
  });

  testWidgets('resumes same-day snapshot and discards next-day snapshot',
      (tester) async {
    var now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();
    final selection = _fiveExercises();
    final seeded = GuidedWorkoutEngine.endRest(
      GuidedWorkoutEngine.completeSet(
        GuidedWorkoutEngine.start(
          selection,
          nowUtc: now.toUtc(),
          nowLocal: now,
        )!,
        now.toUtc(),
      ),
    );
    store.data['trainee-1'] = seeded;

    // Same day -> resumes at Set 2 of 4
    await tester.pumpWidget(
      _buildGuidedApp(
        selection: selection,
        store: store,
        clock: () => now.add(const Duration(minutes: 20)),
        onRestEnded: () async {},
        user: user,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set 2 of 4'), findsOneWidget);

    // Next day -> discards and starts fresh at Set 1 of 4
    store.data['trainee-1'] = seeded;
    now = DateTime(2026, 12, 16, 9, 0);
    await tester.pumpWidget(
      _buildGuidedApp(
        selection: selection,
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: user,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Set 1 of 4'), findsOneWidget);
  });

  testWidgets('renders empty and error states cleanly', (tester) async {
    final now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();

    // Empty state when all exercises have 0 sets
    await tester.pumpWidget(
      _buildGuidedApp(
        selection: const WorkoutPlanSelection(
          planId: 'p-empty',
          planName: 'Empty',
          dayId: 'd-empty',
          dayName: 'Day',
          dayOfWeek: 1,
          exercises: [
            WorkoutExercisePrescription(
              planExerciseId: 'pe-1',
              exerciseId: 'ex-1',
              name: 'Broken',
              order: 0,
              sets: 0,
              repetitions: 0,
            ),
          ],
        ),
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: user,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('This workout has no exercises with sets to perform.'),
      findsOneWidget,
    );

    // Error state when unauthenticated (null user)
    await tester.pumpWidget(
      _buildGuidedApp(
        selection: _fiveExercises(),
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: null,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in as a trainee.'), findsOneWidget);
  });

  testWidgets(
      '320x568 at 1.3x text scale in Arabic dark mode has zero overflow and pinned Complete set visible with media',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();

    await tester.pumpWidget(
      _buildGuidedApp(
        selection: _fiveExercises(),
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: user,
        locale: const Locale('ar'),
        themeMode: ThemeMode.dark,
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final completeFinder = find.byKey(const ValueKey('guided-complete-set-button'));
    expect(completeFinder, findsOneWidget);
    final rect = tester.getRect(completeFinder);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(568));
    expect(rect.height, greaterThanOrEqualTo(56));
  });

  testWidgets(
      '360x640 shows counters, bounded image, set info, reps/weight chips, and Complete set without scrolling',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();

    await tester.pumpWidget(
      _buildGuidedApp(
        selection: _fiveExercises(),
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: user,
        persistenceEnabled: true,
        useVideoThumbnailPlaceholder: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // Pinned counters near the top.
    final exCounterRect =
        tester.getRect(find.byKey(const ValueKey('guided-exercise-counter')));
    final setCounterRect =
        tester.getRect(find.byKey(const ValueKey('guided-set-counter')));
    expect(exCounterRect.top, greaterThanOrEqualTo(0));
    expect(setCounterRect.top, greaterThanOrEqualTo(0));
    expect(exCounterRect.bottom, lessThan(160));

    // Image stage is bounded (~<=30% of 640 dp viewport height).
    final imageRect = tester.getRect(find.byType(ExerciseMediaStage));
    expect(imageRect.height, lessThanOrEqualTo(640 * 0.30));

    // Exercise title, target reps, reps & weight chips, and Complete set button
    // are all visible without scrolling.
    for (final finder in [
      find.text('Barbell Bench Press'),
      find.text('Target: 12 reps'),
      find.byKey(const ValueKey('guided-edit-reps-button')),
      find.byKey(const ValueKey('guided-edit-weight-button')),
      find.byKey(const ValueKey('guided-complete-set-button')),
    ]) {
      expect(finder, findsOneWidget);
      final rect = tester.getRect(finder);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(640));
    }

    // Scroll view sits strictly above the bottom action bar (no Stack overlay).
    final scrollRect =
        tester.getRect(find.byKey(const ValueKey('guided-set-scroll-view')));
    final bottomBarRect =
        tester.getRect(find.byKey(const ValueKey('guided-bottom-action-bar')));
    expect(scrollRect.bottom, lessThanOrEqualTo(bottomBarRect.top + 0.01));

    // Scroll all the way down to the video card; counters remain pinned at top
    // and Complete set remains outside the scroll view and tappable.
    await tester.drag(
      find.byKey(const ValueKey('guided-set-scroll-view')),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getRect(find.byKey(const ValueKey('guided-exercise-counter'))).top,
      equals(exCounterRect.top),
    );
    expect(find.byKey(const ValueKey('guided-video-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('yt-dQw4w9WgXcQ-true')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('guided-complete-set-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('guided-rest-countdown-text')),
        findsOneWidget);
  });

  testWidgets(
      'bottom Complete set button stays tappable with video card across screen sizes and 1.3x text scale',
      (tester) async {
    const viewports = <(Size, double)>[
      (Size(320, 568), 1.3),
      (Size(360, 640), 1.0),
      (Size(360, 640), 1.3),
      (Size(412, 915), 1.3),
      (Size(768, 1024), 1.3),
    ];

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final (size, scale) in viewports) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      final now = DateTime(2026, 12, 15, 10, 0);
      final store = _MemoryGuidedStore();

      await tester.pumpWidget(
        _buildGuidedApp(
          selection: _fiveExercises(),
          store: store,
          clock: () => now,
          onRestEnded: () async {},
          user: user,
          textScale: scale,
          useVideoThumbnailPlaceholder: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'Overflow at $size @ ${scale}x');

      // Scroll down so the video card is in view.
      await tester.drag(
        find.byKey(const ValueKey('guided-set-scroll-view')),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('guided-video-card')), findsOneWidget);
      expect(find.byKey(const ValueKey('yt-dQw4w9WgXcQ-true')), findsNothing);

      final scrollRect =
          tester.getRect(find.byKey(const ValueKey('guided-set-scroll-view')));
      final bottomBarRect = tester
          .getRect(find.byKey(const ValueKey('guided-bottom-action-bar')));
      expect(scrollRect.bottom, lessThanOrEqualTo(bottomBarRect.top + 0.01));

      final completeBtn =
          find.byKey(const ValueKey('guided-complete-set-button'));
      final btnRect = tester.getRect(completeBtn);
      expect(btnRect.top, greaterThanOrEqualTo(0));
      expect(btnRect.bottom, lessThanOrEqualTo(size.height));
      expect(btnRect.height, greaterThanOrEqualTo(56));

      // Actually tap Complete set to prove nothing intercepts pointer events.
      await tester.tap(completeBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('guided-rest-countdown-text')),
        findsOneWidget,
        reason: 'Complete set tap failed at $size @ ${scale}x',
      );
    }
  });

  testWidgets(
      'video card opens single modal YouTube player starting muted, toggles mute, disposes on close, and auto-closes when rest starts or page leaves',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var createdCount = 0;
    var disposedCount = 0;
    var pausedCount = 0;
    final muteEvents = <bool>[];
    final selection = _fiveExercises();
    final now = DateTime(2026, 12, 15, 10, 0);
    final store = _MemoryGuidedStore();
    final navKey = GlobalKey<NavigatorState>();

    final hooks = ExerciseYoutubePlayerHooks(
      onCreated: (videoId, {required startMuted}) {
        expect(videoId, 'dQw4w9WgXcQ');
        expect(startMuted, isTrue);
        createdCount++;
      },
      onMuteChanged: (videoId, {required isMuted}) {
        expect(videoId, 'dQw4w9WgXcQ');
        muteEvents.add(isMuted);
      },
      onPaused: (_) => pausedCount++,
      onDisposed: (_) => disposedCount++,
    );

    await tester.pumpWidget(
      _buildGuidedApp(
        selection: selection,
        store: store,
        clock: () => now,
        onRestEnded: () async {},
        user: user,
        youtubeHooks: hooks,
        useVideoThumbnailPlaceholder: true,
        navigatorKey: navKey,
      ),
    );
    await tester.pumpAndSettle();

    // No live player embedded in scroll view; placeholder thumbnail card shown.
    expect(find.byKey(const ValueKey('yt-dQw4w9WgXcQ-true')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('guided-video-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('exercise-video-thumbnail-placeholder')),
      findsOneWidget,
    );

    // 1) Tap video card -> opens modal sheet starting muted.
    await tester.tap(find.byKey(const ValueKey('guided-video-card')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('exercise-video-modal-sheet')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('yt-dQw4w9WgXcQ-true')), findsOneWidget);
    expect(find.text('Muted'), findsOneWidget);
    expect(find.text('Unmute'), findsOneWidget);
    expect(createdCount, 1);
    expect(disposedCount, 0);
    expect(ExerciseVideoPlayerSheet.isOpen, isTrue);

    // 2) Single-player guard: attempting to open another sheet is a no-op.
    await ExerciseVideoPlayerSheet.show(
      navKey.currentContext!,
      videoId: 'dQw4w9WgXcQ',
      externalUri: Uri.parse('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
    );
    await tester.pumpAndSettle();
    expect(createdCount, 1);

    // 3) Toggle Unmute -> Mute.
    await tester.tap(find.byKey(const ValueKey('video-sheet-mute-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Sound on'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    expect(muteEvents, [false]);

    await tester.tap(find.byKey(const ValueKey('video-sheet-mute-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Muted'), findsOneWidget);
    expect(find.text('Unmute'), findsOneWidget);
    expect(muteEvents, [false, true]);

    // 4) Close button dismisses sheet and disposes player.
    await tester.tap(find.byKey(const ValueKey('video-sheet-close-button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('exercise-video-modal-sheet')),
      findsNothing,
    );
    expect(disposedCount, 1);
    expect(ExerciseVideoPlayerSheet.isOpen, isFalse);

    // 5) Open sheet again, then start rest timer -> sheet auto-closes & disposes.
    await tester.tap(find.byKey(const ValueKey('guided-video-card')));
    await tester.pumpAndSettle();
    expect(createdCount, 2);
    expect(ExerciseVideoPlayerSheet.isOpen, isTrue);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(GuidedWorkoutPage)),
    );
    await container
        .read(
          guidedWorkoutControllerProvider(GuidedWorkoutLaunchKey(selection))
              .notifier,
        )
        .completeSet();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('exercise-video-modal-sheet')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('guided-rest-countdown-text')),
      findsOneWidget,
    );
    expect(pausedCount, greaterThanOrEqualTo(1));
    expect(disposedCount, 2);
    expect(ExerciseVideoPlayerSheet.isOpen, isFalse);

    // 6) Skip rest, open sheet again, then leave page -> disposes cleanly.
    await tester.tap(find.byKey(const ValueKey('guided-skip-rest-button')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('guided-video-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('guided-video-card')));
    await tester.pumpAndSettle();
    expect(createdCount, 3);
    expect(ExerciseVideoPlayerSheet.isOpen, isTrue);

    // Replace widget tree (simulating leaving the route) -> disposes sheet.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(disposedCount, 3);
    expect(ExerciseVideoPlayerSheet.isOpen, isFalse);
  });
}
