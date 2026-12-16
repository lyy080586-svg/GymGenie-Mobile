import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

class _TrackingMockClient extends MockClient {
  _TrackingMockClient(super.fn);

  bool closed = false;

  @override
  void close() {
    closed = true;
    super.close();
  }
}

void main() {
  const testBaseUrl = 'https://project-ref.supabase.co';
  const testAnonKey = 'test-anon-key';

  setUpAll(() {
    registerFallbackValue(sb.UserAttributes());
    registerFallbackValue(sb.SignOutScope.local);
  });

  group('AuthServiceImpl.changePassword stateless verification & error mapping',
      () {
    late _MockGoTrueClient primaryAuth;
    late _MockFunctionsClient functions;
    late _MockUser user;
    late _MockSession session;

    setUp(() {
      primaryAuth = _MockGoTrueClient();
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
    });

    AuthServiceImpl buildService(http.Client Function() clientFactory) {
      return AuthServiceImpl(
        primaryAuth,
        functions,
        clientFactory,
        testBaseUrl,
        testAnonKey,
      );
    }

    _TrackingMockClient successVerifyClient({
      List<http.Request>? recordedRequests,
    }) {
      return _TrackingMockClient((request) async {
        recordedRequests?.add(request);
        if (request.url.path.endsWith('/auth/v1/token')) {
          return http.Response(
            jsonEncode({
              'access_token': 'temp-verify-token',
              'user': {'id': 'user-1', 'email': 'member@gymgenie.test'},
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/auth/v1/logout')) {
          return http.Response('', 204);
        }
        return http.Response('Unexpected path', 404);
      });
    }

    test(
      'verifies over stateless HTTP, revokes temporary token, closes client, and never signs out primary session',
      () async {
        final requests = <http.Request>[];
        final client = successVerifyClient(recordedRequests: requests);
        final service = buildService(() => client);

        final result = await service.changePassword(
          currentPassword: 'OldPassword1!',
          newPassword: 'NewPassword2!',
        );

        expect(result, isA<ApiSuccess<void>>());
        expect(client.closed, isTrue);
        expect(requests, hasLength(2));

        expect(
          requests[0].url.toString(),
          '$testBaseUrl/auth/v1/token?grant_type=password',
        );
        expect(requests[0].headers['apikey'], testAnonKey);
        expect(
          jsonDecode(requests[0].body),
          {
            'email': 'member@gymgenie.test',
            'password': 'OldPassword1!',
          },
        );

        expect(
          requests[1].url.toString(),
          '$testBaseUrl/auth/v1/logout?scope=local',
        );
        expect(requests[1].headers['Authorization'], 'Bearer temp-verify-token');

        verify(() => primaryAuth.updateUser(any())).called(1);
        verify(() => primaryAuth.refreshSession()).called(1);
        verifyNever(() => primaryAuth.signOut(scope: any(named: 'scope')));
      },
    );

    test('rejects passwords shorter than 8 characters before network calls',
        () async {
      var httpCalled = false;
      final service = buildService(() {
        httpCalled = true;
        return successVerifyClient();
      });

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: '1234567',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ValidationException>());
      expect(
        failure.exception.message,
        'Password must be at least 8 characters.',
      );
      expect(httpCalled, isFalse);
      verifyNever(() => primaryAuth.updateUser(any()));
    });

    test('rejects identical current and new password before network calls',
        () async {
      var httpCalled = false;
      final service = buildService(() {
        httpCalled = true;
        return successVerifyClient();
      });

      final result = await service.changePassword(
        currentPassword: 'SamePassword1!',
        newPassword: 'SamePassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ValidationException>());
      expect(
        failure.exception.message,
        'New password cannot be the same as your current password.',
      );
      expect(httpCalled, isFalse);
    });

    test(
      'maps invalid_credentials verification failure to wrong current password and closes client',
      () async {
        final client = _TrackingMockClient(
          (_) async => http.Response(
            jsonEncode({
              'code': 'invalid_credentials',
              'msg': 'Invalid login credentials',
            }),
            400,
          ),
        );
        final service = buildService(() => client);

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
        expect(client.closed, isTrue);
        verifyNever(() => primaryAuth.updateUser(any()));
      },
    );

    test(
      'does not mislabel non-credential 400 errors as wrong current password',
      () async {
        final client = _TrackingMockClient(
          (_) async => http.Response(
            jsonEncode({
              'code': 'email_not_confirmed',
              'msg': 'Email not confirmed',
            }),
            400,
          ),
        );
        final service = buildService(() => client);

        final result = await service.changePassword(
          currentPassword: 'OldPassword1!',
          newPassword: 'NewPassword2!',
        );

        expect(result, isA<ApiFailure<void>>());
        final failure = result as ApiFailure<void>;
        expect(failure.exception.message, 'Email not confirmed');
        expect(
          failure.exception.message,
          isNot('The current password you entered is incorrect.'),
        );
        expect(client.closed, isTrue);
      },
    );

    test('maps SocketException during verification to NetworkException',
        () async {
      final client = _TrackingMockClient(
        (_) async => throw const SocketException('Failed host lookup'),
      );
      final service = buildService(() => client);

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.NetworkException>());
      expect(
        failure.exception.message,
        'Connection error. Check your internet connection and try again.',
      );
      expect(client.closed, isTrue);
      verifyNever(() => primaryAuth.updateUser(any()));
    });

    test('maps Web http.ClientException during verification to NetworkException',
        () async {
      final client = _TrackingMockClient(
        (_) async => throw http.ClientException('Failed to fetch'),
      );
      final service = buildService(() => client);

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.NetworkException>());
      expect(client.closed, isTrue);
    });

    test('maps server 500 during verification to ServerException', () async {
      final client = _TrackingMockClient(
        (_) async => http.Response('Internal Server Error', 500),
      );
      final service = buildService(() => client);

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ServerException>());
      expect(
        failure.exception.message,
        'A server error occurred. Please try again later.',
      );
      expect(client.closed, isTrue);
    });

    test('maps same_password from updateUser to specific ValidationException',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthApiException(
          'New password should be different from the old password.',
          statusCode: '422',
          code: 'same_password',
        ),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ValidationException>());
      expect(
        failure.exception.message,
        'New password cannot be the same as your current password.',
      );
    });

    test('maps weak_password from updateUser to specific weak-password message',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthWeakPasswordException(
          message: 'Password should contain at least one character of each.',
          statusCode: '422',
          reasons: const ['characters'],
        ),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'alllowercase',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ValidationException>());
      expect(
        failure.exception.message,
        'Password is too weak. Use at least 8 characters with a mix of letters and numbers.',
      );
    });

    test('maps pwned weak_password from updateUser to breached-password message',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthWeakPasswordException(
          message: 'Password is known to be weak and easy to guess.',
          statusCode: '422',
          reasons: const ['pwned'],
        ),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'Password1234!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ValidationException>());
      expect(
        failure.exception.message,
        'This password has appeared in a known data breach. Please choose a different password.',
      );
    });

    test('maps reauthentication_needed from updateUser to reauth message',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthApiException(
          'Password update requires reauthentication',
          statusCode: '422',
          code: 'reauthentication_needed',
        ),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.AuthException>());
      expect(
        failure.exception.message,
        'For your security, please sign out and sign in again before changing your password.',
      );
    });

    test('maps over_request_rate_limit from updateUser to rate-limit message',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthApiException(
          'For security purposes, you can only request this after 60 seconds.',
          statusCode: '429',
          code: 'over_request_rate_limit',
        ),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.AuthException>());
      expect(
        failure.exception.message,
        'Too many attempts. Please wait a moment and try again.',
      );
    });

    test('maps AuthSessionMissingException to SessionExpiredException',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthSessionMissingException(),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.SessionExpiredException>());
      expect(
        failure.exception.message,
        'Your session has expired. Please sign in again.',
      );
    });

    test('maps AuthRetryableFetchException without statusCode to NetworkException',
        () async {
      when(() => primaryAuth.updateUser(any())).thenThrow(
        sb.AuthRetryableFetchException(message: 'Failed to fetch'),
      );
      final service = buildService(() => successVerifyClient());

      final result = await service.changePassword(
        currentPassword: 'OldPassword1!',
        newPassword: 'NewPassword2!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.NetworkException>());
    });

    test(
      'routes changePassword through mandatory edge function when must_change_password is true',
      () async {
        final unlockedUser = _MockUser();
        when(() => unlockedUser.id).thenReturn('user-1');
        when(() => unlockedUser.appMetadata)
            .thenReturn(const {'must_change_password': false});
        when(() => unlockedUser.userMetadata)
            .thenReturn(const {'must_change_password': false});

        when(() => user.appMetadata)
            .thenReturn(const {'must_change_password': true});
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

        final service = buildService(() => successVerifyClient());

        final result = await service.changePassword(
          currentPassword: 'OldPassword1!',
          newPassword: 'BrandNewPassword1!',
        );

        expect(result, isA<ApiSuccess<void>>());
        verifyNever(() => primaryAuth.updateUser(any()));
        verify(() => primaryAuth.refreshSession()).called(1);
      },
    );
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

    test('rejects passwords shorter than 8 characters', () async {
      final service = AuthServiceImpl(primaryAuth, functions);

      final result = await service.updatePassword(newPassword: '1234567');

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception, isA<app.ValidationException>());
      expect(
        failure.exception.message,
        'Password must be at least 8 characters.',
      );
      verifyNever(() => primaryAuth.updateUser(any()));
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

    test(
      'catches refreshSession failure during mandatory reset and returns PasswordFlagClearException',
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
        when(() => primaryAuth.refreshSession()).thenThrow(
          sb.AuthRetryableFetchException(message: 'Failed to fetch'),
        );

        final service = AuthServiceImpl(primaryAuth, functions);
        final result = await service.updatePassword(
          newPassword: 'BrandNewPassword1!',
        );

        expect(result, isA<ApiFailure<void>>());
        final failure = result as ApiFailure<void>;
        expect(failure.exception, isA<app.PasswordFlagClearException>());
        expect(failure.exception.originalError, isA<app.NetworkException>());
      },
    );

    test(
      'auto-recovers via signInWithPassword when GoTrue revokes refresh token after password update',
      () async {
        var clearFlagCalls = 0;
        when(() => lockedUser.email).thenReturn('trainee@gymgenie.test');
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
        when(() => primaryAuth.refreshSession()).thenThrow(
          sb.AuthApiException(
            'Invalid Refresh Token: Refresh Token Not Found',
            statusCode: '400',
            code: 'refresh_token_not_found',
          ),
        );
        when(
          () => primaryAuth.signInWithPassword(
            email: 'trainee@gymgenie.test',
            password: 'BrandNewPassword1!',
          ),
        ).thenAnswer((_) async {
          when(() => primaryAuth.currentUser).thenReturn(unlockedUser);
          return sb.AuthResponse(session: session, user: unlockedUser);
        });

        final service = AuthServiceImpl(
          primaryAuth,
          functions,
          null,
          null,
          null,
          AuthServiceImpl.defaultRequestTimeout,
          () async {
            clearFlagCalls++;
          },
        );

        final result = await service.updatePassword(
          newPassword: 'BrandNewPassword1!',
        );

        expect(result, isA<ApiSuccess<void>>());
        expect(clearFlagCalls, 1);
        verify(
          () => primaryAuth.signInWithPassword(
            email: 'trainee@gymgenie.test',
            password: 'BrandNewPassword1!',
          ),
        ).called(1);
      },
    );

    test(
      'separates profile flag RPC failure from password save and allows retrying only Step 2',
      () async {
        var shouldFailFlag = true;
        when(() => lockedUser.email).thenReturn('trainee@gymgenie.test');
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

        final service = AuthServiceImpl(
          primaryAuth,
          functions,
          null,
          null,
          null,
          AuthServiceImpl.defaultRequestTimeout,
          () async {
            if (shouldFailFlag) {
              throw const sb.PostgrestException(
                message: 'permission denied for table profiles',
                code: '42501',
              );
            }
          },
        );

        final first = await service.updatePassword(
          newPassword: 'BrandNewPassword1!',
        );
        expect(first, isA<ApiFailure<void>>());
        final firstException = (first as ApiFailure<void>).exception;
        expect(firstException, isA<app.PasswordFlagClearException>());
        expect(
          (firstException as app.PasswordFlagClearException).errorCode,
          '42501',
        );

        // Retry ONLY Step 2 — must NOT call complete-mandatory-password-change again.
        shouldFailFlag = false;
        final retry = await service.completeMandatoryFlagClear(
          email: 'trainee@gymgenie.test',
          newPassword: 'BrandNewPassword1!',
        );
        expect(retry, isA<ApiSuccess<void>>());
        verify(
          () => functions.invoke(
            'complete-mandatory-password-change',
            body: {'new_password': 'BrandNewPassword1!'},
          ),
        ).called(1);
      },
    );

    test(
      'ignores missing clear_my_must_change_password RPC (PGRST202) when GoTrue JWT is cleared',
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

        final service = AuthServiceImpl(
          primaryAuth,
          functions,
          null,
          null,
          null,
          AuthServiceImpl.defaultRequestTimeout,
          () async {
            throw const sb.PostgrestException(
              message:
                  'Could not find the function public.clear_my_must_change_password',
              code: 'PGRST202',
            );
          },
        );

        final result = await service.updatePassword(
          newPassword: 'BrandNewPassword1!',
        );
        expect(result, isA<ApiSuccess<void>>());
      },
    );

    test('returns TimeoutException when mandatory edge function hangs',
        () async {
      when(
        () => functions.invoke(
          'complete-mandatory-password-change',
          body: {'new_password': 'BrandNewPassword1!'},
        ),
      ).thenAnswer(
        (_) => Future<sb.FunctionResponse>.delayed(
          const Duration(seconds: 5),
          () => sb.FunctionResponse(status: 200, data: {'success': true}),
        ),
      );

      final service = AuthServiceImpl(
        primaryAuth,
        functions,
        null,
        null,
        null,
        const Duration(milliseconds: 30),
      );
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      expect(
        (result as ApiFailure<void>).exception,
        isA<app.TimeoutException>(),
      );
    });

    test('returns SessionExpiredException when session is expired before update',
        () async {
      when(() => session.expiresAt).thenReturn(
        DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60,
      );

      final service = AuthServiceImpl(primaryAuth, functions);
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      expect(
        (result as ApiFailure<void>).exception,
        isA<app.SessionExpiredException>(),
      );
      verifyNever(() => functions.invoke(any(), body: any(named: 'body')));
    });

    test('maps 401 from mandatory edge function to SessionExpiredException',
        () async {
      when(
        () => functions.invoke(
          'complete-mandatory-password-change',
          body: {'new_password': 'BrandNewPassword1!'},
        ),
      ).thenThrow(
        const sb.FunctionException(
          status: 401,
          details: {'error': 'Invalid JWT'},
        ),
      );

      final service = AuthServiceImpl(primaryAuth, functions);
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      expect(
        (result as ApiFailure<void>).exception,
        isA<app.SessionExpiredException>(),
      );
    });

    test('maps SocketException from mandatory edge function to NetworkException',
        () async {
      when(
        () => functions.invoke(
          'complete-mandatory-password-change',
          body: {'new_password': 'BrandNewPassword1!'},
        ),
      ).thenThrow(const SocketException('No internet'));

      final service = AuthServiceImpl(primaryAuth, functions);
      final result = await service.updatePassword(
        newPassword: 'BrandNewPassword1!',
      );

      expect(result, isA<ApiFailure<void>>());
      expect(
        (result as ApiFailure<void>).exception,
        isA<app.NetworkException>(),
      );
    });
  });
}
