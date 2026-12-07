/// GymGenie — Exception Mapper
///
/// Maps raw Supabase SDK exceptions to typed [AppException] subtypes.
/// Called exclusively in the Service Layer so repositories and use cases
/// never deal with SDK-specific error types.
library;

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Converts raw exceptions from Supabase or Dart I/O into [AppException].
abstract final class ExceptionMapper {
  /// Maps any [error] to a well-typed [AppException].
  static AppException map(Object error, [StackTrace? stackTrace]) {
    AppLogger.e(
      'ExceptionMapper caught: ${error.runtimeType}',
      error: error,
      stackTrace: stackTrace,
    );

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
      if (error.message.toLowerCase().contains('session') ||
          error.message.toLowerCase().contains('expired')) {
        return SessionExpiredException(originalError: error);
      }
      return AuthException(
        message: error.message,
        originalError: error,
      );
    }

    // ── Network / Socket errors ─────────────────────────────────────────
    if (error is SocketException) {
      return NetworkException(originalError: error);
    }

    // ── Timeout errors ──────────────────────────────────────────────────
    if (error is HttpException) {
      return const TimeoutException();
    }

    // ── Fallback ────────────────────────────────────────────────────────
    return UnknownException(
      message: error.toString(),
      originalError: error,
    );
  }
}
