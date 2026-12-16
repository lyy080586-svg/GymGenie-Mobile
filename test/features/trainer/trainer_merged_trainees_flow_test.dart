import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/people/presentation/pages/people_page.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_plans_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:gym_genie/main.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

class _MockBox extends Mock implements Box<String> {}

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _FakeTableBuilder extends Fake implements sb.SupabaseQueryBuilder {
  _FakeTableBuilder(this.rows);

  final List<Map<String, dynamic>> rows;

  @override
  sb.PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) =>
      _FakeFilterBuilder(rows);
}

class _FakeFilterBuilder extends Fake
    implements sb.PostgrestFilterBuilder<List<Map<String, dynamic>>> {
  _FakeFilterBuilder(this.rows);

  final List<Map<String, dynamic>> rows;

  @override
  sb.PostgrestFilterBuilder<List<Map<String, dynamic>>> eq(
    String column,
    Object value,
  ) =>
      this;

  @override
  sb.PostgrestFilterBuilder<List<Map<String, dynamic>>> inFilter(
    String column,
    List<dynamic> values,
  ) =>
      this;

  @override
  sb.PostgrestTransformBuilder<List<Map<String, dynamic>>> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) =>
      _FakeTransformBuilder(rows);

  @override
  Future<R> then<R>(
    FutureOr<R> Function(List<Map<String, dynamic>> value) onValue, {
    Function? onError,
  }) =>
      Future<List<Map<String, dynamic>>>.value(rows)
          .then(onValue, onError: onError);
}

class _FakeTransformBuilder extends Fake
    implements sb.PostgrestTransformBuilder<List<Map<String, dynamic>>> {
  _FakeTransformBuilder(this.rows);

  final List<Map<String, dynamic>> rows;

  @override
  sb.PostgrestTransformBuilder<List<Map<String, dynamic>>> range(
    int from,
    int to, {
    String? referencedTable,
  }) =>
      this;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(List<Map<String, dynamic>> value) onValue, {
    Function? onError,
  }) =>
      Future<List<Map<String, dynamic>>>.value(rows)
          .then(onValue, onError: onError);
}

class _FakeTrainerToday implements TrainerTodayDataSource {
  @override
  Future<List<Map<String, dynamic>>> loadAssignedTrainees() async => const [];
}

class _FakeMergedPlanService extends TrainerPlanService {
  _FakeMergedPlanService(super.client);

  int activePlanBatchCalls = 0;

  @override
  Future<({Set<String> workoutTraineeIds, Set<String> nutritionTraineeIds})>
      activePlanTraineeIds(List<String> traineeIds) async {
    activePlanBatchCalls++;
    return (
      workoutTraineeIds: const {'t-01', 't-15'},
      nutritionTraineeIds: const {'t-01'},
    );
  }

  @override
  Future<Map<String, dynamic>?> assignedTraineeById(String traineeId) async {
    if (traineeId == 't-01') {
      return const {
        'id': 't-01',
        'full_name': 'Ahmad Alpha',
        'email': 'ahmad@gym.test',
        'is_active': true,
      };
    }
    if (traineeId == 't-inactive') return null;
    return null;
  }

