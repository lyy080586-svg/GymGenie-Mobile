/// GymGenie — Auth Service
///
/// Abstracts all Supabase Auth operations behind a clean interface.
/// Handles: sign in, sign out, password flows, and session checks.
/// All raw [AuthException]s are caught here and mapped to [AppException].
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/config/env_config.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/errors/exception_mapper.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Defines the contract for authentication operations.
abstract class AuthService {
  /// Sign in with email and password.
  Future<ApiResponse<User>> signIn({
    required String email,
    required String password,
  });

  /// Securely change password by verifying current password before updating.
  Future<ApiResponse<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Update password directly (e.g. during recovery / reset flow).
  Future<ApiResponse<void>> updatePassword({
    required String newPassword,
  });

  /// Request a password reset email via Supabase.
  Future<ApiResponse<void>> resetPasswordForEmail({
    required String email,
    String? redirectTo,
  });

  /// Sign out the current user.
  Future<ApiResponse<void>> signOut();

  /// Returns the current session, or `null` if not authenticated.
  Session? get currentSession;

  /// Returns the current user, or `null` if not authenticated.
  User? get currentUser;

  /// Whether there is an active, non-expired session.
  bool get isAuthenticated;

  /// Stream of auth state changes.
  Stream<AuthState> get authStateChanges;
}

/// Concrete implementation backed by [GoTrueClient].
class AuthServiceImpl implements AuthService {
  const AuthServiceImpl(
    this._auth, [
    this._functions,
    this._isolatedAuthFactory,
  ]);

  final GoTrueClient _auth;
  final FunctionsClient? _functions;
  final GoTrueClient Function()? _isolatedAuthFactory;

  bool _requiresMandatoryPasswordChange(User? user) {
    if (user == null) return false;
    return (user.appMetadata['must_change_password'] == true) ||
        (user.userMetadata?['must_change_password'] == true);
  }

  bool _isInvalidCredentialsError(AuthException error) {
    final normalizedMessage = error.message.toLowerCase();
    final normalizedCode = error.code?.toLowerCase() ?? '';
    return error.statusCode == '400' ||
        normalizedCode == 'invalid_credentials' ||
        normalizedMessage.contains('invalid login credentials');
  }

  String? _extractFunctionErrorMessage(dynamic payload) {
    if (payload is Map) {
      final error = payload['error'] ?? payload['message'];
      if (error is String && error.trim().isNotEmpty) {
        return error.trim();
      }
    }
    return null;
  }

  bool _shouldFallbackMandatoryFunction(int status) =>
      status == 404 || status >= 500;

  Future<ApiResponse<void>> _completeMandatoryPasswordChange(
    String newPassword,
  ) async {
    final functions = _functions;
    if (functions == null) {
      return const ApiFailure(
        app.AuthException(
          message:
              'Failed to complete mandatory password change. Please try again.',
        ),
      );
    }

    var completed = false;
    var allowFallback = false;

    try {
      final res = await functions.invoke(
        'complete-mandatory-password-change',
        body: {'new_password': newPassword},
      );
      if (res.status == 200) {
        completed = true;
      } else if (_shouldFallbackMandatoryFunction(res.status)) {
        allowFallback = true;
      } else {
        final message = _extractFunctionErrorMessage(res.data) ??
            'Failed to complete mandatory password change. Please try again.';
        return ApiFailure(app.AuthException(message: message));
      }
    } on FunctionException catch (e) {
      if (_shouldFallbackMandatoryFunction(e.status)) {
        AppLogger.w(
          'complete-mandatory-password-change unavailable (${e.status}), attempting fallback',
          error: e,
        );
        allowFallback = true;
      } else {
        final message = _extractFunctionErrorMessage(e.details) ??
            'Failed to complete mandatory password change. Please try again.';
        return ApiFailure(app.AuthException(message: message));
      }
    } catch (e) {
      AppLogger.w(
        'complete-mandatory-password-change call error, attempting fallback',
        error: e,
      );
      allowFallback = true;
    }

    if (!completed && allowFallback) {
      try {
        final fallbackRes = await functions.invoke(
          'admin-reset-password',
          body: {
            'action': 'complete_mandatory_password_change',
            'new_password': newPassword,
          },
        );
        if (fallbackRes.status == 200) {
          completed = true;
        } else {
          final message = _extractFunctionErrorMessage(fallbackRes.data) ??
              'Failed to complete mandatory password change. Please try again.';
          return ApiFailure(app.AuthException(message: message));
        }
      } on FunctionException catch (e) {
        AppLogger.e('Fallback password change failed', error: e);
        final message = _extractFunctionErrorMessage(e.details) ??
            'Failed to complete mandatory password change. Please try again.';
        return ApiFailure(app.AuthException(message: message));
      } catch (e) {
        AppLogger.e('Fallback password change failed', error: e);
      }
    }

    if (!completed) {
      return const ApiFailure(
        app.AuthException(
          message:
              'Failed to complete mandatory password change. Please try again.',
        ),
      );
    }

    final refreshed = await _auth.refreshSession();
    final refreshedUser = refreshed.user ?? _auth.currentUser;
    if (refreshedUser == null ||
        _requiresMandatoryPasswordChange(refreshedUser)) {
      return const ApiFailure(
        app.AuthException(
          message:
              'Failed to complete mandatory password change. Please try again.',
        ),
      );
    }

    AppLogger.i('Mandatory password changed and app_metadata cleared.');
    return const ApiSuccess(null);
  }

