import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/features/auth/presentation/pages/login_page.dart';
import 'package:gym_genie/main.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

class _MockBox extends Mock implements Box<String> {}

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AppAuthState & AuthNotifier lifecycle', () {
    test('copyWith clears errorMessage when null is passed explicitly', () {
      const initial = AppAuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: 'Invalid credentials',
      );

      final preserved = initial.copyWith(status: AuthStatus.loading);
      expect(preserved.errorMessage, 'Invalid credentials');

      final cleared = initial.copyWith(
        status: AuthStatus.loading,
        errorMessage: null,
      );
      expect(cleared.status, AuthStatus.loading);
      expect(cleared.errorMessage, isNull);
    });

    test('AuthNotifier.dispose cancels authStateChanges subscription', () {
      final controller = StreamController<sb.AuthState>();
      final authService = _MockAuthService();
      when(() => authService.currentSession).thenReturn(null);
      when(() => authService.currentUser).thenReturn(null);
      when(() => authService.authStateChanges)
          .thenAnswer((_) => controller.stream);

      final notifier = AuthNotifier(authService);
      expect(controller.hasListener, isTrue);

      notifier.dispose();
      expect(controller.hasListener, isFalse);

      addTearDown(controller.close);
    });
  });

  group('GymGenieRoot startup failure fallback', () {
    testWidgets(
      'shows fallback screen on startup failure and transitions on retry success',
      (tester) async {
        var attempts = 0;
        var shouldSucceed = false;

        await tester.pumpWidget(
          GymGenieRoot(
            initialSuccess: false,
            onRetry: () async {
              attempts++;
              return shouldSucceed;
            },
            appBuilder: () => const MaterialApp(
              home: Scaffold(body: Text('Main App Ready')),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('GymGenie could not start'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Main App Ready'), findsNothing);

        // First retry still fails -> remains on fallback screen.
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(attempts, 1);
        expect(find.text('GymGenie could not start'), findsOneWidget);

        // Second retry succeeds -> transitions to main app.
        shouldSucceed = true;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(attempts, 2);
        expect(find.text('Main App Ready'), findsOneWidget);
      },
    );
  });

  group('GymGenieApp global auth redirect', () {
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
      when(() => goTrueClient.currentUser).thenReturn(null);
    });

    tearDown(() async {
      await authStream.close();
    });

    testWidgets(
      'redirects to LoginPage when session expires mid-session',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(authService),
              appPreferencesProvider.overrideWith(
                (_) => AppPreferencesController(box, supabaseClient),
              ),
              currentProfileProvider.overrideWith(
                (_) async => throw const sb.AuthException(
                  'Your GymGenie account is currently deactivated.',
                ),
              ),
            ],
            child: const GymGenieApp(initialRoute: AppRoutes.home),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginPage), findsNothing);

        // Simulate session expiration from Supabase Auth stream.
        authStream.add(const sb.AuthState(sb.AuthChangeEvent.signedOut, null));
        await tester.pumpAndSettle();

        expect(find.byType(LoginPage), findsOneWidget);
      },
    );

    testWidgets(
      'redirects to LoginPage when signing out from access-blocked HomePage',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authServiceProvider.overrideWithValue(authService),
              appPreferencesProvider.overrideWith(
                (_) => AppPreferencesController(box, supabaseClient),
              ),
              currentProfileProvider.overrideWith(
                (_) async => throw const sb.AuthException(
                  'Your GymGenie account is currently deactivated.',
                ),
              ),
            ],
            child: const GymGenieApp(initialRoute: AppRoutes.home),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign out'), findsOneWidget);
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        verify(() => authService.signOut()).called(1);
        expect(find.byType(LoginPage), findsOneWidget);
      },
    );
  });
}
