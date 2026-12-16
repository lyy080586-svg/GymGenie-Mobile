import 'package:flutter/foundation.dart';

import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

/// Period filter for the trainee Home screen "My consistency" section.
enum ConsistencyPeriod {
  week,
  month;

  String get rpcValue => switch (this) {
        ConsistencyPeriod.week => 'week',
        ConsistencyPeriod.month => 'month',
      };
}

/// Compact summary of one finalized workout session in the selected period.
@immutable
class ConsistencySessionItem {
  const ConsistencySessionItem({
    required this.id,
    required this.planName,
    required this.dayName,
    required this.status,
    required this.startedAt,
    required this.durationSeconds,
    required this.setsCompleted,
    required this.setsPlanned,
    required this.repsCompleted,
  });

  final String id;
  final String planName;
  final String dayName;
  final WorkoutSessionStatus status;
  final DateTime startedAt;
  final int durationSeconds;
  final int setsCompleted;
  final int setsPlanned;
  final int repsCompleted;

  String get displayTitle {
    if (dayName.trim().isNotEmpty) return dayName.trim();
    if (planName.trim().isNotEmpty) return planName.trim();
    return '';
  }

  factory ConsistencySessionItem.fromJson(Map<String, dynamic> json) {
    final rawStatus = '${json['status'] ?? 'completed'}'.trim().toLowerCase();
    final status = rawStatus == 'abandoned'
        ? WorkoutSessionStatus.abandoned
        : WorkoutSessionStatus.completed;

    return ConsistencySessionItem(
      id: '${json['id'] ?? ''}',
      planName: '${json['plan_name'] ?? ''}'.trim(),
      dayName: '${json['day_name'] ?? ''}'.trim(),
      status: status,
      startedAt: DateTime.tryParse('${json['started_at'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      durationSeconds:
          ((json['duration_seconds'] as num?)?.toInt() ?? 0).clamp(0, 864000),
      setsCompleted:
          ((json['sets_completed'] as num?)?.toInt() ?? 0).clamp(0, 99999),
      setsPlanned:
          ((json['sets_planned'] as num?)?.toInt() ?? 0).clamp(0, 99999),
      repsCompleted:
          ((json['reps_completed'] as num?)?.toInt() ?? 0).clamp(0, 999999),
    );
  }
}

/// Aggregated workout adherence metrics for the selected week or month.
@immutable
class WorkoutConsistencySummary {
  const WorkoutConsistencySummary({
    required this.period,
    required this.completedWorkouts,
    required this.partialWorkouts,
    required this.scheduledWorkouts,
    required this.adherencePercentage,
    required this.totalSets,
    required this.totalReps,
    required this.currentStreak,
    required this.totalTrainingSeconds,
    required this.sessions,
  });

  final ConsistencyPeriod period;
  final int completedWorkouts;
  final int partialWorkouts;
  final int scheduledWorkouts;
  final double adherencePercentage;
  final int totalSets;
  final int totalReps;
  final int currentStreak;
  final int totalTrainingSeconds;
  final List<ConsistencySessionItem> sessions;

  bool get hasSessions => sessions.isNotEmpty;

  double get adherenceRatio => (adherencePercentage / 100.0).clamp(0.0, 1.0);

  factory WorkoutConsistencySummary.empty(ConsistencyPeriod period) {
    return WorkoutConsistencySummary(
      period: period,
      completedWorkouts: 0,
      partialWorkouts: 0,
      scheduledWorkouts: 0,
      adherencePercentage: 0,
      totalSets: 0,
      totalReps: 0,
      currentStreak: 0,
      totalTrainingSeconds: 0,
      sessions: const [],
    );
  }
}

/// Pure, unit-testable helper for workout consistency calculations & RPC parsing.
///
/// Week start day matches the app's existing `DaySelector` and PostgreSQL
/// `EXTRACT(DOW)` convention: Sunday (`0`) through Saturday (`6`).
abstract final class WorkoutConsistencyCalculator {
  /// Returns the Sunday 00:00 local calendar date starting [now]'s week.
  static DateTime startOfWeek(DateTime now) {
    final day = DateTime(now.year, now.month, now.day);
    return day.subtract(Duration(days: day.weekday % 7));
  }

  /// Returns the Saturday local calendar date ending [now]'s week.
  static DateTime endOfWeek(DateTime now) =>
      startOfWeek(now).add(const Duration(days: 6));

