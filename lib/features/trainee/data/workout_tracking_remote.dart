import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

/// Compile-time toggle for workout session persistence (`00022` v2 RPCs).
///
/// ON by default now that `00021`/`00022` are live. Pass
/// `--dart-define=WORKOUT_PERSISTENCE_ENABLED=false` (or legacy
/// `--dart-define=ENABLE_WORKOUT_PERSISTENCE=false`) as a kill switch.
const bool kDefaultWorkoutPersistenceEnabled =
    bool.fromEnvironment('WORKOUT_PERSISTENCE_ENABLED', defaultValue: true) &&
        bool.fromEnvironment('ENABLE_WORKOUT_PERSISTENCE', defaultValue: true);

/// Runtime Riverpod flag controlling whether guided workouts persist to
/// Supabase via `start_workout_session` / `log_workout_set` /
/// `finish_workout_session` and display Option B per-set quick edits.
final workoutPersistenceEnabledProvider = Provider<bool>(
  (ref) => kDefaultWorkoutPersistenceEnabled,
);

/// Classification of remote sync errors for the offline outbox.
enum WorkoutSyncErrorKind {
  /// Network loss, timeout, or 5xx error — safe to retry with backoff.
  transient,

  /// Auth, RLS, validation, or state-conflict error — requires manual retry or
  /// intervention; must not spin forever in the background.
  permanent,
}

class WorkoutTrackingRemoteException implements Exception {
  const WorkoutTrackingRemoteException({
    required this.kind,
    required this.message,
    this.code,
  });

  final WorkoutSyncErrorKind kind;
  final String message;
  final String? code;

  @override
  String toString() =>
      'WorkoutTrackingRemoteException(${kind.name}, code=$code): $message';
}

/// Low-level RPC transport contract matching migration `00022` v2.
abstract interface class WorkoutTrackingRemote {
  Future<Map<String, dynamic>> startSession({
    required String sessionId,
    required String requestId,
    required String workoutPlanId,
    required String workoutDayId,
    required DateTime startedAtUtc,
    bool abandonStale = true,
  });

  Future<Map<String, dynamic>> logSet({
    required String requestId,
    required String setLogId,
    required String sessionId,
    required int setNumber,
    required bool isCompleted,
    String? exerciseLogId,
    int? sortOrder,
    int? actualRepetitions,
    double? weightKg,
  });

  Future<Map<String, dynamic>> finishSession({
    required String requestId,
    required String sessionId,
    required String finalStatus,
    required DateTime endedAtUtc,
  });
}

typedef WorkoutRpcInvoker = Future<dynamic> Function(
  String functionName,
  Map<String, dynamic> params,
);

/// Production Supabase RPC adapter for migration `00022` v2.
class SupabaseWorkoutTrackingRemote implements WorkoutTrackingRemote {
  SupabaseWorkoutTrackingRemote(
    SupabaseClient client, {
    WorkoutRpcInvoker? rpcInvoker,
  }) : _invoke = rpcInvoker ??
            ((fn, params) => client.rpc<dynamic>(fn, params: params));

  /// Testing constructor allowing pure RPC verification without initializing
  /// `Supabase.instance`.
  SupabaseWorkoutTrackingRemote.forTesting(WorkoutRpcInvoker rpcInvoker)
      : _invoke = rpcInvoker;

  final WorkoutRpcInvoker _invoke;

  static const Set<String> _permanentSqlStates = {
    '22023', // invalid_parameter_value (validation / finalized session / inactive plan)
    '42501', // insufficient_privilege (RLS / role / ownership)
    '28000', // invalid_authorization_specification (unauthenticated)
    '23503', // foreign_key_violation
    '23514', // check_violation
    '22P02', // invalid_text_representation (malformed UUID)
    'PGRST202', // function not found
    '42883', // undefined_function
  };

