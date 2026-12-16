import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/features/home/presentation/widgets/role_app_shell.dart';
import 'package:gym_genie/features/splash/presentation/pages/splash_page.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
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

class _FakeTraineePlans implements TraineePlansReader {
  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => const [];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => const [];
}

Widget _wrapPage({
  required Widget child,
  required AuthService authService,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      authServiceProvider.overrideWithValue(authService),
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
      routes: {
        AppRoutes.login: (_) => const LoginPage(),
        AppRoutes.forgotPassword: (_) => const ForgotPasswordPage(),
        AppRoutes.resetPassword: (_) => const ResetPasswordPage(),
        AppRoutes.home: (_) => const Scaffold(body: Text('Home Marker')),
      },
      home: child,
    ),
  );
}

void main() {
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;
  late _MockUser user;
  late _MockSession session;

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    user = _MockUser();
    session = _MockSession();

    when(() => user.id).thenReturn('user-1');
    when(() => user.isAnonymous).thenReturn(false);
    when(() => user.appMetadata).thenReturn(const {});
    when(() => user.userMetadata).thenReturn(const {});
    when(() => session.user).thenReturn(user);

    when(() => authService.currentSession).thenReturn(null);
    when(() => authService.currentUser).thenReturn(null);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => authStream.stream);
    when(() => authService.signOut())
        .thenAnswer((_) async => const ApiSuccess(null));
  });

  tearDown(() async {
    await authStream.close();
  });

  group('Phase 3a SplashPage', () {
    testWidgets('navigates immediately without a 2-second forced timer',
        (tester) async {
      await tester.pumpWidget(
        _wrapPage(
          child: const SplashPage(),
          authService: authService,
        ),
      );
      // Single frame + settle with zero artificial delay.
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(SplashPage), findsNothing);
    });
  });

  group('Phase 3a LoginPage', () {
    testWidgets('validates fields and prevents double-submit while loading',
        (tester) async {
      final signInCompleter = Completer<ApiResponse<sb.User>>();
      when(
        () => authService.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) => signInCompleter.future);

      await tester.pumpWidget(
        _wrapPage(
          child: const LoginPage(),
          authService: authService,
        ),
      );
      await tester.pumpAndSettle();

      // Empty submit shows validation errors.
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your email'), findsOneWidget);
      expect(find.text('Please enter your password'), findsOneWidget);

      // Invalid email shows email validation error.
      await tester.enterText(find.byType(TextFormField).at(0), 'not-an-email');
      await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a valid email'), findsOneWidget);

      // Valid credentials: rapid double tap invokes signIn only once.
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'member@gym.test',
      );
      await tester.tap(find.text('Sign In'));
      await tester.pump();
      await tester.tap(find.text('Sign In'), warnIfMissed: false);
      await tester.pump();

      verify(
        () => authService.signIn(
          email: 'member@gym.test',
          password: 'secret123',
        ),
      ).called(1);

      // Failure surfaces inline error banner.
      signInCompleter.complete(
        const ApiFailure(
          ServerException(message: 'Invalid login credentials'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('login-error-banner')), findsOneWidget);
    });

    testWidgets('renders cleanly at 320dp width and 1.3x text scale in Arabic',
        (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapPage(
          child: const LoginPage(),
          authService: authService,
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 3a ForgotPasswordPage', () {
    testWidgets('validates email, prevents double submit, and shows success',
        (tester) async {
      final completer = Completer<ApiResponse<void>>();
      when(
        () => authService.resetPasswordForEmail(
          email: any(named: 'email'),
          redirectTo: any(named: 'redirectTo'),
        ),
      ).thenAnswer((_) => completer.future);

      await tester.pumpWidget(
        _wrapPage(
          child: const ForgotPasswordPage(),
          authService: authService,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'user@gym.test');
      await tester.tap(find.text('Send Reset Link'));
      await tester.pump();
      await tester.tap(find.text('Send Reset Link'), warnIfMissed: false);
      await tester.pump();

      verify(
        () => authService.resetPasswordForEmail(
          email: 'user@gym.test',
          redirectTo: 'io.supabase.gymgenie://reset-password',
        ),
      ).called(1);

      completer.complete(const ApiSuccess(null));
      await tester.pumpAndSettle();

      expect(find.text('Check Your Email'), findsOneWidget);
    });
  });

  group('Phase 3a password recovery deep link & ResetPasswordPage', () {
    testWidgets('routes passwordRecovery auth event to ResetPasswordPage',
        (tester) async {
      final box = _MockBox();
      final supabaseClient = _MockSupabaseClient();
      final goTrueClient = _MockGoTrueClient();
      when(() => box.get(any())).thenReturn(null);
      when(() => supabaseClient.auth).thenReturn(goTrueClient);
      when(() => goTrueClient.currentUser).thenReturn(user);
      when(() => authService.currentSession).thenReturn(session);
      when(() => authService.currentUser).thenReturn(user);
      when(
        () => authService.updatePassword(newPassword: any(named: 'newPassword')),
      ).thenAnswer((_) async => const ApiSuccess(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(authService),
            supabaseClientProvider.overrideWithValue(supabaseClient),
            appPreferencesProvider.overrideWith(
              (_) => AppPreferencesController(box, supabaseClient),
            ),
            currentProfileProvider.overrideWith(
              (_) async => const {
                'id': 'user-1',
                'role': 'trainee',
                'full_name': 'Sara',
                'is_active': true,
              },
            ),
            traineePlansReaderProvider.overrideWithValue(_FakeTraineePlans()),
          ],
          child: const GymGenieApp(initialRoute: AppRoutes.traineeHome),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ResetPasswordPage), findsNothing);

      // Simulate deep-link recovery callback from Supabase Auth.
      authStream.add(sb.AuthState(sb.AuthChangeEvent.passwordRecovery, session));
      await tester.pumpAndSettle();

      expect(find.byType(ResetPasswordPage), findsOneWidget);
      final page =
          tester.widget<ResetPasswordPage>(find.byType(ResetPasswordPage));
      expect(page.isMandatory, isFalse);

      // Update password clears recovery lock and routes back to home.
      await tester.enterText(find.byType(TextFormField).at(0), 'newpass123');
      await tester.enterText(find.byType(TextFormField).at(1), 'newpass123');
      await tester.tap(find.text('Save New Password'));
      await tester.pumpAndSettle();

      verify(() => authService.updatePassword(newPassword: 'newpass123'))
          .called(1);
      expect(find.byType(ResetPasswordPage), findsNothing);
    });
  });

  group('Phase 3a TraineeProgressPlaceholderTab copy', () {
    testWidgets('omits body metrics/measurements in EN and AR', (tester) async {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        await tester.pumpWidget(
          _wrapPage(
            child: const Scaffold(body: TraineeProgressPlaceholderTab()),
            authService: authService,
            locale: locale,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('body metrics'), findsNothing);
        expect(find.textContaining('body measurements'), findsNothing);
        expect(find.textContaining('مقاييس الجسم'), findsNothing);
      }
    });
  });
}
