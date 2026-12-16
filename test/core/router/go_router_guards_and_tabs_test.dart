import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/features/owner/presentation/pages/owner_overview_page.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainer/data/trainer_monitoring_repository.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_performance_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_plans_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_progress_photos_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';
import 'package:gym_genie/features/people/presentation/pages/people_page.dart';
import 'package:gym_genie/main.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

class _MockAuthService extends Mock implements AuthService {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

class _MockBox extends Mock implements Box<String> {}

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _FakeOwnerDashboard implements OwnerDashboardDataSource {
  @override
  Future<OwnerDashboardSummary> loadSummary() async =>
      const OwnerDashboardSummary(
        totalTrainers: 2,
        activeTrainers: 2,
        totalTrainees: 5,
        activeTrainees: 4,
        activeSubscriptions: 4,
        pausedSubscriptions: 0,
        expiredSubscriptions: 1,
        expiringSoon: 1,
        recentRegistrations: [],
      );
}

class _FakeTrainerToday implements TrainerTodayDataSource {
  @override
  Future<List<Map<String, dynamic>>> loadAssignedTrainees() async => const [
        {
          'id': 't-1',
          'full_name': 'Omar Trainee',
          'email': 'omar@gym.test',
          'is_active': true,
        },
      ];
}

class _FakeTrainerMonitoringRepo implements TrainerMonitoringRepository {
  @override
  Future<List<AssignedTraineeSummary>> fetchAssignedTrainees() async => const [
        AssignedTraineeSummary(
          id: 't-1',
          fullName: 'Omar Trainee',
          email: 'omar@gym.test',
        ),
      ];

  @override
  Future<TrainerPerformanceReport> fetchPerformanceReport(
    String traineeId, {
    int days = 30,
    int? year,
  }) async =>
      TrainerPerformanceReport.empty(traineeId, year: year);

  @override
  Future<TrainerProgressPhotoPair> fetchProgressPhotos(String traineeId) async =>
      TrainerProgressPhotoPair.empty;
}

class _FakeTrainerPlanService extends TrainerPlanService {
  _FakeTrainerPlanService(super.client);

  @override
  Future<Map<String, dynamic>?> assignedTraineeById(String traineeId) async {
    if (traineeId == 't-1') {
      return const {
        'id': 't-1',
        'full_name': 'Omar Trainee',
        'email': 'omar@gym.test',
        'is_active': true,
      };
    }
    return null;
  }

  @override
  Future<List<Map<String, dynamic>>> workoutPlans(String traineeId) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans(String traineeId) async =>
      const [];

  @override
  Future<({Set<String> workoutTraineeIds, Set<String> nutritionTraineeIds})>
      activePlanTraineeIds(List<String> traineeIds) async => (
            workoutTraineeIds: const {'t-1'},
            nutritionTraineeIds: const <String>{},
          );
}

class _FakeTraineePlans implements TraineePlansReader {
  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => const [];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => const [];
}

class _EmptyTableBuilder extends Fake implements sb.SupabaseQueryBuilder {
  @override
  sb.PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) =>
      _EmptyFilterBuilder();
}

class _EmptyFilterBuilder extends Fake
    implements sb.PostgrestFilterBuilder<List<Map<String, dynamic>>> {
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
      _EmptyTransformBuilder();

  @override
  Future<R> then<R>(
    FutureOr<R> Function(List<Map<String, dynamic>> value) onValue, {
    Function? onError,
  }) =>
      Future<List<Map<String, dynamic>>>.value(const [])
          .then(onValue, onError: onError);
}

class _EmptyTransformBuilder extends Fake
    implements sb.PostgrestTransformBuilder<List<Map<String, dynamic>>> {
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
      Future<List<Map<String, dynamic>>>.value(const [])
          .then(onValue, onError: onError);
}