  @override
  Future<Map<String, dynamic>> startSession({
    required String sessionId,
    required String requestId,
    required String workoutPlanId,
    required String workoutDayId,
    required DateTime startedAtUtc,
    bool abandonStale = true,
  }) async {
    final result = await _callRpc('start_workout_session', {
      'p_session_id': sessionId,
      'p_request_id': requestId,
      'p_workout_plan_id': workoutPlanId,
      'p_workout_day_id': workoutDayId,
      'p_started_at': startedAtUtc.toUtc().toIso8601String(),
      'p_abandon_stale': abandonStale,
    });

    final outcome = result['outcome'] as String?;
    final session = result['session'];
    final returnedId =
        session is Map ? session['id']?.toString() : null;
    if (outcome == 'active_session_exists' &&
        returnedId != null &&
        returnedId != sessionId) {
      throw const WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.permanent,
        code: 'active_session_exists',
        message: 'Another workout session is already in progress today.',
      );
    }
    return result;
  }

  @override
  Future<Map<String, dynamic>> logSet({
    required String requestId,
    required String setLogId,
    required String sessionId,
    required int setNumber,
    required bool isCompleted,
    String? exerciseLogId,
    int? sortOrder,
    int? actualRepetitions,
    double? weightKg,
  }) {
    final roundedWeight = weightKg == null
        ? null
        : double.parse(weightKg.toStringAsFixed(2));
    return _callRpc('log_workout_set', {
      'p_request_id': requestId,
      'p_set_log_id': setLogId,
      'p_session_id': sessionId,
      'p_set_number': setNumber,
      'p_is_completed': isCompleted,
      'p_exercise_log_id': exerciseLogId,
      'p_sort_order': sortOrder,
      'p_actual_repetitions': actualRepetitions,
      'p_weight_kg': roundedWeight,
    });
  }

  @override
  Future<Map<String, dynamic>> finishSession({
    required String requestId,
    required String sessionId,
    required String finalStatus,
    required DateTime endedAtUtc,
  }) {
    if (finalStatus != 'completed' && finalStatus != 'abandoned') {
      throw WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.permanent,
        code: '22023',
        message: 'Unsupported final status: $finalStatus',
      );
    }
    return _callRpc('finish_workout_session', {
      'p_request_id': requestId,
      'p_session_id': sessionId,
      'p_final_status': finalStatus,
      'p_ended_at': endedAtUtc.toUtc().toIso8601String(),
    });
  }

  Future<Map<String, dynamic>> _callRpc(
    String functionName,
    Map<String, dynamic> params,
  ) async {
    try {
      final response = await _invoke(functionName, params);
      if (response is Map<String, dynamic>) return response;
      if (response is Map) return Map<String, dynamic>.from(response);
      return const <String, dynamic>{};
    } on WorkoutTrackingRemoteException {
      rethrow;
    } on PostgrestException catch (error) {
      throw classifyPostgrestException(error);
    } on AuthException catch (error) {
      final status = int.tryParse(error.statusCode ?? '');
      final isTransient = status == null || status >= 500 || status == 429;
      throw WorkoutTrackingRemoteException(
        kind: isTransient
            ? WorkoutSyncErrorKind.transient
            : WorkoutSyncErrorKind.permanent,
        code: error.statusCode,
        message: error.message,
      );
    } on SocketException catch (error) {
      throw WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.transient,
        code: 'network_error',
        message: error.message,
      );
    } on TimeoutException catch (error) {
      throw WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.transient,
        code: 'timeout',
        message: error.message ?? 'Request timed out',
      );
    } on http.ClientException catch (error) {
      throw WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.transient,
        code: 'http_client_error',
        message: error.message,
      );
    } catch (error) {
      throw WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.transient,
        code: 'unknown',
        message: error.toString(),
      );
    }
  }

  /// Classifies a [PostgrestException] into transient vs permanent sync failure.
  static WorkoutTrackingRemoteException classifyPostgrestException(
    PostgrestException error,
  ) {
    final code = error.code?.trim();
    if (code != null && _permanentSqlStates.contains(code)) {
      return WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.permanent,
        code: code,
        message: error.message,
      );
    }
    // 5xx PostgREST codes or missing codes default to transient.
    final numericCode = int.tryParse(code ?? '');
    if (numericCode != null && numericCode >= 400 && numericCode < 500 && numericCode != 408 && numericCode != 429) {
      return WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.permanent,
        code: code,
        message: error.message,
      );
    }
    return WorkoutTrackingRemoteException(
      kind: WorkoutSyncErrorKind.transient,
      code: code,
      message: error.message,
    );
  }
}

class _UninitializedWorkoutTrackingRemote implements WorkoutTrackingRemote {
  const _UninitializedWorkoutTrackingRemote();

  Never _offline() => throw const WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.transient,
        code: 'supabase_uninitialized',
        message: 'Supabase client is not initialized.',
      );

  @override
  Future<Map<String, dynamic>> startSession({
    required String sessionId,
    required String requestId,
    required String workoutPlanId,
    required String workoutDayId,
    required DateTime startedAtUtc,
    bool abandonStale = true,
  }) async =>
      _offline();

  @override
  Future<Map<String, dynamic>> logSet({
    required String requestId,
    required String setLogId,
    required String sessionId,
    required int setNumber,
    required bool isCompleted,
    String? exerciseLogId,
    int? sortOrder,
    int? actualRepetitions,
    double? weightKg,
  }) async =>
      _offline();

  @override
  Future<Map<String, dynamic>> finishSession({
    required String requestId,
    required String sessionId,
    required String finalStatus,
    required DateTime endedAtUtc,
  }) async =>
      _offline();
}

final workoutTrackingRemoteProvider = Provider<WorkoutTrackingRemote>((ref) {
  watchSessionUserId(ref);
  try {
    return SupabaseWorkoutTrackingRemote(ref.watch(supabaseClientProvider));
  } catch (_) {
    return const _UninitializedWorkoutTrackingRemote();
  }
});
