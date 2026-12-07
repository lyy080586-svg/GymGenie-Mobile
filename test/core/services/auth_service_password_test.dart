/// GymGenie — Auth Service & Notifier Password Tests
///
/// Tests password validation, change password, reset password, and update password contracts.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/services/auth_service.dart';

class MockAuthService extends Mock implements AuthService {}

void main() {
  late MockAuthService mockAuthService;
  late AuthNotifier authNotifier;

  setUp(() {
    mockAuthService = MockAuthService();
    when(() => mockAuthService.currentSession).thenReturn(null);
    when(() => mockAuthService.currentUser).thenReturn(null);
    when(() => mockAuthService.authStateChanges)
        .thenAnswer((_) => const Stream.empty());

    authNotifier = AuthNotifier(mockAuthService);
  });

  group('Change Password Contracts', () {
    test('changePassword delegates to authService and returns ApiSuccess',
        () async {
      when(() => mockAuthService.changePassword(
            currentPassword: 'CurrentPassword123!',
            newPassword: 'NewPassword456!',
          )).thenAnswer((_) async => const ApiSuccess(null));

      final result = await authNotifier.changePassword(
        currentPassword: 'CurrentPassword123!',
        newPassword: 'NewPassword456!',
      );

      expect(result, isA<ApiSuccess<void>>());
      verify(() => mockAuthService.changePassword(
            currentPassword: 'CurrentPassword123!',
            newPassword: 'NewPassword456!',
          )).called(1);
    });

    test(
        'changePassword returns ApiFailure when current password verification fails',
        () async {
      when(() => mockAuthService.changePassword(
            currentPassword: 'WrongPassword!',
            newPassword: 'NewPassword456!',
          )).thenAnswer((_) async => const ApiFailure(
            AuthException(
                message: 'The current password you entered is incorrect.'),
          ));

      final result = await authNotifier.changePassword(
        currentPassword: 'WrongPassword!',
        newPassword: 'NewPassword456!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(
          failure.exception.message, 'The current password you entered is incorrect.');
    });

    test('changePassword rejects weak passwords (< 6 characters)', () async {
      when(() => mockAuthService.changePassword(
            currentPassword: 'CurrentPassword123!',
            newPassword: '123',
          )).thenAnswer((_) async => const ApiFailure(
            ValidationException(
                message: 'Password must be at least 6 characters.'),
          ));

      final result = await authNotifier.changePassword(
        currentPassword: 'CurrentPassword123!',
        newPassword: '123',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(
          failure.exception.message, 'Password must be at least 6 characters.');
    });

    test(
        'changePassword rejects new password when identical to current password',
        () async {
      when(() => mockAuthService.changePassword(
            currentPassword: 'SamePassword123!',
            newPassword: 'SamePassword123!',
          )).thenAnswer((_) async => const ApiFailure(
            ValidationException(
              message:
                  'New password cannot be the same as your current password.',
            ),
          ));

      final result = await authNotifier.changePassword(
        currentPassword: 'SamePassword123!',
        newPassword: 'SamePassword123!',
      );

      expect(result, isA<ApiFailure<void>>());
      final failure = result as ApiFailure<void>;
      expect(failure.exception.message,
          'New password cannot be the same as your current password.');
    });
  });

  group('Forgot Password & Reset Flow Contracts', () {
    test('resetPasswordForEmail delegates to authService with redirect url',
        () async {
      when(() => mockAuthService.resetPasswordForEmail(
            email: 'trainee@gymgenie.com',
            redirectTo: any(named: 'redirectTo'),
          )).thenAnswer((_) async => const ApiSuccess(null));

      final result = await authNotifier.resetPasswordForEmail(
        email: 'trainee@gymgenie.com',
        redirectTo: 'io.supabase.gymgenie://reset-password',
      );

      expect(result, isA<ApiSuccess<void>>());
      verify(() => mockAuthService.resetPasswordForEmail(
            email: 'trainee@gymgenie.com',
            redirectTo: 'io.supabase.gymgenie://reset-password',
          )).called(1);
    });

    test('updatePassword updates password during recovery flow', () async {
      when(() => mockAuthService.updatePassword(
            newPassword: 'RecoveredPassword123!',
          )).thenAnswer((_) async => const ApiSuccess(null));

      final result = await authNotifier.updatePassword(
        newPassword: 'RecoveredPassword123!',
      );

      expect(result, isA<ApiSuccess<void>>());
      verify(() => mockAuthService.updatePassword(
            newPassword: 'RecoveredPassword123!',
          )).called(1);
    });
  });
}

