/// GymGenie — Auth Service
///
/// Abstracts all Supabase Auth operations behind a clean interface.
/// Handles: sign in, sign out, password flows, and session checks.
/// All raw [AuthException]s are caught here and mapped to [AppException].
library;

import 'dart:async' as async;
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/config/env_config.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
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

  /// Step 2 only of mandatory password reset: refreshes or re-establishes the
  /// session after the password was already saved and clears the caller's
  /// `must_change_password` flag without re-submitting the password update.
  Future<ApiResponse<void>> completeMandatoryFlagClear({
    String? email,
    String? newPassword,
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
    this._httpClientFactory,
    this._authBaseUrl,
    this._anonKey,
    this._requestTimeout = defaultRequestTimeout,
    this._clearProfileMustChangeFlag,
  ]);

  static const Duration defaultRequestTimeout = Duration(seconds: 20);

  final GoTrueClient _auth;
  final FunctionsClient? _functions;
  final http.Client Function()? _httpClientFactory;
  final String? _authBaseUrl;
  final String? _anonKey;
  final Duration _requestTimeout;
  final Future<void> Function()? _clearProfileMustChangeFlag;

  bool _isSessionMissingOrExpired() {
    final session = _auth.currentSession;
    if (session == null) return true;
    final expiresAt = session.expiresAt;
    if (expiresAt != null &&
        DateTime.now().millisecondsSinceEpoch >= expiresAt * 1000) {
      return true;
    }
    return false;
  }

  bool _requiresMandatoryPasswordChange(User? user) {
    if (user == null) return false;
    return (user.appMetadata['must_change_password'] == true) ||
        (user.userMetadata?['must_change_password'] == true);
  }

  bool _isInvalidCredentialsError(AuthException error) {
    final normalizedCode = error.code?.trim().toLowerCase() ?? '';
    final normalizedMessage = error.message.trim().toLowerCase();
    if (normalizedCode == 'invalid_credentials') return true;
    if (normalizedCode.isNotEmpty) return false;
    return normalizedMessage.contains('invalid login credentials') ||
        normalizedMessage.contains('invalid_grant');
  }

  Map<String, dynamic>? _tryDecodeJsonMap(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry('$key', value));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  String? _extractAuthErrorCode(Map<String, dynamic>? payload) {
    if (payload == null) return null;
    final raw = payload['error_code'] ?? payload['code'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return null;
  }

  String? _extractAuthErrorMessage(Map<String, dynamic>? payload) {
    if (payload == null) return null;
    final raw = payload['msg'] ??
        payload['message'] ??
        payload['error_description'] ??
        payload['error'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return null;
  }

  /// Verifies the user's current password via a stateless HTTP call against
  /// `/auth/v1/token?grant_type=password` and revokes the temporary token via
  /// `/auth/v1/logout?scope=local`.
  ///
  /// Deliberately avoids constructing a second [GoTrueClient], because on
  /// Flutter Web every [GoTrueClient] joins the same browser BroadcastChannel
  /// and calling `signOut` on it broadcasts `SIGNED_OUT` to the active session.
  Future<void> _verifyCurrentPassword({
    required String email,
    required String password,
  }) async {
    final baseUrl =
        (_authBaseUrl ?? EnvConfig.supabaseUrl).replaceAll(RegExp(r'/+$'), '');
    final anonKey = _anonKey ?? EnvConfig.supabaseAnonKey;
    final client = _httpClientFactory?.call() ?? http.Client();

    try {
      final tokenUri = Uri.parse('$baseUrl/auth/v1/token?grant_type=password');
      final response = await client
          .post(
            tokenUri,
            headers: {
              'apikey': anonKey,
              'Content-Type': 'application/json',
              'X-Supabase-Api-Version': '2024-01-01',
            },
            body: jsonEncode({
              'email': email,
              'password': password,
            }),
          )
          .timeout(_requestTimeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = _tryDecodeJsonMap(response.body);
        if (decoded?['user'] == null) {
          throw AuthApiException(
            'Invalid login credentials',
            statusCode: '400',
            code: 'invalid_credentials',
          );
        }

        final accessToken = decoded?['access_token'];
        if (accessToken is String && accessToken.isNotEmpty) {
          try {
            final logoutUri = Uri.parse('$baseUrl/auth/v1/logout?scope=local');
            await client
                .post(
                  logoutUri,
                  headers: {
                    'apikey': anonKey,
                    'Authorization': 'Bearer $accessToken',
                  },
                )
                .timeout(_requestTimeout);
          } catch (_) {
            // Best-effort revocation of temporary verification session.
          }
        }
        return;
      }

      if (response.statusCode >= 500) {
        throw AuthRetryableFetchException(
          message: response.body,
          statusCode: response.statusCode.toString(),
        );
      }

      final decoded = _tryDecodeJsonMap(response.body);
      final errorCode = _extractAuthErrorCode(decoded);
      final message = _extractAuthErrorMessage(decoded) ??
          'Authentication failed (${response.statusCode}).';
      throw AuthApiException(
        message,
        statusCode: response.statusCode.toString(),
        code: errorCode,
      );
    } finally {
      client.close();
    }
  }

  String? _extractFunctionErrorMessage(dynamic payload) {
    if (payload is Map) {
      final error = payload['error'] ?? payload['message'];
      if (error is String && error.trim().isNotEmpty) {
        return error.trim();
      }
    }
    if (payload is String && payload.trim().isNotEmpty) {
      final decoded = _tryDecodeJsonMap(payload);
      if (decoded != null) {
        return _extractFunctionErrorMessage(decoded);
      }
      return payload.trim();
    }
    return null;
  }

  app.AppException _mapMandatoryFunctionError(
    int status,
    dynamic payload, [
    Object? originalError,
  ]) {
    final extracted = _extractFunctionErrorMessage(payload);
    final normalized = (extracted ?? '').toLowerCase();

    if (status == 401 ||
        normalized.contains('invalid jwt') ||
        normalized.contains('jwt expired') ||
        normalized.contains('session') ||
        normalized.contains('expired') ||
        normalized.contains('unauthorized')) {
      return app.SessionExpiredException(originalError: originalError);
    }

    if (normalized.contains('same_password') ||
        normalized.contains('different from the old password') ||
        normalized.contains('same as your current password')) {
      return app.ValidationException(
        message: 'New password cannot be the same as your current password.',
        originalError: originalError,
      );
    }

    if (normalized.contains('pwned') ||
        normalized.contains('data breach') ||
        normalized.contains('compromised') ||
        normalized.contains('leaked') ||
        normalized.contains('known to be weak')) {
      return app.ValidationException(
        message:
            'This password has appeared in a known data breach. Please choose a different password.',
        originalError: originalError,
      );
    }

    if (normalized.contains('weak_password') ||
        normalized.contains('weak password') ||
        normalized.contains('password should be at least') ||
        normalized.contains('password must be at least')) {
      return app.ValidationException(
        message:
            'Password is too weak. Use at least 8 characters with a mix of letters and numbers.',
        originalError: originalError,
      );
    }

    return app.AuthException(
      message: extracted ??
          'Failed to complete mandatory password change. Please try again.',
      originalError: originalError,
    );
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
      final res = await functions
          .invoke(
            'complete-mandatory-password-change',
            body: {'new_password': newPassword},
          )
          .timeout(_requestTimeout);
      if (res.status == 200) {
        completed = true;
      } else if (_shouldFallbackMandatoryFunction(res.status)) {
        AppLogger.w(
          'complete-mandatory-password-change returned ${res.status}, attempting fallback',
        );
        allowFallback = true;
      } else {
        AppLogger.w(
          'complete-mandatory-password-change failed with status ${res.status}: ${res.data}',
        );
        return ApiFailure(_mapMandatoryFunctionError(res.status, res.data));
      }
    } on FunctionException catch (e, st) {
      if (_shouldFallbackMandatoryFunction(e.status)) {
        AppLogger.w(
          'complete-mandatory-password-change unavailable (${e.status}), attempting fallback',
          error: e,
          stackTrace: st,
        );
        allowFallback = true;
      } else {
        AppLogger.e(
          'complete-mandatory-password-change rejected (${e.status})',
          error: e,
          stackTrace: st,
        );
        return ApiFailure(_mapMandatoryFunctionError(e.status, e.details, e));
      }
    } on async.TimeoutException catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    } on SocketException catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    } on http.ClientException catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    } catch (e, st) {
      AppLogger.w(
        'complete-mandatory-password-change call error, attempting fallback',
        error: e,
        stackTrace: st,
      );
      allowFallback = true;
    }

    if (!completed && allowFallback) {
      try {
        final fallbackRes = await functions
            .invoke(
              'admin-reset-password',
              body: {
                'action': 'complete_mandatory_password_change',
                'new_password': newPassword,
              },
            )
            .timeout(_requestTimeout);
        if (fallbackRes.status == 200) {
          completed = true;
        } else {
          AppLogger.e(
            'Fallback password change returned ${fallbackRes.status}: ${fallbackRes.data}',
          );
          return ApiFailure(
            _mapMandatoryFunctionError(fallbackRes.status, fallbackRes.data),
          );
        }
      } on FunctionException catch (e, st) {
        AppLogger.e(
          'Fallback password change failed (${e.status})',
          error: e,
          stackTrace: st,
        );
        return ApiFailure(_mapMandatoryFunctionError(e.status, e.details, e));
      } catch (e, st) {
        AppLogger.e(
          'Fallback password change failed',
          error: e,
          stackTrace: st,
        );
        return ApiFailure(ExceptionMapper.map(e, st));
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

    // Step 2: Session refresh / re-authentication and clearing profile flag.
    // Separated from Step 1 so a post-update error never reports that the
    // password itself failed to save.
    return completeMandatoryFlagClear(
      email: currentUser?.email,
      newPassword: newPassword,
    );
  }

  bool _isRevokedRefreshTokenError(Object error) {
    if (error is AuthRetryableFetchException) return false;
    if (error is AuthException) {
      final code = (error.code ?? '').trim().toLowerCase();
      final msg = error.message.trim().toLowerCase();
      final status = (error.statusCode ?? '').trim();
      return code == 'refresh_token_not_found' ||
          code == 'invalid_grant' ||
          code == 'session_not_found' ||
          status == '400' ||
          status == '401' ||
          msg.contains('refresh token') ||
          msg.contains('invalid_grant') ||
          msg.contains('session');
    }
    return false;
  }

  String? _extractErrorCode(Object error) {
    if (error is AuthException) return error.code ?? error.statusCode;
    if (error is PostgrestException) return error.code;
    if (error is FunctionException) return error.status.toString();
    return null;
  }

  @override
  Future<ApiResponse<void>> completeMandatoryFlagClear({
    String? email,
    String? newPassword,
  }) async {
    User? activeUser;
    try {
      final refreshed = await _auth.refreshSession().timeout(_requestTimeout);
      activeUser = refreshed.user ?? _auth.currentUser;
    } catch (e, st) {
      final code = _extractErrorCode(e);
      AppLogger.w(
        'Step 2 refreshSession failed after password change (code=${code ?? 'none'}): $e',
        error: e,
        stackTrace: st,
      );

      // GoTrue revokes existing refresh tokens when `admin.updateUserById`
      // updates a user's password. Re-establish a fresh session automatically
      // using the newly saved password so the JWT reflects cleared metadata.
      final cleanEmail = (email ?? _auth.currentUser?.email)?.trim() ?? '';
      final hasPassword = newPassword != null && newPassword.isNotEmpty;
      if (_isRevokedRefreshTokenError(e) && cleanEmail.isNotEmpty && hasPassword) {
        try {
          AppLogger.i(
            'Re-authenticating with newly saved password after refresh token revocation.',
          );
          final reauth = await _auth
              .signInWithPassword(email: cleanEmail, password: newPassword)
              .timeout(_requestTimeout);
          activeUser = reauth.user ?? _auth.currentUser;
        } catch (reauthError, reauthSt) {
          final reauthCode = _extractErrorCode(reauthError);
          AppLogger.e(
            'Step 2 re-authentication failed (code=${reauthCode ?? 'none'}): $reauthError',
            error: reauthError,
            stackTrace: reauthSt,
          );
          return ApiFailure(
            app.PasswordFlagClearException(
              originalError: ExceptionMapper.map(reauthError, reauthSt),
              errorCode: reauthCode,
            ),
          );
        }
      } else {
        return ApiFailure(
          app.PasswordFlagClearException(
            originalError: ExceptionMapper.map(e, st),
            errorCode: code,
          ),
        );
      }
    }

    if (activeUser == null || _requiresMandatoryPasswordChange(activeUser)) {
      AppLogger.e(
        'Step 2 failed: refreshed user is null or still has must_change_password=true.',
      );
      return const ApiFailure(
        app.PasswordFlagClearException(
          errorCode: 'must_change_password_still_set',
        ),
      );
    }

    if (_clearProfileMustChangeFlag != null) {
      try {
        await _clearProfileMustChangeFlag().timeout(_requestTimeout);
      } on PostgrestException catch (e, st) {
        final code = (e.code ?? '').trim().toUpperCase();
        final msg = e.message.toLowerCase();
        final isMissingRpc = code == 'PGRST202' ||
            code == '42883' ||
            (msg.contains('clear_my_must_change_password') &&
                msg.contains('could not find'));
        if (!isMissingRpc) {
          AppLogger.e(
            'Step 2 clear_my_must_change_password RPC failed (code=${e.code ?? 'none'}): ${e.message}',
            error: e,
            stackTrace: st,
          );
          return ApiFailure(
            app.PasswordFlagClearException(
              originalError: ExceptionMapper.map(e, st),
              errorCode: e.code,
            ),
          );
        }
        AppLogger.w(
          'clear_my_must_change_password RPC not yet deployed (${e.code}); GoTrue JWT metadata already cleared.',
        );
      } catch (e, st) {
        final code = _extractErrorCode(e);
        AppLogger.e(
          'Step 2 clear_my_must_change_password failed (code=${code ?? 'none'}): $e',
          error: e,
          stackTrace: st,
        );
        return ApiFailure(
          app.PasswordFlagClearException(
            originalError: ExceptionMapper.map(e, st),
            errorCode: code,
          ),
        );
      }
    }

    AppLogger.i('Mandatory password changed and account status cleared.');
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

      if (newPassword.length < AppConstants.passwordMinLength) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Password must be at least 8 characters.',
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

      // 1. Verify current password via a stateless HTTP token request so we
      // never create a second GoTrueClient (which shares BroadcastChannel on
      // Flutter Web and would broadcast SIGNED_OUT to the active session).
      try {
        await _verifyCurrentPassword(
          email: user.email!,
          password: currentPassword,
        );
      } on AuthException catch (e, st) {
        if (_isInvalidCredentialsError(e)) {
          return const ApiFailure(
            app.AuthException(
              message: 'The current password you entered is incorrect.',
            ),
          );
        }
        return ApiFailure(ExceptionMapper.map(e, st));
      }

      // 2. If user is under a mandatory password reset, clear app_metadata
      // authoritatively via the Edge Function instead of direct updateUser.
      if (_requiresMandatoryPasswordChange(user)) {
        return await _completeMandatoryPasswordChange(newPassword);
      }

      // 3. Update password on current authenticated session.
      await _auth
          .updateUser(
            UserAttributes(
              password: newPassword,
              data: {'must_change_password': false},
            ),
          )
          .timeout(_requestTimeout);
      try {
        await _auth.refreshSession().timeout(_requestTimeout);
      } catch (e) {
        AppLogger.w(
          'Session refresh after password change failed; keeping updated session.',
          error: e,
        );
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
      if (newPassword.length < AppConstants.passwordMinLength) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Password must be at least 8 characters.',
          ),
        );
      }

      final user = currentUser;
      if (user == null || _isSessionMissingOrExpired()) {
        return const ApiFailure(app.SessionExpiredException());
      }

      if (_requiresMandatoryPasswordChange(user)) {
        return await _completeMandatoryPasswordChange(newPassword);
      }

      await _auth
          .updateUser(
            UserAttributes(
              password: newPassword,
              data: {'must_change_password': false},
            ),
          )
          .timeout(_requestTimeout);

      return await completeMandatoryFlagClear(
        email: user.email,
        newPassword: newPassword,
      );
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
