import 'dart:math' as math;

import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

/// Pure deterministic state machine for the guided workout flow.
///
/// Every time-dependent transition accepts an explicit [DateTime] argument so
/// timers stay deadline-based and 100% testable with a fake clock.
class GuidedWorkoutEngine {
  const GuidedWorkoutEngine._();

  /// Formats [localDateTime] as `yyyy-MM-dd` using its local year/month/day.
  static String formatLocalDate(DateTime localDateTime) {
    final y = localDateTime.year.toString().padLeft(4, '0');
    final m = localDateTime.month.toString().padLeft(2, '0');
    final d = localDateTime.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Creates the initial state for [selection], or `null` when the plan/day ID
  /// is missing or no exercise has prescribed sets (> 0).
  static GuidedWorkoutState? start(
    WorkoutPlanSelection selection, {
    required DateTime nowUtc,
    required DateTime nowLocal,
    String? sessionId,
  }) {
    if (selection.planId.trim().isEmpty || selection.dayId.trim().isEmpty) {
      return null;
    }

    final exercises = selection.exercises
        .map(GuidedExercise.fromPrescription)
        .toList(growable: false);
    final firstRunnable = exercises.indexWhere((e) => e.isRunnable);
    if (firstRunnable < 0) return null;

    return GuidedWorkoutState(
      planId: selection.planId.trim(),
      planName: selection.planName.trim(),
      dayId: selection.dayId.trim(),
      dayName: selection.dayName.trim(),
      localDate: formatLocalDate(nowLocal),
      startedAtUtc: nowUtc.toUtc(),
      exercises: exercises,
      completedSets: List<int>.filled(exercises.length, 0),
      currentExercise: firstRunnable,
      phase: GuidedPhase.performing,
      sessionId: sessionId,
    );
  }

  /// Returns the next exercise index to perform after the current set/rest:
  /// - current exercise if it still has remaining sets
  /// - otherwise the next runnable unfinished exercise after current, wrapping
  ///   around to earlier unfinished exercises
  /// - `null` when all runnable exercises are done
  static int? nextTargetIndex(GuidedWorkoutState state) {
    final current = state.currentExercise;
    if (current >= 0 &&
        current < state.exercises.length &&
        state.exercises[current].isRunnable &&
        !state.isExerciseDone(current)) {
      return current;
    }

    final count = state.exercises.length;
    for (var offset = 1; offset < count; offset++) {
      final candidate = (current + offset) % count;
      if (state.exercises[candidate].isRunnable &&
          !state.isExerciseDone(candidate)) {
        return candidate;
      }
    }
    return null;
  }

  /// Completes the current set. Transitions to [GuidedPhase.summary] without
  /// rest when all sets are done, or to [GuidedPhase.resting] otherwise.
  static GuidedWorkoutState completeSet(
    GuidedWorkoutState state,
    DateTime nowUtc, {
    int? actualReps,
    double? weightKg,
    String? setLogId,
  }) {
    if (state.phase != GuidedPhase.performing || state.isFinalized) {
      return state;
    }
    final idx = state.currentExercise;
    if (idx < 0 || idx >= state.exercises.length) return state;
    final exercise = state.exercises[idx];
    if (!exercise.isRunnable || state.isExerciseDone(idx)) return state;

    final utc = nowUtc.toUtc();
    final updatedCounts = List<int>.from(state.completedSets);
    updatedCounts[idx] = updatedCounts[idx] + 1;

    final effectiveReps = actualReps ?? exercise.targetReps;
    final updatedLog = [
      ...state.log,
      CompletedSetRef(
        exerciseIndex: idx,
        setNumber: updatedCounts[idx],
        completedAtUtc: utc,
        actualReps: effectiveReps,
        weightKg: weightKg,
        setLogId: setLogId,
      ),
    ];

    final intermediate = state.copyWith(
      completedSets: List<int>.unmodifiable(updatedCounts),
      log: List<CompletedSetRef>.unmodifiable(updatedLog),
    );

    if (intermediate.allDone) {
      return intermediate.copyWith(
        phase: GuidedPhase.summary,
        clearRestDeadline: true,
        restTotalSeconds: 0,
        endedEarly: false,
        endedAtUtc: utc,
      );
    }

    final restSeconds = exercise.restSeconds;
    return intermediate.copyWith(
      phase: GuidedPhase.resting,
      restTotalSeconds: restSeconds,
      restDeadlineUtc: utc.add(Duration(seconds: restSeconds)),
    );
  }

  /// Remaining rest time derived strictly from [GuidedWorkoutState.restDeadlineUtc].
  static Duration restRemaining(GuidedWorkoutState state, DateTime nowUtc) {
    if (state.phase != GuidedPhase.resting || state.restDeadlineUtc == null) {
      return Duration.zero;
    }
    final diff = state.restDeadlineUtc!.difference(nowUtc.toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Ends the active rest period (via skip or natural deadline expiry) and
  /// advances immediately to the next set or next unfinished exercise.
  static GuidedWorkoutState endRest(GuidedWorkoutState state) {
    if (state.phase != GuidedPhase.resting) return state;
    final nextIdx = nextTargetIndex(state);
    if (nextIdx == null) {
      return state.copyWith(
        phase: GuidedPhase.summary,
        clearRestDeadline: true,
        restTotalSeconds: 0,
        endedEarly: false,
      );
    }
    return state.copyWith(
      phase: GuidedPhase.performing,
      currentExercise: nextIdx,
      clearRestDeadline: true,
      restTotalSeconds: 0,
    );
  }

  /// Advances out of rest if [nowUtc] has reached or passed the rest deadline.
  static ({GuidedWorkoutState state, bool advanced}) reconcile(
    GuidedWorkoutState state,
    DateTime nowUtc,
  ) {
    if (state.phase == GuidedPhase.resting &&
        state.restDeadlineUtc != null &&
        !nowUtc.toUtc().isBefore(state.restDeadlineUtc!)) {
      return (state: endRest(state), advanced: true);
    }
    return (state: state, advanced: false);
  }

  /// Adjusts remaining rest by [deltaSeconds] (e.g., +30 or -30), clamped to
  /// `[0, kMaxRestSeconds]`. Reaching 0 ends rest immediately.
  static GuidedWorkoutState adjustRest(
    GuidedWorkoutState state,
    DateTime nowUtc,
    int deltaSeconds,
  ) {
    if (state.phase != GuidedPhase.resting || state.restDeadlineUtc == null) {
      return state;
    }
    final utc = nowUtc.toUtc();
    final remaining = restRemaining(state, utc);
    final adjustedMs = (remaining.inMilliseconds + deltaSeconds * 1000)
        .clamp(0, kMaxRestSeconds * 1000);
    if (adjustedMs <= 0) {
      return endRest(state);
    }
    final newRemaining = Duration(milliseconds: adjustedMs);
    final newTotal = math.max(
      state.restTotalSeconds,
      (adjustedMs / 1000).ceil(),
    );
    return state.copyWith(
      restDeadlineUtc: utc.add(newRemaining),
      restTotalSeconds: newTotal,
    );
  }

  /// Undoes the most recently completed set from any non-finalized phase
  /// (including the pre-save summary review).
  ///
  /// Once [GuidedWorkoutState.isFinalized] is true, the saved session is
  /// immutable and Undo is a no-op.
  static GuidedWorkoutState undoLastSet(GuidedWorkoutState state) {
    if (state.log.isEmpty || state.isFinalized) return state;
    final last = state.log.last;
    final updatedLog = state.log.sublist(0, state.log.length - 1);
    final updatedCounts = List<int>.from(state.completedSets);
    updatedCounts[last.exerciseIndex] =
        math.max(0, updatedCounts[last.exerciseIndex] - 1);

    return state.copyWith(
      completedSets: List<int>.unmodifiable(updatedCounts),
      currentExercise: last.exerciseIndex,
      phase: GuidedPhase.performing,
      clearRestDeadline: true,
      restTotalSeconds: 0,
      log: List<CompletedSetRef>.unmodifiable(updatedLog),
      endedEarly: false,
      clearEndedAt: true,
    );
  }

  /// Jumps directly to another runnable, unfinished exercise.
  static GuidedWorkoutState jumpTo(GuidedWorkoutState state, int index) {
    if (state.phase == GuidedPhase.summary || state.isFinalized) return state;
    if (index < 0 || index >= state.exercises.length) return state;
    if (!state.exercises[index].isRunnable || state.isExerciseDone(index)) {
      return state;
    }
    return state.copyWith(
      currentExercise: index,
      phase: GuidedPhase.performing,
      clearRestDeadline: true,
      restTotalSeconds: 0,
    );
  }

  /// Ends the workout immediately and transitions to the summary screen.
  static GuidedWorkoutState endWorkout(
    GuidedWorkoutState state,
    DateTime nowUtc, {
    bool finalize = false,
  }) {
    if (state.phase == GuidedPhase.summary) return state;
    return state.copyWith(
      phase: GuidedPhase.summary,
      endedEarly: !state.allDone,
      endedAtUtc: nowUtc.toUtc(),
      clearRestDeadline: true,
      restTotalSeconds: 0,
      isFinalized: finalize ? true : state.isFinalized,
    );
  }

  /// Locks the workout in a finalized summary state (after saving to backend).
  static GuidedWorkoutState finalize(
    GuidedWorkoutState state,
    DateTime nowUtc,
  ) {
    if (state.isFinalized) return state;
    return state.copyWith(
      phase: GuidedPhase.summary,
      isFinalized: true,
      endedAtUtc: state.endedAtUtc ?? nowUtc.toUtc(),
      clearRestDeadline: true,
      restTotalSeconds: 0,
    );
  }

  /// Returns whether [state] was started on the same local calendar day as [nowLocal].
  static bool isSameLocalDay(GuidedWorkoutState state, DateTime nowLocal) =>
      state.localDate == formatLocalDate(nowLocal);
}