  @override
  Future<List<Map<String, dynamic>>> workoutPlans(String traineeId) async => [
        {
          'id': 'wp-1',
          'trainee_id': traineeId,
          'trainer_id': 'trainer-1',
          'name': 'Hypertrophy Block',
          'duration_type': 'weekly',
          'is_active': true,
          'workout_days': [
            {
              'id': 'day-1',
              'workout_plan_id': 'wp-1',
              'day_of_week': 1,
              'name': 'Upper A',
              'sort_order': 0,
              'workout_plan_exercises': const [],
            },
          ],
        },
        {
          'id': 'wp-2',
          'trainee_id': traineeId,
          'trainer_id': 'trainer-1',
          'name': 'Deload Week',
          'duration_type': 'weekly',
          'is_active': false,
          'workout_days': const [],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans(String traineeId) async => [
        {
          'id': 'dp-1',
          'trainee_id': traineeId,
          'trainer_id': 'trainer-1',
          'name': 'Cut Diet',
          'is_active': true,
          'diet_plan_meals': const [],
        },
      ];
}

void main() {
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;
  late _MockUser user;
  late _MockSession session;
  late _MockBox box;
  late _MockSupabaseClient supabaseClient;
  late _MockGoTrueClient goTrueClient;
  late _FakeMergedPlanService planService;

  final traineeRows = List<Map<String, dynamic>>.generate(
    18,
    (index) {
      final numStr = (index + 1).toString().padLeft(2, '0');
      return {
        'id': 't-$numStr',
        'full_name': index == 0
            ? 'Ahmad Alpha'
            : index == 14
                ? 'Zainab Target'
                : 'Member $numStr',
        'email': 'member$numStr@gym.test',
        'is_active': true,
      };
    },
  );

  final assignmentRows =
      traineeRows.map((r) => {'trainee_id': r['id']}).toList();

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    user = _MockUser();
    session = _MockSession();
    box = _MockBox();
    supabaseClient = _MockSupabaseClient();
    goTrueClient = _MockGoTrueClient();
    planService = _FakeMergedPlanService(supabaseClient);

    when(() => user.id).thenReturn('trainer-1');
    when(() => user.isAnonymous).thenReturn(false);
    when(() => user.appMetadata).thenReturn(const {});
    when(() => user.userMetadata).thenReturn(const {});
    when(() => session.user).thenReturn(user);

    when(() => authService.currentSession).thenReturn(session);
    when(() => authService.currentUser).thenReturn(user);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => authStream.stream);
    when(() => authService.signOut())
        .thenAnswer((_) async => const ApiSuccess(null));

    when(() => box.get(any())).thenReturn(null);
    when(() => box.put(any(), any())).thenAnswer((_) async {});
    when(() => supabaseClient.auth).thenReturn(goTrueClient);
    when(() => goTrueClient.currentUser).thenReturn(user);
    when(() => supabaseClient.from('trainer_assignments')).thenAnswer(
      (_) => _FakeTableBuilder(assignmentRows),
    );
    when(() => supabaseClient.from('profiles')).thenAnswer(
      (_) => _FakeTableBuilder(traineeRows),
    );
  });

  tearDown(() async {
    await authStream.close();
  });

  Widget buildTrainerApp({
    String initialRoute = AppRoutes.trainerTrainees,
    String language = 'en',
  }) {
    when(() => box.get('app_language')).thenReturn(language);
    return ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(authService),
        supabaseClientProvider.overrideWithValue(supabaseClient),
        appPreferencesProvider.overrideWith(
          (_) => AppPreferencesController(box, supabaseClient),
        ),
        currentProfileProvider.overrideWith(
          (_) async => const {
            'id': 'trainer-1',
            'role': 'trainer',
            'full_name': 'Mina Coach',
            'email': 'mina@gym.test',
            'is_active': true,
          },
        ),
        trainerTodayDataSourceProvider.overrideWithValue(_FakeTrainerToday()),
        trainerPlanServiceProvider.overrideWithValue(planService),
      ],
      child: GymGenieApp(initialRoute: initialRoute),
    );
  }

  testWidgets(
      'debounces search, shows batched plan badges, opens child route with single AppBar & bottom nav, preserves expanded plan and list scroll/search on back',
      (tester) async {
    await tester.pumpWidget(buildTrainerApp());
    await tester.pumpAndSettle();

    // Batched plan indicator query runs ONCE for the entire list (zero N+1).
    expect(planService.activePlanBatchCalls, 1);
    expect(find.text('Active workout'), findsWidgets);
    expect(find.text('Active nutrition'), findsWidgets);

    // Debounce: typing immediately does NOT filter before 250ms elapses.
    final searchField =
        find.byKey(const ValueKey('people-search-trainer-trainee'));
    await tester.enterText(searchField, 'Zainab');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Ahmad Alpha'), findsOneWidget);

    // After debounce completes, list is filtered to Zainab Target.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    expect(find.text('Ahmad Alpha'), findsNothing);
    expect(find.text('Zainab Target'), findsOneWidget);

    // Clear search and scroll down to verify scroll preservation on back.
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Ahmad Alpha'), findsOneWidget);

    final listScrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Zainab Target'),
      300,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    final scrollStateBefore =
        tester.state<ScrollableState>(listScrollable).position.pixels;
    expect(scrollStateBefore, greaterThan(0));

    // Open Zainab Target from the scrolled list.
    await tester.tap(find.text('Zainab Target'));
    await tester.pumpAndSettle();

    // Child route opened: bottom nav stays visible, exactly ONE AppBar, header present.
    expect(find.byType(TrainerTraineeRoutePage), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byKey(const ValueKey('trainer-trainee-header')), findsOneWidget);
    expect(find.text('member15@gym.test'), findsOneWidget);

    // Expand workout plan, switch to Nutrition plans (FAB updates), switch back -> still expanded!
    expect(find.text('New workout plan'), findsOneWidget);
    await tester.tap(find.text('Hypertrophy Block'));
    await tester.pumpAndSettle();
    expect(find.text('Upper A'), findsOneWidget);

    await tester.tap(find.text('Nutrition plans'));
    await tester.pumpAndSettle();
    expect(find.text('New nutrition plan'), findsOneWidget);
    expect(find.text('Cut Diet'), findsOneWidget);

    await tester.tap(find.text('Workout plans'));
    await tester.pumpAndSettle();
    expect(find.text('New workout plan'), findsOneWidget);
    expect(find.text('Upper A'), findsOneWidget);

    // Back returns to Trainees list with scroll position preserved.
    await tester.tap(find.byType(BackButtonIcon));
    await tester.pumpAndSettle();
    expect(find.byType(PeoplePage), findsOneWidget);
    final scrollStateAfter =
        tester.state<ScrollableState>(listScrollable).position.pixels;
    expect(scrollStateAfter, closeTo(scrollStateBefore, 5));

    // Search text is also preserved when opening a trainee and returning.
    await tester.enterText(searchField, 'Zainab');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('Zainab Target'), findsOneWidget);
    await tester.tap(find.text('Zainab Target'));
    await tester.pumpAndSettle();
    expect(find.byType(TrainerTraineeRoutePage), findsOneWidget);

    await tester.tap(find.byType(BackButtonIcon));
    await tester.pumpAndSettle();
    expect(find.byType(PeoplePage), findsOneWidget);
    expect(find.text('Zainab'), findsOneWidget);
    expect(find.text('Zainab Target'), findsOneWidget);
    expect(find.text('Ahmad Alpha'), findsNothing);
  });

  testWidgets('inactive trainee passed via initialTrainee shows not-found state',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trainerPlanServiceProvider.overrideWithValue(planService),
        ],
        child: MaterialApp(
          theme: AppTheme.lightThemeFor(const Locale('en')),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: const TrainerTraineeRoutePage(
            traineeId: 't-inactive',
            initialTrainee: {
              'id': 't-inactive',
              'full_name': 'Inactive Member',
              'email': 'inactive@gym.test',
              'is_active': false,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('trainer-trainee-not-found')),
      findsOneWidget,
    );
    expect(find.text('Trainee not found'), findsOneWidget);
  });

  testWidgets(
      'merged trainee page renders cleanly in Arabic RTL dark mode at 320dp and 1.3x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trainerPlanServiceProvider.overrideWithValue(planService),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          theme: AppTheme.lightThemeFor(const Locale('ar')),
          darkTheme: AppTheme.darkThemeFor(const Locale('ar')),
          themeMode: ThemeMode.dark,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: TrainerTraineeRoutePage(
            traineeId: 't-01',
            initialTrainee: const {
              'id': 't-01',
              'full_name': 'أحمد المتدرب',
              'email': 'ahmad@gym.test',
              'is_active': true,
            },
            service: planService,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('خطة تمرين جديدة'), findsOneWidget);
  });
}
