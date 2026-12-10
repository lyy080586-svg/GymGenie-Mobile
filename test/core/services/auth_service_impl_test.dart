import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/services/auth_service.dart';

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _MockFunctionsClient extends Mock implements sb.FunctionsClient {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

void main() {
  setUpAll(() {
    registerFallbackValue(sb.UserAttributes());
    registerFallbackValue(sb.SignOutScope.local);
  });

  group('AuthServiceImpl.changePassword isolated client lifecycle', () {
    late _MockGoTrueClient primaryAuth;
    late _MockGoTrueClient isolatedAuth;
    late _MockFunctionsClient functions;
    late _MockUser user;
    late _MockSession session;

    setUp(() {
      primaryAuth = _MockGoTrueClient();
      isolatedAuth = _MockGoTrueClient();
      functions = _MockFunctionsClient();
      user = _MockUser();
      session = _MockSession();

      when(() => user.id).thenReturn('user-1');
      when(() => user.email).thenReturn('member@gymgenie.test');
      when(() => user.appMetadata).thenReturn(const {});
      when(() => user.userMetadata).thenReturn(const {});

      when(() => primaryAuth.currentUser).thenReturn(user);
      when(() => primaryAuth.currentSession).thenReturn(session);
      when(() => primaryAuth.updateUser(any())).thenAnswer(
        (_) async => sb.UserResponse.fromJson({'id': 'user-1'}),
      );
      when(() => primaryAuth.refreshSession()).thenAnswer(
        (_) async => sb.AuthResponse(session: session, user: user),
      );
      when(() => isolatedAuth.signOut(scope: any(named: 'scope')))
          .thenAnswer((_) async {});
      when(() => isolatedAuth.dispose()).thenReturn(null);
    });

    test('signs out (local scope) and disposes isolated client on success',
        () async {
      final isolatedSession = _MockSession();
      when(() => isolatedAuth.currentSession).thenReturn(isolatedSession);
      when(
        () => isolatedAuth.signInWithPassword(
          email: 'member@gymgenie.test',
          password: 'OldPassword1!',
        ),
      ).thenAnswer(
        (_) async => sb.AuthResponse(session: isolatedSession, user: user),
      );

      final service = AuthServiceImpl(
        primaryAuth,
        functions,
        () => isolatedAuth,
      );

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiSuccess<void>>());
      verify(() => isolatedAuth.signOut(scope: sb.SignOutScope.local))
          .called(1);
      verify(() => isolatedAuth.dispose()).called(1);
      verify(() => primaryAuth.updateUser(any())).called(1);
    });

    test('disposes isolated client and returns incorrect-password error on 400',
        () async {
      when(() => isolatedAuth.currentSession).thenReturn(null);
      when(
        () => isolatedAuth.signInWithPassword(
          email: 'member@gymgenie.test',
          password: 'WrongPassword!',
        ),
      ).thenThrow(
        const sb.AuthException(
          'Invalid login credentials',
          statusCode: '400',
        ),
      );

      final service = AuthServiceImpl(
        primaryAuth,
        functions,
        () => isolatedAuth,
      );

      final result = await service.changePassword(
        currentPassword: 'WrongPassword!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.AuthException>());
      expect(
        failure.exception.message,
        'The current password you entered is incorrect.',
      );
      verify(() => isolatedAuth.dispose()).called(1);
      verifyNever(() => primaryAuth.updateUser(any()));
    });

    test('disposes isolated client and surfaces network errors cleanly',
        () async {
      when(() => isolatedAuth.currentSession).thenReturn(null);
      when(
        () => isolatedAuth.signInWithPassword(
          email: 'member@gymgenie.test',
          password: 'OldPassword1!',
        ),
      ).thenThrow(const SocketException('Failed host lookup'));

      final service = AuthServiceImpl(
        primaryAuth,
        functions,
        () => isolatedAuth,
      );

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.NetworkException>());
      verify(() => isolatedAuth.dispose()).called(1);
      verifyNever(() => primaryAuth.updateUser(any()));
    });
  });

  group('AuthServiceImpl.updatePassword mandatory flow', () {
    late _MockGoTrueClient primaryAuth;
    late _MockFunctionsClient functions;
    late _MockUser lockedUser;
    late _MockUser unlockedUser;
    late _MockSession session;

    setUp(() {
      primaryAuth = _MockGoTrueClient();
      functions = _MockFunctionsClient();
      lockedUser = _MockUser();
      unlockedUser = _MockUser();
      session = _MockSession();

      when(() => lockedUser.id).thenReturn('user-1');
      when(() => lockedUser.appMetadata)
          .thenReturn(const {'must_change_password': true});
      when(() => lockedUser.userMetadata)
          .thenReturn(const {'must_change_password': true});

      when(() => unlockedUser.id).thenReturn('user-1');
      when(() => unlockedUser.appMetadata)
          .thenReturn(const {'must_change_password': false});
      when(() => unlockedUser.userMetadata)
          .thenReturn(const {'must_change_password': false});

      when(() => session.user).thenReturn(unlockedUser);
      when(() => primaryAuth.currentUser).thenReturn(lockedUser);
      when(() => primaryAuth.currentSession).thenReturn(session);
      when(() => primaryAuth.onAuthStateChange)
          .thenAnswer((_) => const Stream.empty());
    });

    test(
      'clears mandatory flag via Edge Function, refreshes session, and syncs AuthNotifier',
      () async {
        when(
          () => functions.invoke(
            'complete-mandatory-password-change',
            body: {'new_password': 'BrandNewPassword1!'},
          ),
        ).thenAnswer(
          (_) async => sb.FunctionResponse(
            status: 200,
            data: {'success': true, 'must_change_password': false},
          ),
        );
        when(() => primaryAuth.refreshSession()).thenAnswer((_) async {
          when(() => primaryAuth.currentUser).thenReturn(unlockedUser);
          return sb.AuthResponse(session: session, user: unlockedUser);
        });

        final service = AuthServiceImpl(primaryAuth, functions);
        final notifier = AuthNotifier(service);
        expect(notifier.state.mustChangePassword, isTrue);

        final result = await notifier.updatePassword(
          newPassword: 'BrandNewPassword1!',
        );

        expect(result, isA<ApiSuccess<void>>());
        expect(notifier.state.mustChangePassword, isFalse);
        verify(() => primaryAuth.refreshSession()).called(1);
        notifier.dispose();
      },
    );

    test('fails closed when FunctionsClient is unavailable for mandatory reset',
        () async {
      final service = AuthServiceImpl(primaryAuth);

      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      verifyNever(() => primaryAuth.updateUser(any()));
    });

    test('fails closed when refreshed user still has must_change_password true',
        () async {
      when(
        () => functions.invoke(
          'complete-mandatory-password-change',
          body: {'new_password': 'BrandNewPassword1!'},
        ),
      ).thenAnswer(
        (_) async => sb.FunctionResponse(status: 200, data: {'success': true}),
      );
      when(() => primaryAuth.refreshSession()).thenAnswer(
        (_) async => sb.AuthResponse(session: session, user: lockedUser),
      );

      final service = AuthServiceImpl(primaryAuth, functions);
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
    });

    test('falls back to admin-reset-password on 404 FunctionException',
        () async {
      when(
        () => functions.invoke(
          'complete-mandatory-password-change',
          body: {'new_password': 'BrandNewPassword1!'},
        ),
      ).thenThrow(const sb.FunctionException(status: 404));
      when(
        () => functions.invoke(
          'admin-reset-password',
          body: {
            'action': 'complete_mandatory_password_change',
            'new_password': 'BrandNewPassword1!',
          },
        ),
      ).thenAnswer(
        (_) async => sb.FunctionResponse(status: 200, data: {'success': true}),
      );
      when(() => primaryAuth.refreshSession()).thenAnswer(
        (_) async => sb.AuthResponse(session: session, user: unlockedUser),
      );

      final service = AuthServiceImpl(primaryAuth, functions);
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiSuccess<void>>());
      verify(
        () => functions.invoke(
          'admin-reset-password',
          body: {
            'action': 'complete_mandatory_password_change',
            'new_password': 'BrandNewPassword1!',
          },
        ),
      ).called(1);
    });

    test('does not fall back on 400 validation FunctionException', () async {
      when(
        () => functions.invoke(
          'complete-mandatory-password-change',
          body: {'new_password': 'BrandNewPassword1!'},
        ),
      ).thenThrow(
        const sb.FunctionException(
          status: 400,
          details: {'error': 'Password does not meet requirements'},
        ),
      );

      final service = AuthServiceImpl(primaryAuth, functions);
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      expect(
        (result as ApiFailure<void>).exception.message,
        'Password does not meet requirements',
      );
      verifyNever(
        () => functions.invoke(
          'admin-reset-password',
          body: any(named: 'body'),
        ),
      );
    });
  });
}
