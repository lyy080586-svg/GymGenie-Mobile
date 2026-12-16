/// GymGenie — Application Exceptions
///
/// Defines a hierarchy of typed exceptions used throughout the app.
/// All Supabase / network errors are caught at the data layer and
/// mapped to one of these. The presentation layer only ever sees
/// [AppException] subtypes — never raw SDK exceptions.
library;

import 'package:equatable/equatable.dart';

/// Base class for all application-level exceptions.
sealed class AppException extends Equatable implements Exception {
  const AppException({required this.message, this.originalError});

  /// A human-readable error message suitable for UI display.
  final String message;

  /// The original error/exception that triggered this, if any.
  final dynamic originalError;

  @override
  List<Object?> get props => [message, originalError];

  @override
  String toString() => '$runtimeType: $message';
}

// ── Network Errors ────────────────────────────────────────────────────────

/// Thrown when there is no internet connection.
class NetworkException extends AppException {
  const NetworkException({
    super.message = 'No internet connection. Please check your network.',
    super.originalError,
  });
}

/// Thrown when a request times out.
class TimeoutException extends AppException {
  const TimeoutException({
    super.message = 'The request timed out. Please try again.',
    super.originalError,
  });
}

// ── Server / API Errors ──────────────────────────────────────────────────

/// Thrown for Supabase Postgrest errors (e.g., bad query, RLS violation).
class ServerException extends AppException {
  const ServerException({
    super.message = 'A server error occurred. Please try again later.',
    super.originalError,
    this.statusCode,
  });

  /// HTTP status code from the server, if available.
  final int? statusCode;

  @override
  List<Object?> get props => [message, originalError, statusCode];
}

/// Thrown when a resource is not found.
class NotFoundException extends AppException {
  const NotFoundException({
    super.message = 'The requested resource was not found.',
    super.originalError,
  });
}

// ── Auth Errors ──────────────────────────────────────────────────────────

/// Thrown for Supabase Auth errors (login, signup, session).
class AuthException extends AppException {
  const AuthException({
    super.message = 'Authentication failed. Please try again.',
    super.originalError,
  });
}

/// Thrown when a session has expired.
class SessionExpiredException extends AppException {
  const SessionExpiredException({
    super.message = 'Your session has expired. Please sign in again.',
    super.originalError,
  });
}

/// Thrown when the password itself was updated successfully, but the follow-up
/// session refresh or clearing of `must_change_password` failed.
class PasswordFlagClearException extends AppException {
  const PasswordFlagClearException({
    super.message =
        'Your new password was saved, but finishing your account setup failed. Tap retry to finish without changing your password again.',
    super.originalError,
    this.errorCode,
  });

  final String? errorCode;

  @override
  List<Object?> get props => [message, originalError, errorCode];
}

// ── Cache Errors ─────────────────────────────────────────────────────────

/// Thrown when the local cache is empty or invalid.
class CacheException extends AppException {
  const CacheException({
    super.message = 'No cached data available.',
    super.originalError,
  });
}

// ── Validation Errors ────────────────────────────────────────────────────

/// Thrown for input validation failures.
class ValidationException extends AppException {
  const ValidationException({
    required super.message,
    super.originalError,
  });
}

// ── Generic / Unknown ────────────────────────────────────────────────────

/// Catch-all for unexpected errors.
class UnknownException extends AppException {
  const UnknownException({
    super.message = 'An unexpected error occurred.',
    super.originalError,
  });
}