void main() {
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;
  late _MockUser user;
  late _MockSession session;
  late _MockBox box;
  late _MockSupabaseClient supabaseClient;
  late _MockGoTrueClient goTrueClient;

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    user = _MockUser();
    session = _MockSession();
    box = _MockBox();
    supabaseClient = _MockSupabaseClient();
    goTrueClient = _MockGoTrueClient();

    when(() => user.id).thenReturn('user-1');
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
    when(() => supabaseClient.auth).thenReturn(goTrueClient);
    when(() => goTrueClient.currentUser).thenReturn(user);
    when(() => supabaseClient.from(any())).thenAnswer(
      (_) => _EmptyTableBuilder(),
    );
  });

  tearDown(() async {
    await authStream.close();
  });

  Widget buildApp({
    required String initialRoute,
    required Map<String, dynamic> profile,
    bool authenticated = true,
    bool mustChangePassword = false,
  }) {
    if (!authenticated) {
      when(() => authService.currentSession).thenReturn(null);
      when(() => authService.currentUser).thenReturn(null);
      when(() => goTrueClient.currentUser).thenReturn(null);
    } else if (mustChangePassword) {
      when(() => user.userMetadata)
          .thenReturn(const {'must_change_password': true});
    }

    return ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(authService),
        supabaseClientProvider.overrideWithValue(supabaseClient),
        appPreferencesProvider.overrideWith(
          (_) => AppPreferencesController(box, supabaseClient),
        ),
        currentProfileProvider.overrideWith((_) async => profile),
        ownerDashboardDataSourceProvider
            .overrideWithValue(_FakeOwnerDashboard()),
        trainerTodayDataSourceProvider.overrideWithValue(_FakeTrainerToday()),
        trainerPlanServiceProvider
            .overrideWithValue(_FakeTrainerPlanService(supabaseClient)),
        trainerMonitoringRepositoryProvider
            .overrideWithValue(_FakeTrainerMonitoringRepo()),
        traineePlansReaderProvider.overrideWithValue(_FakeTraineePlans()),
      ],
      child: GymGenieApp(
        initialRoute: initialRoute,
      ),
    );
  }

  group('GoRouter auth and mandatory password guards', () {
    testWidgets('redirects unauthenticated access on protected routes to LoginPage',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.ownerOverview,
          profile: const {'id': 'u', 'role': 'owner', 'is_active': true},
          authenticated: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('allows unauthenticated access to ForgotPasswordPage',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.forgotPassword,
          profile: const {'id': 'u', 'role': 'owner', 'is_active': true},
          authenticated: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ForgotPasswordPage), findsOneWidget);
    });

    testWidgets('locks user onto mandatory ResetPasswordPage when mustChangePassword is true',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.ownerOverview,
          profile: const {'id': 'u', 'role': 'owner', 'is_active': true},
          mustChangePassword: true,
        ),
      );
      await tester.pumpAndSettle();

      final resetPage =
          tester.widget<ResetPasswordPage>(find.byType(ResetPasswordPage));
      expect(resetPage.isMandatory, isTrue);
    });
  });

  group('GoRouter role guards, tabs, and state preservation', () {
    testWidgets('owner is guarded from trainer/trainee routes and sees 4 tabs',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerToday,
          profile: const {
            'id': 'u',
            'role': 'owner',
            'full_name': 'Alex Owner',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OwnerOverviewPage), findsOneWidget);
      expect(find.text('Overview'), findsWidgets);
      expect(find.text('People'), findsOneWidget);
      expect(find.text('Subscriptions'), findsWidgets);
      expect(find.text('Chat'), findsOneWidget);
    });

    testWidgets('trainer is guarded from owner routes and sees 4 tabs in order',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.ownerOverview,
          profile: const {
            'id': 'u',
            'role': 'trainer',
            'full_name': 'Mina Coach',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TrainerTodayPage), findsOneWidget);
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      final labels = navBar.destinations
          .cast<NavigationDestination>()
          .map((d) => d.label)
          .toList();
      expect(labels, ['Today', 'Trainees', 'Reports', 'Chat']);
      expect(find.text('Plans'), findsNothing);
    });

    testWidgets('redirects legacy /trainer/plans to /trainer/trainees for trainer',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerPlans,
          profile: const {
            'id': 'u',
            'role': 'trainer',
            'full_name': 'Mina Coach',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PeoplePage), findsOneWidget);
      final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(navBar.selectedIndex, 1);
    });

    testWidgets(
        'deep linking /trainer/trainees/:id keeps bottom nav visible with single AppBar and preserves state across tab switches',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerTraineeDetailPath('t-1'),
          profile: const {
            'id': 'u',
            'role': 'trainer',
            'full_name': 'Mina Coach',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TrainerTraineeRoutePage), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Omar Trainee'), findsWidgets);

      // Switch to Nutrition plans tab, then switch bottom tabs and return.
      await tester.tap(find.text('Nutrition plans'));
      await tester.pumpAndSettle();
      expect(find.text('New nutrition plan'), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Today'));
      await tester.pumpAndSettle();
      expect(find.byType(TrainerTodayPage), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Trainees'));
      await tester.pumpAndSettle();
      expect(find.byType(TrainerTraineeRoutePage), findsOneWidget);
      expect(find.text('New nutrition plan'), findsOneWidget);
    });

    testWidgets(
        'deep linking unknown or unassigned /trainer/trainees/:id shows clear not-found state',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerTraineeDetailPath('missing-id'),
          profile: const {
            'id': 'u',
            'role': 'trainer',
            'full_name': 'Mina Coach',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('trainer-trainee-not-found')), findsOneWidget);
      expect(find.text('Trainee not found'), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
    });

    testWidgets('trainee is blocked from /trainer/trainees/:id',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerTraineeDetailPath('t-1'),
          profile: const {
            'id': 'u',
            'role': 'trainee',
            'full_name': 'Sara Member',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TraineeFoundationPage), findsOneWidget);
      expect(find.byType(TrainerTraineeRoutePage), findsNothing);
    });

    testWidgets('owner is blocked from /trainer/plans and /trainer/trainees/:id',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerPlans,
          profile: const {
            'id': 'u',
            'role': 'owner',
            'full_name': 'Alex Owner',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OwnerOverviewPage), findsOneWidget);
      expect(find.byType(TrainerTraineeRoutePage), findsNothing);
    });

    testWidgets('trainer can open Performance Monitoring and Progress Photos routes',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerReports,
          profile: const {
            'id': 'u',
            'role': 'trainer',
            'full_name': 'Mina Coach',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TrainerPerformancePage), findsOneWidget);

      await tester.tap(find.text('Progress Photos'));
      await tester.pumpAndSettle();
      expect(find.byType(TrainerProgressPhotosPage), findsOneWidget);
    });

    testWidgets('trainee is blocked from trainer reports and progress photos routes',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerProgressPhotos,
          profile: const {
            'id': 'u',
            'role': 'trainee',
            'full_name': 'Sara Member',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TraineeFoundationPage), findsOneWidget);
      expect(find.byType(TrainerProgressPhotosPage), findsNothing);
    });

    testWidgets('gym owner is blocked from trainer progress photos route',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.trainerProgressPhotos,
          profile: const {
            'id': 'u',
            'role': 'owner',
            'full_name': 'Alex Owner',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OwnerOverviewPage), findsOneWidget);
      expect(find.byType(TrainerProgressPhotosPage), findsNothing);
    });

    testWidgets('trainee is guarded from owner routes and sees 5 tabs',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.ownerOverview,
          profile: const {
            'id': 'u',
            'role': 'trainee',
            'full_name': 'Sara Member',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TraineeFoundationPage), findsOneWidget);
      expect(find.text('Home'), findsWidgets);
      expect(find.text('Workout'), findsOneWidget);
      expect(find.text('Nutrition'), findsOneWidget);
      expect(find.text('Progress'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
    });

    testWidgets('preserves People tab search input across tab switches',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.ownerOverview,
          profile: const {
            'id': 'u',
            'role': 'owner',
            'full_name': 'Alex Owner',
            'is_active': true,
          },
        ),
      );
      await tester.pumpAndSettle();

      // Switch to People tab and enter a search query.
      await tester.tap(find.text('People'));
      await tester.pumpAndSettle();
      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'Nadia');
      await tester.pump();
      expect(find.text('Nadia'), findsOneWidget);

      // Switch back to Overview, then return to People.
      await tester.tap(find.widgetWithText(NavigationDestination, 'Overview'));
      await tester.pumpAndSettle();
      expect(find.byType(OwnerOverviewPage), findsOneWidget);

      await tester.tap(find.widgetWithText(NavigationDestination, 'People'));
      await tester.pumpAndSettle();
      expect(find.text('Nadia'), findsOneWidget);
    });
  });
}
