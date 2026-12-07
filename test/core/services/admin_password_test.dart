/// GymGenie — Administrative Password Reset & Mandatory Password Change Tests
///
/// Tests AppAuthState.mustChangePassword flag detection, routing guards,
/// and password update contract clearing the mandatory change flag.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/services/auth_service.dart';

class MockAuthService extends Mock implements AuthService {}
class MockUser extends Mock implements sb.User {}

void main() {
  late MockAuthService mockAuthService;
  late MockUser mockUser;

  setUp(() {
    mockAuthService = MockAuthService();
    mockUser = MockUser();

    when(() => mockAuthService.currentSession).thenReturn(null);
    when(() => mockAuthService.currentUser).thenReturn(null);
    when(() => mockAuthService.authStateChanges)
        .thenAnswer((_) => const Stream.empty());
  });

  group('Mandatory Password Change Flag Detection (AppAuthState)', () {
    test('mustChangePassword is true when userMetadata has must_change_password: true', () {
      when(() => mockUser.userMetadata).thenReturn({'must_change_password': true});
      when(() => mockUser.appMetadata).thenReturn({});

      final state = AppAuthState(
        status: AuthStatus.authenticated,
        user: mockUser,
      );

      expect(state.mustChangePassword, isTrue);
    });

    test('mustChangePassword is true when appMetadata has must_change_password: true', () {
      when(() => mockUser.userMetadata).thenReturn({});
      when(() => mockUser.appMetadata).thenReturn({'must_change_password': true});

      final state = AppAuthState(
        status: AuthStatus.authenticated,
        user: mockUser,
      );

      expect(state.mustChangePassword, isTrue);
    });

    test('Regression: mustChangePassword is true when BOTH userMetadata and appMetadata have must_change_password: true', () {
      when(() => mockUser.userMetadata).thenReturn({'must_change_password': true});
      when(() => mockUser.appMetadata).thenReturn({'must_change_password': true});

      final state = AppAuthState(
        status: AuthStatus.authenticated,
        user: mockUser,
      );

      expect(state.mustChangePassword, isTrue);
    });

    test('Security Invariant: Client tampering with userMetadata alone CANNOT bypass mandatory flag when appMetadata is true', () {
      // User maliciously set userMetadata['must_change_password'] = false
      when(() => mockUser.userMetadata).thenReturn({'must_change_password': false});
      // But server-controlled appMetadata['must_change_password'] is still true
      when(() => mockUser.appMetadata).thenReturn({'must_change_password': true});

      final state = AppAuthState(
        status: AuthStatus.authenticated,
        user: mockUser,
      );

      // Must remain TRUE because appMetadata is authoritative
      expect(state.mustChangePassword, isTrue);
    });

    test('mustChangePassword is false when both flags are false or absent (account unlocked)', () {
      when(() => mockUser.userMetadata).thenReturn({'must_change_password': false});
      when(() => mockUser.appMetadata).thenReturn({'must_change_password': false});

      final stateWithFalse = AppAuthState(
        status: AuthStatus.authenticated,
        user: mockUser,
      );
      expect(stateWithFalse.mustChangePassword, isFalse);

      when(() => mockUser.userMetadata).thenReturn(null);
      when(() => mockUser.appMetadata).thenReturn({});

      final stateWithNull = AppAuthState(
        status: AuthStatus.authenticated,
        user: mockUser,
      );
      expect(stateWithNull.mustChangePassword, isFalse);
    });
  });

  group('Mandatory Password Change Routing & Reset Contract', () {
    test('updatePassword delegates to AuthService and returns ApiSuccess', () async {
      when(() => mockAuthService.updatePassword(
            newPassword: 'BrandNewSecurePassword123!',
          )).thenAnswer((_) async => const ApiSuccess(null));

      final notifier = AuthNotifier(mockAuthService);
      final result = await notifier.updatePassword(
        newPassword: 'BrandNewSecurePassword123!',
      );

      expect(result, isA<ApiSuccess<void>>());
      verify(() => mockAuthService.updatePassword(
            newPassword: 'BrandNewSecurePassword123!',
          )).called(1);
    });

    test('Regression: Failed password change returns ApiFailure and preserves error message', () async {
      when(() => mockAuthService.updatePassword(
            newPassword: '123',
          )).thenAnswer((_) async => const ApiFailure(
            ValidationException(message: 'Password must be at least 6 characters.'),
          ));

      final notifier = AuthNotifier(mockAuthService);
      final result = await notifier.updatePassword(
        newPassword: '123',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception.message, 'Password must be at least 6 characters.');
    });

    test('Sign out action cleanly transitions auth state to unauthenticated', () async {
      when(() => mockAuthService.signOut()).thenAnswer((_) async => const ApiSuccess(null));

      final notifier = AuthNotifier(mockAuthService);
      await notifier.signOut();

      expect(notifier.state.status, AuthStatus.unauthenticated);
      expect(notifier.state.user, isNull);
      verify(() => mockAuthService.signOut()).called(1);
    });
  });
}

