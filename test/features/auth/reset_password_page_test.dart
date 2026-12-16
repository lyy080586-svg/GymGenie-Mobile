import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/pages/reset_password_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

void main() {
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;
  late _MockUser lockedUser;
  late _MockUser unlockedUser;
  late _MockSession session;

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    lockedUser = _MockUser();
    unlockedUser = _MockUser();
    session = _MockSession();

    when(() => lockedUser.id).thenReturn('user-1');
    when(() => lockedUser.email).thenReturn('trainee@gym.test');
    when(() => lockedUser.isAnonymous).thenReturn(false);
    when(() => lockedUser.appMetadata)
        .thenReturn(const {'must_change_password': true});
    when(() => lockedUser.userMetadata)
        .thenReturn(const {'must_change_password': true});

    when(() => unlockedUser.id).thenReturn('user-1');
    when(() => unlockedUser.isAnonymous).thenReturn(false);
    when(() => unlockedUser.appMetadata)
        .thenReturn(const {'must_change_password': false});
    when(() => unlockedUser.userMetadata)
        .thenReturn(const {'must_change_password': false});

    when(() => session.user).thenReturn(lockedUser);
    when(() => authService.currentSession).thenReturn(session);
    when(() => authService.currentUser).thenReturn(lockedUser);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => authStream.stream);
    when(() => authService.signOut())
        .thenAnswer((_) async => const ApiSuccess(null));
  });

  tearDown(() async {
    await authStream.close();
  });

  Widget buildHarness({
    Locale locale = const Locale('en'),
    ThemeMode themeMode = ThemeMode.light,
    Duration requestTimeout = const Duration(seconds: 20),
    String role = 'trainee',
  }) {
    return ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(authService),
        currentProfileProvider.overrideWith(
          (ref) async => {
            'id': 'user-1',
            'email': 'trainee@gym.test',
            'full_name': 'Omar Trainee',
            'role': role,
            'is_active': true,
          },
        ),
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
        routes: {
          AppRoutes.login: (_) => const Scaffold(body: Text('Login Marker')),
          AppRoutes.home: (_) => const Scaffold(body: Text('Home Marker')),
          AppRoutes.traineeHome: (_) =>
              const Scaffold(body: Text('Trainee Home Marker')),
          AppRoutes.trainerToday: (_) =>
              const Scaffold(body: Text('Trainer Home Marker')),
        },
        home: ResetPasswordPage(
          isMandatory: true,
          requestTimeout: requestTimeout,
        ),
      ),
    );
  }

  testWidgets('password visibility icons show eye-off when hidden and eye when visible',
      (tester) async {
    await tester.pumpWidget(buildHarness());
    await tester.pumpAndSettle();

    // Both password fields start hidden -> eye-off icon on both.
    expect(find.byIcon(Icons.visibility_off_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.visibility_outlined), findsNothing);

    // Toggle first field -> visible (eye icon); second stays hidden (eye-off).
    await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
    await tester.pump();
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);

    // Toggle second field -> both visible (eye icon).
    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pump();
    expect(find.byIcon(Icons.visibility_outlined), findsNWidgets(2));
    expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
  });

  testWidgets('shows live password strength hint as the user types',
      (tester) async {
    await tester.pumpWidget(buildHarness());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'abc');
    await tester.pump();
    expect(find.text('Password strength: Weak'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'abcdef12');
    await tester.pump();
    expect(find.text('Password strength: Fair'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'StrongPass12!');
    await tester.pump();
    expect(find.text('Password strength: Strong'), findsOneWidget);
  });

  testWidgets('stops spinner and shows error when updatePassword throws unexpectedly',
      (tester) async {
    when(() => authService.updatePassword(newPassword: any(named: 'newPassword')))
        .thenThrow(Exception('Unexpected SDK failure'));

    await tester.pumpWidget(buildHarness());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'NewPass123!');
    await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123!');
    final submitBtn = find.text('Save New Password');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.byKey(const ValueKey('reset-password-error-banner')),
      findsOneWidget,
    );
  });

  testWidgets('stops spinner and shows timeout retry message when request hangs',
      (tester) async {
    final neverCompletes = Completer<ApiResponse<void>>();
    when(() => authService.updatePassword(newPassword: any(named: 'newPassword')))
        .thenAnswer((_) => neverCompletes.future);

    await tester.pumpWidget(
      buildHarness(requestTimeout: const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'NewPass123!');
    await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123!');
    final submitBtn = find.text('Save New Password');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('The request timed out. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('shows localized Arabic message for same password error',
      (tester) async {
    when(() => authService.updatePassword(newPassword: any(named: 'newPassword')))
        .thenAnswer(
      (_) async => const ApiFailure(
        ValidationException(
          message: 'New password cannot be the same as your current password.',
        ),
      ),
    );

    await tester.pumpWidget(buildHarness(locale: const Locale('ar')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'OldPass123!');
    await tester.enterText(find.byType(TextFormField).at(1), 'OldPass123!');
    final submitBtn =
        find.byKey(const ValueKey('reset-password-submit-button'));
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.byKey(const ValueKey('reset-password-error-banner')),
      findsOneWidget,
    );
    // Must display exact Arabic localized error, never raw English.
    expect(
      find.text('يجب أن تختلف كلمة المرور الجديدة عن الحالية.'),
      findsOneWidget,
    );
    expect(
      find.text('New password cannot be the same as your current password.'),
      findsNothing,
    );
  });

  testWidgets('redirects to login when session has expired', (tester) async {
    when(() => authService.updatePassword(newPassword: any(named: 'newPassword')))
        .thenAnswer((_) async => const ApiFailure(SessionExpiredException()));

    await tester.pumpWidget(buildHarness());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'NewPass123!');
    await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123!');
    final submitBtn = find.text('Save New Password');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.text('Login Marker'), findsOneWidget);
  });

  testWidgets('navigates to role home after successful mandatory password reset',
      (tester) async {
    when(() => authService.updatePassword(newPassword: any(named: 'newPassword')))
        .thenAnswer((_) async {
      when(() => authService.currentUser).thenReturn(unlockedUser);
      when(() => session.user).thenReturn(unlockedUser);
      return const ApiSuccess(null);
    });

    await tester.pumpWidget(buildHarness(role: 'trainee'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'NewPass123!');
    await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123!');
    final submitBtn = find.text('Save New Password');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.text('Trainee Home Marker'), findsOneWidget);
  });

  testWidgets(
      'when password saves but flag clear fails, shows specific message and retries only Step 2',
      (tester) async {
    when(() => authService.updatePassword(newPassword: any(named: 'newPassword')))
        .thenAnswer(
      (_) async => const ApiFailure(
        PasswordFlagClearException(errorCode: 'refresh_token_not_found'),
      ),
    );
    when(
      () => authService.completeMandatoryFlagClear(
        email: 'trainee@gym.test',
        newPassword: 'NewPass123!',
      ),
    ).thenAnswer((_) async {
      when(() => authService.currentUser).thenReturn(unlockedUser);
      when(() => session.user).thenReturn(unlockedUser);
      return const ApiSuccess(null);
    });

    await tester.pumpWidget(buildHarness(role: 'trainee'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'NewPass123!');
    await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123!');
    final submitBtn =
        find.byKey(const ValueKey('reset-password-submit-button'));
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    // Must tell the user password WAS saved, not show a generic save failure.
    expect(
      find.text(
        'Your new password was saved, but finishing your account setup failed. Tap retry to finish without changing your password again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Retry finishing setup'), findsOneWidget);
    expect(find.text('Sign in with new password'), findsOneWidget);

    // Tapping Retry calls ONLY Step 2 (never calls updatePassword again).
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    verify(() => authService.updatePassword(newPassword: 'NewPass123!'))
        .called(1);
    verify(
      () => authService.completeMandatoryFlagClear(
        email: 'trainee@gym.test',
        newPassword: 'NewPass123!',
      ),
    ).called(1);
    expect(find.text('Trainee Home Marker'), findsOneWidget);
  });
}
