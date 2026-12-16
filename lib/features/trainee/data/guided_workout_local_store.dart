import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';

/// Persistence contract for an in-progress local guided workout snapshot.
abstract interface class GuidedWorkoutLocalStore {
  Future<GuidedWorkoutState?> load(String traineeId);
  Future<void> save(String traineeId, GuidedWorkoutState state);
  Future<void> clear(String traineeId);
}

class HiveGuidedWorkoutLocalStore implements GuidedWorkoutLocalStore {
  const HiveGuidedWorkoutLocalStore(this._box);

  final Box<String> _box;

  String _key(String traineeId) => 'guided_workout_v1_$traineeId';

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async {
    final key = _key(traineeId);
    final raw = _box.get(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return GuidedWorkoutState.decode(raw);
    } on FormatException {
      await _box.delete(key);
      return null;
    } on TypeError {
      await _box.delete(key);
      return null;
    }
  }

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    await _box.put(_key(traineeId), state.encode());
  }

  @override
  Future<void> clear(String traineeId) async {
    await _box.delete(_key(traineeId));
  }
}

enum GuidedWorkoutSaveOutcome {
  saved,
  notSavedBackendUnavailable,
}

/// Sink for submitting a finished guided workout once backend persistence exists.
abstract interface class GuidedWorkoutResultSink {
  Future<GuidedWorkoutSaveOutcome> submit(GuidedWorkoutState finished);
}

/// Local-only sink used until the `workout_sessions` backend RPCs are deployed.
///
/// Performs zero Supabase calls and honestly reports
/// [GuidedWorkoutSaveOutcome.notSavedBackendUnavailable]. A future backend
/// adapter backed by `WorkoutSessionRepository` can be plugged in here.
class LocalOnlyGuidedWorkoutResultSink implements GuidedWorkoutResultSink {
  const LocalOnlyGuidedWorkoutResultSink();

  @override
  Future<GuidedWorkoutSaveOutcome> submit(GuidedWorkoutState finished) async =>
      GuidedWorkoutSaveOutcome.notSavedBackendUnavailable;
}

class InMemoryGuidedWorkoutLocalStore implements GuidedWorkoutLocalStore {
  final Map<String, GuidedWorkoutState> _store = {};

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async => _store[traineeId];

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    _store[traineeId] = state;
  }

  @override
  Future<void> clear(String traineeId) async {
    _store.remove(traineeId);
  }
}

final guidedWorkoutLocalStoreProvider = Provider<GuidedWorkoutLocalStore>((
  ref,
) {
  if (Hive.isBoxOpen(AppConstants.authBox)) {
    return HiveGuidedWorkoutLocalStore(Hive.box<String>(AppConstants.authBox));
  }
  return InMemoryGuidedWorkoutLocalStore();
});

final guidedWorkoutResultSinkProvider = Provider<GuidedWorkoutResultSink>(
  (ref) => const LocalOnlyGuidedWorkoutResultSink(),
);

final guidedWorkoutClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final restEndedFeedbackProvider = Provider<Future<void> Function()>(
  (ref) => HapticFeedback.vibrate,
);
