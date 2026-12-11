import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/design_system/gallery/component_gallery_page.dart';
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
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';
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
  sb.PostgrestTransformBuilder<List<Map<String, dynamic>>> order(
    String column, {
    bool ascending = false,
    bool nullsFirst = false,
    String? referencedTable,
  }) =>
      _EmptyTransformBuilder();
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
    bool enableDebugRoutes = false,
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
        traineePlansReaderProvider.overrideWithValue(_FakeTraineePlans()),
      ],
      child: GymGenieApp(
        initialRoute: initialRoute,
        enableDebugRoutes: enableDebugRoutes,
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

    testWidgets('trainer is guarded from owner routes and sees 4 tabs',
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
      expect(find.text('Today'), findsWidgets);
      expect(find.text('Trainees'), findsOneWidget);
      expect(find.text('Plans'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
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

  group('Debug-only gallery route guard', () {
    testWidgets('blocks /debug/gallery when enableDebugRoutes is false',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.debugGallery,
          profile: const {
            'id': 'u',
            'role': 'owner',
            'full_name': 'Alex Owner',
            'is_active': true,
          },
          enableDebugRoutes: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ComponentGalleryPage), findsNothing);
      expect(find.byType(OwnerOverviewPage), findsOneWidget);
    });

    testWidgets('allows /debug/gallery when enableDebugRoutes is true',
        (tester) async {
      await tester.pumpWidget(
        buildApp(
          initialRoute: AppRoutes.debugGallery,
          profile: const {
            'id': 'u',
            'role': 'owner',
            'full_name': 'Alex Owner',
            'is_active': true,
          },
          enableDebugRoutes: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(ComponentGalleryPage), findsOneWidget);
    });
  });
}
