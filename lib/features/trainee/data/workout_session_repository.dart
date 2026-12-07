import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

class WorkoutBackendUnavailable implements Exception {
  const WorkoutBackendUnavailable();

  @override
  String toString() => 'Workout sessions are not available on this server yet.';
}

/// Contract for workout-session persistence. Implementations must derive the
/// trainee from the authenticated request, never from a presentation argument.
abstract interface class WorkoutSessionRepository {
  Future<WorkoutSession?> findActiveSession();

  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  });

  Future<WorkoutSession> saveSet({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  });

  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  });

  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  });
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  });
  Future<List<WorkoutSession>> sessionHistory();
}

/// Production adapter intentionally blocks session operations until the
/// reviewed RPCs and deployed authorization contract exist. It performs no
/// Supabase requests and never reports a simulated success.
class BackendBlockedWorkoutSessionRepository
    implements WorkoutSessionRepository {
  const BackendBlockedWorkoutSessionRepository();

  Never _blocked() => throw const WorkoutBackendUnavailable();

  @override
  Future<WorkoutSession?> findActiveSession() async => _blocked();

  @override
  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  }) async =>
      _blocked();

  @override
  Future<WorkoutSession> saveSet({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  }) async =>
      _blocked();

  @override
  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async =>
      _blocked();

  @override
  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  }) async =>
      _blocked();

  @override
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  }) async =>
      _blocked();

  @override
  Future<List<WorkoutSession>> sessionHistory() async => _blocked();
}

final workoutSessionRepositoryProvider = Provider<WorkoutSessionRepository>(
  (ref) => const BackendBlockedWorkoutSessionRepository(),
);
