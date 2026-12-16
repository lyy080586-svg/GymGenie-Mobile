/// GymGenie — Exception Mapper
///
/// Maps raw Supabase SDK exceptions to typed [AppException] subtypes.
/// Called exclusively in the Service Layer so repositories and use cases
/// never deal with SDK-specific error types.
library;

import 'dart:async' as async;
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Converts raw exceptions from Supabase or Dart I/O into [AppException].
abstract final class ExceptionMapper {
  /// Maps any [error] to a well-typed [AppException].
  static AppException map(Object error, [StackTrace? stackTrace]) {
    final details = _describeErrorForLog(error);
    AppLogger.e(
      'ExceptionMapper caught: ${error.runtimeType} ($details)',
      error: error,
      stackTrace: stackTrace,
    );

    if (error is AppException) {
      return error;
    }

    // ── Supabase Postgrest errors ───────────────────────────────────────
    if (error is sb.PostgrestException) {
      final code = int.tryParse(error.code ?? '');
      if (code == 404 || error.message.contains('not found')) {
        return NotFoundException(
          message: error.message,
          originalError: error,
        );
      }
      return ServerException(
        message: error.message,
        statusCode: code,
        originalError: error,
      );
    }

    // ── Supabase Storage errors ─────────────────────────────────────────
    if (error is sb.StorageException) {
      final code = int.tryParse(error.statusCode ?? '');
      if (code == 404 || error.message.toLowerCase().contains('not found')) {
        return NotFoundException(
          message: error.message,
          originalError: error,
        );
      }
      return ServerException(
        message: error.message,
        statusCode: code,
        originalError: error,
      );
    }

    // ── Supabase Auth errors ────────────────────────────────────────────
    if (error is sb.AuthException) {
      return _mapAuthException(error);
    }

    // ── Network / Socket / Web HTTP errors ──────────────────────────────
    if (error is SocketException || error is http.ClientException) {
      return NetworkException(
        message:
            'Connection error. Check your internet connection and try again.',
        originalError: error,
      );
    }

    // ── Timeout errors ──────────────────────────────────────────────────
    if (error is HttpException || error is async.TimeoutException) {
      return TimeoutException(originalError: error);
    }

    // ── Fallback ────────────────────────────────────────────────────────
    return UnknownException(
      message: error.toString(),
      originalError: error,
    );
  }

  static AppException _mapAuthException(sb.AuthException error) {
    final normalizedCode = error.code?.trim().toLowerCase() ?? '';
    final normalizedMessage = error.message.trim().toLowerCase();

    if (error is sb.AuthRetryableFetchException) {
      final status = int.tryParse(error.statusCode ?? '');
      if (status != null && status >= 500) {
        return ServerException(
          statusCode: status,
          originalError: error,
        );
      }
      return NetworkException(
        message:
            'Connection error. Check your internet connection and try again.',
        originalError: error,
      );
    }

    if (error is sb.AuthSessionMissingException ||
        normalizedCode == 'session_not_found' ||
        normalizedCode == 'refresh_token_not_found' ||
        normalizedCode == 'bad_jwt' ||
        error.statusCode == '401' ||
        normalizedMessage.contains('refresh token') ||
        normalizedMessage.contains('session') ||
        normalizedMessage.contains('expired')) {
      return SessionExpiredException(originalError: error);
    }

    if (normalizedCode == 'same_password' ||
        normalizedMessage.contains('different from the old password')) {
      return ValidationException(
        message: 'New password cannot be the same as your current password.',
        originalError: error,
      );
    }

    if (error is sb.AuthWeakPasswordException) {
      final hasPwned = error.reasons
          .any((r) => r.trim().toLowerCase() == 'pwned');
      if (hasPwned || _isLeakedPasswordMessage(normalizedMessage)) {
        return ValidationException(
          message:
              'This password has appeared in a known data breach. Please choose a different password.',
          originalError: error,
        );
      }
      return ValidationException(
        message:
            'Password is too weak. Use at least 8 characters with a mix of letters and numbers.',
        originalError: error,
      );
    }

    if (normalizedCode == 'weak_password' ||
        normalizedMessage.contains('password should be at least') ||
        normalizedMessage.contains('weak password') ||
        normalizedMessage.contains('password is known to be weak')) {
      if (_isLeakedPasswordMessage(normalizedMessage)) {
        return ValidationException(
          message:
              'This password has appeared in a known data breach. Please choose a different password.',
          originalError: error,
        );
      }
      return ValidationException(
        message:
            'Password is too weak. Use at least 8 characters with a mix of letters and numbers.',
        originalError: error,
      );
    }

    if (normalizedCode == 'reauthentication_needed' ||
        normalizedCode == 'reauth_nonce_missing' ||
        normalizedCode == 'reauthentication_not_valid' ||
        normalizedMessage.contains('reauthentication')) {
      return AuthException(
        message:
            'For your security, please sign out and sign in again before changing your password.',
        originalError: error,
      );
    }

    if (normalizedCode == 'over_request_rate_limit' ||
        error.statusCode == '429' ||
        normalizedMessage.contains('rate limit')) {
      return AuthException(
        message: 'Too many attempts. Please wait a moment and try again.',
        originalError: error,
      );
    }

    if (normalizedCode == 'invalid_credentials' ||
        normalizedMessage.contains('invalid login credentials')) {
      return AuthException(
        message: 'Invalid email or password.',
        originalError: error,
      );
    }

    return AuthException(
      message: error.message,
      originalError: error,
    );
  }

  static String _describeErrorForLog(Object error) {
    if (error is sb.AuthException) {
      return 'code=${error.code ?? 'none'}, status=${error.statusCode ?? 'none'}, message=${error.message}';
    }
    if (error is sb.PostgrestException) {
      return 'code=${error.code ?? 'none'}, message=${error.message}';
    }
    if (error is sb.FunctionException) {
      return 'status=${error.status}, details=${error.details}';
    }
    if (error is sb.StorageException) {
      return 'status=${error.statusCode ?? 'none'}, message=${error.message}';
    }
    return error.toString();
  }

  static bool _isLeakedPasswordMessage(String normalizedMessage) =>
      normalizedMessage.contains('pwned') ||
      normalizedMessage.contains('known to be weak') ||
      normalizedMessage.contains('data breach') ||
      normalizedMessage.contains('compromised') ||
      normalizedMessage.contains('leaked');
}
