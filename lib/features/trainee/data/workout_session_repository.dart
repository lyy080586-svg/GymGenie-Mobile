import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';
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

/// Production adapter intentionally blocks session operations when workout
/// persistence is explicitly disabled via kill switch.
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

/// Read-only Supabase repository for trainee workout history backed by live
/// `00022` tables (`workout_sessions`, `workout_exercise_logs`,
/// `workout_set_logs`) via trainee `SELECT` RLS.
class SupabaseWorkoutSessionRepository implements WorkoutSessionRepository {
  const SupabaseWorkoutSessionRepository(this._client);

  final SupabaseClient _client;

  static const String _sessionSelect =
      'id,workout_plan_id,workout_day_id,plan_name_snapshot,day_name_snapshot,'
      'status,started_at,ended_at,completed_at,created_at,'
      'workout_exercise_logs(id,exercise_id,workout_plan_exercise_id,'
      'exercise_name_snapshot,prescribed_sets,prescribed_repetitions,status,'
      'skip_reason,incomplete_reason,sort_order,exercise:exercises(name),'
      'workout_set_logs(id,set_number,target_repetitions,actual_repetitions,'
      'weight_kg,is_completed))';

  Never _guidedOnly() => throw const WorkoutBackendUnavailable();

  @override
  Future<WorkoutSession?> findActiveSession() async => _guidedOnly();

  @override
  Future<WorkoutStartResult> startSession({
    required String requestId,
    required WorkoutPlanSelection plan,
  }) async =>
      _guidedOnly();

  @override
  Future<WorkoutSession> saveSet({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutSetPerformance set,
  }) async =>
      _guidedOnly();

  @override
  Future<WorkoutSession> setExerciseStatus({
    required String requestId,
    required String sessionId,
    required String exerciseSnapshotId,
    required WorkoutExerciseStatus status,
    String? reason,
  }) async =>
      _guidedOnly();

  @override
  Future<WorkoutSession> completeSession({
    required String requestId,
    required String sessionId,
  }) async =>
      _guidedOnly();

  @override
  Future<WorkoutSession> abandonSession({
    required String requestId,
    required String sessionId,
  }) async =>
      _guidedOnly();

  @override
  Future<List<WorkoutSession>> sessionHistory() async {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      return const [];
    }

    final rows = await _client
        .from('workout_sessions')
        .select(_sessionSelect)
        .eq('trainee_id', user.id)
        .inFilter('status', const ['completed', 'abandoned'])
        .order('started_at', ascending: false)
        .limit(50);

