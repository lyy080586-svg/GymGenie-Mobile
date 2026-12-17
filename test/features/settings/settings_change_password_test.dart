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
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/presentation/pages/change_password_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

class _MockBox extends Mock implements Box<String> {}

void main() {
  late _MockAuthService authService;
  late _MockSupabaseClient supabaseClient;
  late _MockGoTrueClient goTrueClient;
  late _MockUser user;
  late _MockSession session;
  late _MockBox box;

  setUp(() {
    authService = _MockAuthService();
    supabaseClient = _MockSupabaseClient();
    goTrueClient = _MockGoTrueClient();
    user = _MockUser();
    session = _MockSession();
    box = _MockBox();

    when(() => box.get(any())).thenReturn(null);
    when(() => box.put(any(), any())).thenAnswer((_) async {});

    when(() => user.id).thenReturn('user-1');
    when(() => user.email).thenReturn('trainer@gymgenie.test');
    when(() => user.isAnonymous).thenReturn(false);
    when(() => user.appMetadata).thenReturn(const {});
    when(() => user.userMetadata).thenReturn(const {});
    when(() => session.user).thenReturn(user);

    when(() => supabaseClient.auth).thenReturn(goTrueClient);
    when(() => goTrueClient.currentUser).thenReturn(user);

    when(() => authService.currentUser).thenReturn(user);
    when(() => authService.currentSession).thenReturn(session);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => const Stream.empty());
  });

  Widget buildSettings({Locale locale = const Locale('en')}) {
    return ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(authService),
        supabaseClientProvider.overrideWithValue(supabaseClient),
        appPreferencesProvider.overrideWith(
          (_) => AppPreferencesController(box, supabaseClient),
        ),
        currentProfileProvider.overrideWith(
          (_) async => const {
            'id': 'user-1',
            'role': 'trainer',
            'full_name': 'Omar Hassan',
            'email': 'trainer@gymgenie.test',
            'phone': '+201000000000',
            'is_active': true,
          },
        ),
      ],
      child: MaterialApp(
        key: ValueKey('settings-${locale.languageCode}'),
        locale: locale,
        theme: AppTheme.lightThemeFor(locale),
        darkTheme: AppTheme.darkThemeFor(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        routes: {
          AppRoutes.changePassword: (_) => const ChangePasswordPage(),
        },
        home: const SettingsPage(),
      ),
    );
  }

  Future<void> openChangePassword(WidgetTester tester) async {
    final tile = find.byKey(const ValueKey('settings-change-password-tile'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  Future<void> fillAndSubmit(
    WidgetTester tester, {
    required String current,
    required String next,
    required String confirm,
    String submitLabel = 'Update Password',
  }) async {
    final fields = find.byType(TextFormField);
    await tester.ensureVisible(fields.at(0));
    await tester.enterText(fields.at(0), current);
    await tester.ensureVisible(fields.at(1));
    await tester.enterText(fields.at(1), next);
    await tester.ensureVisible(fields.at(2));
    await tester.enterText(fields.at(2), confirm);
    final submitButton =
        find.byKey(const ValueKey('change-password-submit-button'));
    expect(find.text(submitLabel), findsOneWidget);
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
  }

  group('SettingsPage Change Password', () {
    testWidgets('enforces 8-character minimum in English and Arabic',
        (tester) async {
      // English
      await tester.pumpWidget(buildSettings(locale: const Locale('en')));
      await tester.pumpAndSettle();
      await openChangePassword(tester);

      await fillAndSubmit(
        tester,
        current: 'OldPassword1!',
        next: '1234567',
        confirm: '1234567',
      );
      expect(
        find.text('Password must be at least 8 characters.'),
        findsOneWidget,
      );

      // Arabic
      await tester.pumpWidget(buildSettings(locale: const Locale('ar')));
      await tester.pumpAndSettle();
      await openChangePassword(tester);

      await fillAndSubmit(
        tester,
        current: 'OldPassword1!',
        next: '1234567',
        confirm: '1234567',
        submitLabel: 'تحديث كلمة المرور',
      );
      expect(
        find.text('يجب ألا تقل كلمة المرور عن ٨ أحرف.'),
        findsOneWidget,
      );
      verifyNever(
        () => authService.changePassword(
          currentPassword: any(named: 'currentPassword'),
          newPassword: any(named: 'newPassword'),
        ),
      );
    });

    testWidgets('shows localized snackbar for same password and mismatch',
        (tester) async {
      await tester.pumpWidget(buildSettings(locale: const Locale('ar')));
      await tester.pumpAndSettle();
      await openChangePassword(tester);

      await fillAndSubmit(
        tester,
        current: 'SamePass123!',
        next: 'SamePass123!',
        confirm: 'SamePass123!',
        submitLabel: 'تحديث كلمة المرور',
      );
      expect(
        find.text('يجب أن تختلف كلمة المرور الجديدة عن الحالية.'),
        findsOneWidget,
      );

      await fillAndSubmit(
        tester,
        current: 'OldPassword1!',
        next: 'NewPassword2!',
        confirm: 'DifferentPass3!',
        submitLabel: 'تحديث كلمة المرور',
      );
      expect(
        find.text('كلمتا المرور غير متطابقتين.'),
        findsOneWidget,
      );
    });

    final localizedCases = <({
      String name,
      app.AppException exception,
      String expectedEn,
      String expectedAr,
    })>[
      (
        name: 'wrong current password',
        exception: const app.AuthException(
          message: 'The current password you entered is incorrect.',
        ),
        expectedEn: 'The current password you entered is incorrect.',
        expectedAr: 'كلمة المرور الحالية التي أدخلتها غير صحيحة.',
      ),
      (
        name: 'same password from server',
        exception: const app.ValidationException(
          message: 'New password cannot be the same as your current password.',
        ),
        expectedEn:
            'New password cannot be the same as your current password.',
        expectedAr: 'يجب أن تختلف كلمة المرور الجديدة عن الحالية.',
      ),
      (
        name: 'weak password',
        exception: const app.ValidationException(
          message:
              'Password is too weak. Use at least 8 characters with a mix of letters and numbers.',
        ),
        expectedEn:
            'Password is too weak. Use at least 8 characters with a mix of letters and numbers.',
        expectedAr:
            'كلمة المرور ضعيفة جدًا. استخدم ٨ أحرف على الأقل مع مزيج من الحروف والأرقام.',
      ),
      (
        name: 'leaked password',
        exception: const app.ValidationException(
          message:
              'This password has appeared in a known data breach. Please choose a different password.',
        ),
        expectedEn:
            'This password has appeared in a known data breach. Please choose a different password.',
        expectedAr:
            'ظهرت كلمة المرور هذه في تسريب بيانات معروف. يرجى اختيار كلمة مرور أخرى.',
      ),
      (
        name: 'reauthentication needed',
        exception: const app.AuthException(
          message:
              'For your security, please sign out and sign in again before changing your password.',
        ),
        expectedEn:
            'For your security, please sign out and sign in again before changing your password.',
        expectedAr:
            'لحماية حسابك، يرجى تسجيل الخروج ثم تسجيل الدخول مرة أخرى قبل تغيير كلمة المرور.',
      ),
      (
        name: 'network error',
        exception: const app.NetworkException(
          message:
              'Connection error. Check your internet connection and try again.',
        ),
        expectedEn:
            'Connection error. Check your internet connection and try again.',
        expectedAr:
            'تعذر الاتصال بالإنترنت. تحقق من اتصالك وحاول مرة أخرى.',
      ),
      (
        name: 'rate limited',
        exception: const app.AuthException(
          message: 'Too many attempts. Please wait a moment and try again.',
        ),
        expectedEn: 'Too many attempts. Please wait a moment and try again.',
        expectedAr:
            'محاولات كثيرة جدًا. يرجى الانتظار قليلًا ثم المحاولة مرة أخرى.',
      ),
    ];

    for (final testCase in localizedCases) {
      testWidgets(
        'renders specific EN & AR error snackbar for ${testCase.name}',
        (tester) async {
          when(
            () => authService.changePassword(
              currentPassword: any(named: 'currentPassword'),
              newPassword: any(named: 'newPassword'),
            ),
          ).thenAnswer((_) async => ApiFailure(testCase.exception));

          await tester.pumpWidget(buildSettings(locale: const Locale('en')));
          await tester.pumpAndSettle();
          await openChangePassword(tester);
          await fillAndSubmit(
            tester,
            current: 'OldPassword1!',
            next: 'NewPassword2!',
            confirm: 'NewPassword2!',
          );
          expect(find.text(testCase.expectedEn), findsOneWidget);

          await tester.pumpWidget(buildSettings(locale: const Locale('ar')));
          await tester.pumpAndSettle();
          await openChangePassword(tester);
          await fillAndSubmit(
            tester,
            current: 'OldPassword1!',
            next: 'NewPassword2!',
            confirm: 'NewPassword2!',
            submitLabel: 'تحديث كلمة المرور',
          );
          expect(find.text(testCase.expectedAr), findsOneWidget);
        },
      );
    }

    testWidgets(
      'prevents double submit while in flight and clears inputs on success',
      (tester) async {
        final completer = Completer<ApiResponse<void>>();
        when(
          () => authService.changePassword(
            currentPassword: 'OldPassword1!',
            newPassword: 'NewPassword2!',
          ),
        ).thenAnswer((_) => completer.future);

        await tester.pumpWidget(buildSettings(locale: const Locale('en')));
        await tester.pumpAndSettle();
        await openChangePassword(tester);

        final fields = find.byType(TextFormField);
        await tester.ensureVisible(fields.at(0));
        await tester.enterText(fields.at(0), 'OldPassword1!');
        await tester.ensureVisible(fields.at(1));
        await tester.enterText(fields.at(1), 'NewPassword2!');
        await tester.ensureVisible(fields.at(2));
        await tester.enterText(fields.at(2), 'NewPassword2!');

        final submitButton =
            find.byKey(const ValueKey('change-password-submit-button'));
        await tester.ensureVisible(submitButton);
        await tester.tap(submitButton);
        await tester.pump();

        // Triggering keyboard submit while in flight must not submit twice.
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();

        verify(
          () => authService.changePassword(
            currentPassword: 'OldPassword1!',
            newPassword: 'NewPassword2!',
          ),
        ).called(1);

        completer.complete(const ApiSuccess(null));
        await tester.pumpAndSettle();

        expect(find.text('Password updated successfully.'), findsOneWidget);
        expect(find.text('OldPassword1!'), findsNothing);
        expect(find.text('NewPassword2!'), findsNothing);
      },
    );
  });
}