  /// Returns the 1st of [now]'s local calendar month.
  static DateTime startOfMonth(DateTime now) => DateTime(now.year, now.month, 1);

  /// Returns the last day of [now]'s local calendar month.
  static DateTime endOfMonth(DateTime now) =>
      DateTime(now.year, now.month + 1, 0);

  /// Parses the JSONB payload returned by `public.get_my_workout_consistency`.
  static WorkoutConsistencySummary fromRpcJson(
    Map<String, dynamic> json,
    ConsistencyPeriod period,
  ) {
    final rawSessions = json['sessions'] as List? ?? const [];
    final sessions = rawSessions
        .whereType<Map>()
        .map(
          (row) => ConsistencySessionItem.fromJson(
            Map<String, dynamic>.from(row),
          ),
        )
        .toList(growable: false);

    return WorkoutConsistencySummary(
      period: period,
      completedWorkouts:
          ((json['completed_workouts'] as num?)?.toInt() ?? 0).clamp(0, 9999),
      partialWorkouts:
          ((json['partial_workouts'] as num?)?.toInt() ?? 0).clamp(0, 9999),
      scheduledWorkouts:
          ((json['scheduled_workouts'] as num?)?.toInt() ?? 0).clamp(0, 9999),
      adherencePercentage:
          ((json['adherence_percentage'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 100.0),
      totalSets: ((json['total_sets'] as num?)?.toInt() ?? 0).clamp(0, 999999),
      totalReps: ((json['total_reps'] as num?)?.toInt() ?? 0).clamp(0, 9999999),
      currentStreak:
          ((json['current_streak'] as num?)?.toInt() ?? 0).clamp(0, 9999),
      totalTrainingSeconds:
          ((json['total_training_seconds'] as num?)?.toInt() ?? 0)
              .clamp(0, 99999999),
      sessions: sessions,
    );
  }

  /// Client-side calculation matching `get_my_workout_consistency` (used when
  /// migration 00028 is not yet deployed or for unit testing).
  static WorkoutConsistencySummary computeFromLocalData({
    required ConsistencyPeriod period,
    required DateTime now,
    required List<Map<String, dynamic>> workoutPlans,
    required List<WorkoutSession> sessions,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final periodStart =
        period == ConsistencyPeriod.week ? startOfWeek(today) : startOfMonth(today);
    final periodEnd =
        period == ConsistencyPeriod.week ? endOfWeek(today) : endOfMonth(today);

    final finalized = sessions
        .where(
          (s) =>
              s.status == WorkoutSessionStatus.completed ||
              s.status == WorkoutSessionStatus.abandoned,
        )
        .toList(growable: false);

    final periodSessions = finalized.where((s) {
      final local = s.startedAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      return !day.isBefore(periodStart) && !day.isAfter(periodEnd);
    }).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    var completedWorkouts = 0;
    var partialWorkouts = 0;
    var totalSets = 0;
    var totalReps = 0;
    var totalTrainingSeconds = 0;
    final items = <ConsistencySessionItem>[];

    for (final session in periodSessions) {
      if (session.status == WorkoutSessionStatus.completed) {
        completedWorkouts++;
      } else {
        partialWorkouts++;
      }

      final durationSeconds =
          (session.duration?.inSeconds ?? 0).clamp(0, 864000);
      totalTrainingSeconds += durationSeconds;

      var setsDone = 0;
      var setsPlanned = 0;
      var repsDone = 0;

      for (final exercise in session.exercises) {
        final prescribed = exercise.prescription.sets > 0
            ? exercise.prescription.sets
            : exercise.sets.length;
        setsPlanned += prescribed;

        for (final set in exercise.sets) {
          if (set.completed) {
            setsDone++;
            repsDone +=
                (set.actualRepetitions ?? set.targetRepetitions).clamp(0, 9999);
          }
        }
      }

      totalSets += setsDone;
      totalReps += repsDone;

      items.add(
        ConsistencySessionItem(
          id: session.id,
          planName: session.plan.planName,
          dayName: session.plan.dayName,
          status: session.status,
          startedAt: session.startedAt,
          durationSeconds: durationSeconds,
          setsCompleted: setsDone,
          setsPlanned: setsPlanned,
          repsCompleted: repsDone,
        ),
      );
    }

    final scheduledWorkouts =
        countScheduledWorkouts(workoutPlans, periodStart, periodEnd);

    final double adherencePercentage;
    if (scheduledWorkouts > 0) {
      adherencePercentage = ((completedWorkouts / scheduledWorkouts) * 100.0)
          .clamp(0.0, 100.0);
    } else if (completedWorkouts > 0) {
      adherencePercentage = 100.0;
    } else {
      adherencePercentage = 0.0;
    }

    final streak = computeCurrentStreak(
      workoutPlans: workoutPlans,
      sessions: finalized,
      today: today,
    );

    return WorkoutConsistencySummary(
      period: period,
      completedWorkouts: completedWorkouts,
      partialWorkouts: partialWorkouts,
      scheduledWorkouts: scheduledWorkouts,
      adherencePercentage:
          double.parse(adherencePercentage.toStringAsFixed(1)),
      totalSets: totalSets,
      totalReps: totalReps,
      currentStreak: streak,
      totalTrainingSeconds: totalTrainingSeconds,
      sessions: items,
    );
  }

  /// Counts scheduled workout days across `[start, end]` inclusive from active
  /// plans matching each calendar day's `weekday % 7`.
  static int countScheduledWorkouts(
    List<Map<String, dynamic>> workoutPlans,
    DateTime start,
    DateTime end,
  ) {
    var count = 0;
    for (var day = start;
        !day.isAfter(end);
        day = day.add(const Duration(days: 1))) {
      final dow = day.weekday % 7;
      final seenDayIds = <String>{};
      var fallbackCount = 0;
      for (final plan in workoutPlans) {
        if (!_isPlanActiveOnDate(plan, day)) continue;
        final days = List<Map<String, dynamic>>.from(
          plan['workout_days'] as List? ?? const [],
        );
        for (final wd in days) {
          if ((wd['day_of_week'] as num?)?.toInt() != dow) continue;
          final dayId = '${wd['id'] ?? ''}'.trim();
          if (dayId.isNotEmpty) {
            seenDayIds.add(dayId);
          } else {
            fallbackCount++;
          }
        }
      }
      count += seenDayIds.length + fallbackCount;
    }
    return count;
  }

  /// Computes the trainee's current streak of consecutive scheduled workout
  /// days with a `completed` session up to [today].
  ///
  /// If [today] is scheduled and not yet completed, today does not break a
  /// streak from prior scheduled days.
  static int computeCurrentStreak({
    required List<Map<String, dynamic>> workoutPlans,
    required List<WorkoutSession> sessions,
    required DateTime today,
  }) {
    final completedDates = <DateTime>{};
    for (final session in sessions) {
      if (session.status != WorkoutSessionStatus.completed) continue;
      final local = session.startedAt.toLocal();
      completedDates.add(DateTime(local.year, local.month, local.day));
    }

    if (completedDates.isEmpty) return 0;

    final hasScheduledPlanDays = workoutPlans.any((plan) {
      if (plan['is_active'] == false) return false;
      final days = List<Map<String, dynamic>>.from(
        plan['workout_days'] as List? ?? const [],
      );
      return days.any((d) => d['day_of_week'] != null);
    });

    var streak = 0;
    for (var offset = 0; offset < 366; offset++) {
      final day = today.subtract(Duration(days: offset));
      final isScheduled = hasScheduledPlanDays
          ? countScheduledWorkouts(workoutPlans, day, day) > 0
          : true;

      if (!isScheduled) continue;

      if (completedDates.contains(day)) {
        streak++;
      } else if (offset == 0) {
        // Today still has time remaining; check prior scheduled days.
        continue;
      } else {
        break;
      }
    }

    return streak;
  }

  static bool _isPlanActiveOnDate(Map<String, dynamic> plan, DateTime day) {
    if (plan['is_active'] == false) return false;
    final start = DateTime.tryParse('${plan['start_date'] ?? ''}');
    final end = DateTime.tryParse('${plan['end_date'] ?? ''}');
    if (plan['start_date'] != null && start == null) return false;
    if (plan['end_date'] != null && end == null) return false;
    if (start != null &&
        day.isBefore(DateTime(start.year, start.month, start.day))) {
      return false;
    }
    if (end != null && day.isAfter(DateTime(end.year, end.month, end.day))) {
      return false;
    }
    return true;
  }
}