    return List<Map<String, dynamic>>.from(rows)
        .map(mapSessionRow)
        .toList(growable: false);
  }

  /// Maps a Supabase `workout_sessions` row (with nested exercise & set logs)
  /// into a domain [WorkoutSession].
  static WorkoutSession mapSessionRow(Map<String, dynamic> row) {
    final startedAt = DateTime.tryParse('${row['started_at'] ?? ''}')?.toUtc() ??
        DateTime.tryParse('${row['created_at'] ?? ''}')?.toUtc() ??
        DateTime.now().toUtc();
    final endedAt = DateTime.tryParse(
      '${row['ended_at'] ?? row['completed_at'] ?? ''}',
    )?.toUtc();
    final statusRaw = '${row['status'] ?? ''}'.trim().toLowerCase();
    final status = switch (statusRaw) {
      'completed' => WorkoutSessionStatus.completed,
      'abandoned' => WorkoutSessionStatus.abandoned,
      'in_progress' => WorkoutSessionStatus.inProgress,
      _ => row['completed_at'] != null
          ? WorkoutSessionStatus.completed
          : WorkoutSessionStatus.abandoned,
    };

    final rawExercises = List<Map<String, dynamic>>.from(
      row['workout_exercise_logs'] as List? ?? const [],
    )..sort(
        (a, b) => ((a['sort_order'] as num?)?.toInt() ?? 0)
            .compareTo((b['sort_order'] as num?)?.toInt() ?? 0),
      );

    final exercises = rawExercises.map((exRow) {
      final exJoin = exRow['exercise'];
      final joinedName =
          exJoin is Map ? '${exJoin['name'] ?? ''}'.trim() : '';
      final snapshotName = '${exRow['exercise_name_snapshot'] ?? ''}'.trim();
      final name = joinedName.isNotEmpty
          ? joinedName
          : (snapshotName.isNotEmpty ? snapshotName : 'Exercise');

      final rawSets = List<Map<String, dynamic>>.from(
        exRow['workout_set_logs'] as List? ?? const [],
      )..sort(
          (a, b) => ((a['set_number'] as num?)?.toInt() ?? 0)
              .compareTo((b['set_number'] as num?)?.toInt() ?? 0),
        );

      final sets = rawSets
          .map(
            (setRow) => WorkoutSetPerformance(
              setNumber: (setRow['set_number'] as num?)?.toInt() ?? 1,
              targetRepetitions:
                  (setRow['target_repetitions'] as num?)?.toInt() ?? 0,
              actualRepetitions:
                  (setRow['actual_repetitions'] as num?)?.toInt(),
              weightKg: (setRow['weight_kg'] as num?)?.toDouble(),
              completed: setRow['is_completed'] == true,
            ),
          )
          .toList(growable: false);

      final exStatusRaw = '${exRow['status'] ?? ''}'.trim().toLowerCase();
      final exStatus = switch (exStatusRaw) {
        'completed' => WorkoutExerciseStatus.completed,
        'skipped' => WorkoutExerciseStatus.skipped,
        'incomplete' => WorkoutExerciseStatus.incomplete,
        _ => null,
      };

      final prescribedSets = (exRow['prescribed_sets'] as num?)?.toInt() ?? 0;
      final prescribedReps =
          (exRow['prescribed_repetitions'] as num?)?.toInt() ?? 0;

      return WorkoutSessionExercise(
        id: '${exRow['id'] ?? ''}',
        prescription: WorkoutExercisePrescription(
          planExerciseId: '${exRow['workout_plan_exercise_id'] ?? ''}',
          exerciseId: '${exRow['exercise_id'] ?? ''}',
          name: name,
          order: (exRow['sort_order'] as num?)?.toInt() ?? 0,
          sets: prescribedSets > 0 ? prescribedSets : sets.length,
          repetitions: prescribedReps,
        ),
        status: exStatus,
        skipReason: exRow['skip_reason'] as String?,
        incompleteReason: exRow['incomplete_reason'] as String?,
        sets: sets,
      );
    }).toList(growable: false);

    final planName = '${row['plan_name_snapshot'] ?? ''}'.trim();
    final dayName = '${row['day_name_snapshot'] ?? ''}'.trim();

    return WorkoutSession(
      id: '${row['id'] ?? ''}',
      plan: WorkoutPlanSelection(
        planId: '${row['workout_plan_id'] ?? ''}',
        planName: planName.isNotEmpty
            ? planName
            : (dayName.isNotEmpty ? dayName : 'Workout'),
        dayId: '${row['workout_day_id'] ?? ''}',
        dayName: dayName,
        dayOfWeek: null,
        exercises: exercises.map((e) => e.prescription).toList(growable: false),
      ),
      startedAt: startedAt,
      endedAt: endedAt,
      status: status,
      exercises: exercises,
    );
  }
}

final workoutSessionRepositoryProvider = Provider<WorkoutSessionRepository>((
  ref,
) {
  watchSessionUserId(ref);
  final persistenceEnabled = ref.watch(workoutPersistenceEnabledProvider);
  if (!persistenceEnabled) {
    return const BackendBlockedWorkoutSessionRepository();
  }
  try {
    return SupabaseWorkoutSessionRepository(ref.watch(supabaseClientProvider));
  } catch (_) {
    return const BackendBlockedWorkoutSessionRepository();
  }
});