  @override
  Future<ApiResponse<User>> signIn({
    required String email,
    required String password,
  }) async {
    try {
      AppLogger.i('Attempting sign in for: $email');
      final response = await _auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        return const ApiFailure(
          app.AuthException(message: 'Sign in succeeded but no user returned.'),
        );
      }
      AppLogger.i('Sign in successful for: ${user.id}');
      return ApiSuccess(user);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<void>> signOut() async {
    try {
      AppLogger.i('Signing out...');
      await _auth.signOut();
      AppLogger.i('Sign out successful.');
      return const ApiSuccess(null);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final user = currentUser;
      if (user == null || user.email == null) {
        return const ApiFailure(
          app.AuthException(
            message: 'Your session has expired. Please sign in again.',
          ),
        );
      }

      if (newPassword.length < 6) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Password must be at least 6 characters.',
          ),
        );
      }

      if (newPassword == currentPassword) {
        return const ApiFailure(
          app.ValidationException(
            message:
                'New password cannot be the same as your current password.',
          ),
        );
      }

      // 1. Verify current password securely using an isolated client that does
      // not disturb the active session, then revoke and dispose it cleanly.
      final isolatedAuth = _isolatedAuthFactory?.call() ??
          GoTrueClient(
            url: '${EnvConfig.supabaseUrl}/auth/v1',
            headers: {
              'apikey': EnvConfig.supabaseAnonKey,
            },
            autoRefreshToken: false,
          );

      try {
        final verifyRes = await isolatedAuth.signInWithPassword(
          email: user.email!,
          password: currentPassword,
        );
        if (verifyRes.user == null) {
          return const ApiFailure(
            app.AuthException(
              message: 'The current password you entered is incorrect.',
            ),
          );
        }
      } on AuthException catch (e, st) {
        if (_isInvalidCredentialsError(e)) {
          return const ApiFailure(
            app.AuthException(
              message: 'The current password you entered is incorrect.',
            ),
          );
        }
        return ApiFailure(ExceptionMapper.map(e, st));
      } finally {
        try {
          if (isolatedAuth.currentSession != null) {
            await isolatedAuth.signOut(scope: SignOutScope.local);
          }
        } catch (_) {
          // Best-effort revocation of temporary verification session.
        }
        isolatedAuth.dispose();
      }

      // 2. If user is under a mandatory password reset, clear app_metadata
      // authoritatively via the Edge Function instead of direct updateUser.
      if (_requiresMandatoryPasswordChange(user)) {
        return _completeMandatoryPasswordChange(newPassword);
      }

      // 3. Update password on current authenticated session.
      await _auth.updateUser(
        UserAttributes(
          password: newPassword,
          data: {'must_change_password': false},
        ),
      );
      try {
        await _auth.refreshSession();
      } catch (_) {
        // Password change succeeded; session refresh will retry automatically.
      }

      AppLogger.i('Password changed successfully for user: ${user.id}');
      return const ApiSuccess(null);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<void>> updatePassword({
    required String newPassword,
  }) async {
    try {
      if (newPassword.length < 6) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Password must be at least 6 characters.',
          ),
        );
      }

      final user = currentUser;
      if (user == null) {
        return const ApiFailure(
          app.AuthException(
            message: 'Your session has expired. Please sign in again.',
          ),
        );
      }

      if (_requiresMandatoryPasswordChange(user)) {
        return _completeMandatoryPasswordChange(newPassword);
      }

      await _auth.updateUser(
        UserAttributes(
          password: newPassword,
          data: {'must_change_password': false},
        ),
      );

      await _auth.refreshSession();
      AppLogger.i('Password updated successfully.');
      return const ApiSuccess(null);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<void>> resetPasswordForEmail({
    required String email,
    String? redirectTo,
  }) async {
    try {
      final trimmed = email.trim();
      if (trimmed.isEmpty || !trimmed.contains('@')) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Please enter a valid email address.',
          ),
        );
      }

      AppLogger.i('Requesting password reset for: $trimmed');
      await _auth.resetPasswordForEmail(
        trimmed,
        redirectTo: redirectTo,
      );
      return const ApiSuccess(null);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Session? get currentSession => _auth.currentSession;

  @override
  User? get currentUser => _auth.currentUser;

  @override
  bool get isAuthenticated => _auth.currentSession != null;

  @override
  Stream<AuthState> get authStateChanges => _auth.onAuthStateChange;
}
