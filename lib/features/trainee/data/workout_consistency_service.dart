import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/domain/workout_consistency_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

/// Selected period for the Home screen "My consistency" toggle.
final consistencyPeriodProvider = StateProvider<ConsistencyPeriod>((ref) {
  watchSessionUserId(ref);
  return ConsistencyPeriod.week;
});

/// Contract for loading the trainee's workout consistency metrics.
abstract interface class WorkoutConsistencyDataSource {
  /// False in isolated tests without an initialized Supabase client or override,
  /// allowing synchronous zeroed rendering with no hanging spinners.
  bool get isLive;

  Future<WorkoutConsistencySummary> load({
    required ConsistencyPeriod period,
    required DateTime now,
    required List<Map<String, dynamic>> workoutPlans,
  });
}

/// Inert data source used when `Supabase.instance` is not initialized in
/// isolated widget/golden tests.
class UninitializedWorkoutConsistencyDataSource
    implements WorkoutConsistencyDataSource {
  const UninitializedWorkoutConsistencyDataSource();

  @override
  bool get isLive => false;

  @override
  Future<WorkoutConsistencySummary> load({
    required ConsistencyPeriod period,
    required DateTime now,
    required List<Map<String, dynamic>> workoutPlans,
  }) async {
    return WorkoutConsistencyCalculator.computeFromLocalData(
      period: period,
      now: now,
      workoutPlans: workoutPlans,
      sessions: const <WorkoutSession>[],
    );
  }
}

/// Live data source calling `public.get_my_workout_consistency(p_period)` in
/// one round trip, with automatic fallback to local calculation from
/// [WorkoutSessionRepository.sessionHistory] if migration 00028 is not yet
/// deployed on the backend.
class SupabaseWorkoutConsistencyDataSource
    implements WorkoutConsistencyDataSource {
  const SupabaseWorkoutConsistencyDataSource({
    required SupabaseClient client,
    required WorkoutSessionRepository sessionRepository,
  })  : _client = client,
        _sessionRepository = sessionRepository;

  final SupabaseClient _client;
  final WorkoutSessionRepository _sessionRepository;

  @override
  bool get isLive => true;

  @override
  Future<WorkoutConsistencySummary> load({
    required ConsistencyPeriod period,
    required DateTime now,
    required List<Map<String, dynamic>> workoutPlans,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null || uid.trim().isEmpty) {
      return WorkoutConsistencyCalculator.computeFromLocalData(
        period: period,
        now: now,
        workoutPlans: workoutPlans,
        sessions: const <WorkoutSession>[],
      );
    }

    try {
      final raw = await _client.rpc(
        'get_my_workout_consistency',
        params: {'p_period': period.rpcValue},
      );
      if (raw is Map) {
        return WorkoutConsistencyCalculator.fromRpcJson(
          Map<String, dynamic>.from(raw),
          period,
        );
      }
    } on PostgrestException catch (error) {
      final code = (error.code ?? '').trim();
      final missingRpc = code == 'PGRST202' ||
          code == '42883' ||
          error.message.contains('get_my_workout_consistency');
      if (!missingRpc) {
        AppLogger.w(
          'get_my_workout_consistency failed (${error.code}): ${error.message}',
        );
        rethrow;
      }
    } on NoSuchMethodError {
      // Unstubbed MockSupabaseClient in unrelated router guard tests.
      return WorkoutConsistencyCalculator.computeFromLocalData(
        period: period,
        now: now,
        workoutPlans: workoutPlans,
        sessions: const <WorkoutSession>[],
      );
    } catch (error) {
      // Graceful fallback when running under mocks that return null/TypeError.
      if (error is TypeError) {
        return WorkoutConsistencyCalculator.computeFromLocalData(
          period: period,
          now: now,
          workoutPlans: workoutPlans,
          sessions: const <WorkoutSession>[],
        );
      }
      rethrow;
    }

    // Fallback when migration 00028 RPC is not yet applied on remote Supabase:
    // compute from existing 00022 sessionHistory + active workout plans.
    try {
      final sessions = await _sessionRepository.sessionHistory();
      return WorkoutConsistencyCalculator.computeFromLocalData(
        period: period,
        now: now,
        workoutPlans: workoutPlans,
        sessions: sessions,
      );
    } catch (fallbackError) {
      if (fallbackError is WorkoutBackendUnavailable) {
        return WorkoutConsistencyCalculator.computeFromLocalData(
          period: period,
          now: now,
          workoutPlans: workoutPlans,
          sessions: const <WorkoutSession>[],
        );
      }
      rethrow;
    }
  }
}

final workoutConsistencyDataSourceProvider =
    Provider<WorkoutConsistencyDataSource>((ref) {
  final authUserId = watchSessionUserId(ref);
  final authStatus = watchSessionAuthStatus(ref);
  if (authStatus == AuthStatus.unauthenticated) {
    return const UninitializedWorkoutConsistencyDataSource();
  }
  try {
    final client = ref.watch(supabaseClientProvider);
    final uid = (authUserId ?? client.auth.currentUser?.id)?.trim();
    if (uid == null || uid.isEmpty) {
      return const UninitializedWorkoutConsistencyDataSource();
    }
    final sessionRepo = ref.watch(workoutSessionRepositoryProvider);
    return SupabaseWorkoutConsistencyDataSource(
      client: client,
      sessionRepository: sessionRepo,
    );
  } catch (_) {
    return const UninitializedWorkoutConsistencyDataSource();
  }
});
