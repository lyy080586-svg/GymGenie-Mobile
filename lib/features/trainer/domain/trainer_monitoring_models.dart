/// GymGenie — Trainer Performance & Progress Photos Domain Models
///
/// Mirrors GymGenie-Web's `PerformanceReportsPage` and `ProgressPhotosPage`
/// data contracts and pure calculation logic so numbers match identically.
library;

import 'dart:math' as math;

/// Lightweight summary of a trainee actively linked to the signed-in trainer.
class AssignedTraineeSummary {
  const AssignedTraineeSummary({
    required this.id,
    required this.fullName,
    this.email = '',
    this.avatarUrl,
    this.isActive = true,
  });

  final String id;
  final String fullName;
  final String email;
  final String? avatarUrl;
  final bool isActive;

  factory AssignedTraineeSummary.fromMap(Map<String, dynamic> map) {
    final rawName = (map['full_name'] as String?)?.trim() ?? '';
    final rawEmail = (map['email'] as String?)?.trim() ?? '';
    final rawAvatar = (map['avatar_url'] as String?)?.trim();
    return AssignedTraineeSummary(
      id: (map['id'] as String?)?.trim() ?? '',
      fullName: rawName.isNotEmpty ? rawName : rawEmail,
      email: rawEmail,
      avatarUrl: (rawAvatar == null || rawAvatar.isEmpty) ? null : rawAvatar,
      isActive: map['is_active'] != false,
    );
  }
}

class PerformanceSessionSet {
  const PerformanceSessionSet({
    required this.id,
    required this.setNumber,
    this.targetRepetitions,
    this.actualRepetitions,
    this.weightKg,
    required this.isCompleted,
    this.createdAt,
  });

  final String id;
  final int setNumber;
  final int? targetRepetitions;
  final int? actualRepetitions;
  final double? weightKg;
  final bool isCompleted;
  final DateTime? createdAt;

  int get effectiveReps => math.max(0, actualRepetitions ?? targetRepetitions ?? 0);

  factory PerformanceSessionSet.fromMap(Map<String, dynamic> map) {
    return PerformanceSessionSet(
      id: '${map['id'] ?? ''}',
      setNumber: _safeInt(map['set_number']),
      targetRepetitions: _nullableInt(map['target_repetitions']),
      actualRepetitions: _nullableInt(map['actual_repetitions']),
      weightKg: _nullableDouble(map['weight_kg']),
      isCompleted: map['is_completed'] == true,
      createdAt: _parseDate(map['created_at']),
    );
  }
}

class PerformanceSessionExercise {
  const PerformanceSessionExercise({
    required this.id,
    this.exerciseId,
    this.workoutPlanExerciseId,
    required this.name,
    required this.status,
    required this.prescribedSets,
    required this.prescribedRepetitions,
    required this.completedSets,
    required this.completedReps,
    this.incompleteReason,
    this.skipReason,
    required this.sortOrder,
    required this.sets,
  });

  final String id;
  final String? exerciseId;
  final String? workoutPlanExerciseId;
  final String name;
  final String status; // 'completed' | 'incomplete' | 'skipped'
  final int prescribedSets;
  final int prescribedRepetitions;
  final int completedSets;
  final int completedReps;
  final String? incompleteReason;
  final String? skipReason;
  final int sortOrder;
  final List<PerformanceSessionSet> sets;

  List<PerformanceSessionSet> get completedSetLogs =>
      sets.where((s) => s.isCompleted).toList(growable: false);

  factory PerformanceSessionExercise.fromMap(Map<String, dynamic> map) {
    final rawSets = (map['sets'] as List? ?? const [])
        .whereType<Map>()
        .map((s) => PerformanceSessionSet.fromMap(Map<String, dynamic>.from(s)))
        .toList()
      ..sort((a, b) => a.setNumber.compareTo(b.setNumber));

    return PerformanceSessionExercise(
      id: '${map['id'] ?? ''}',
      exerciseId: map['exercise_id'] as String?,
      workoutPlanExerciseId: map['workout_plan_exercise_id'] as String?,
      name: ((map['name'] as String?)?.trim().isNotEmpty == true)
          ? (map['name'] as String).trim()
          : '',
      status: (map['status'] as String?)?.trim() ?? 'incomplete',
      prescribedSets: _safeInt(map['prescribed_sets']),
      prescribedRepetitions: _safeInt(map['prescribed_repetitions']),
      completedSets: _safeInt(map['completed_sets']),
      completedReps: _safeInt(map['completed_reps']),
      incompleteReason: _nullableTrimmed(map['incomplete_reason']),
      skipReason: _nullableTrimmed(map['skip_reason']),
      sortOrder: _safeInt(map['sort_order']),
      sets: rawSets,
    );
  }
}

class PerformanceRecentSession {
  const PerformanceRecentSession({
    required this.id,
    this.workoutPlanId,
    this.workoutDayId,
    this.planName,
    this.dayName,
    required this.status,
    required this.startedAt,
    this.endedAt,
    this.completedAt,
    required this.durationSeconds,
    required this.setsPlanned,
    required this.setsCompleted,
    required this.exercisesPlanned,
    required this.exercisesCompleted,
    required this.repsCompleted,
    required this.exercises,
  });

  final String id;
  final String? workoutPlanId;
  final String? workoutDayId;
  final String? planName;
  final String? dayName;
  final String status; // 'completed' | 'abandoned'
  final DateTime startedAt;
  final DateTime? endedAt;
  final DateTime? completedAt;
  final int durationSeconds;
  final int setsPlanned;
  final int setsCompleted;
  final int exercisesPlanned;
  final int exercisesCompleted;
  final int repsCompleted;
  final List<PerformanceSessionExercise> exercises;

  bool get isCompleted => status == 'completed';

  factory PerformanceRecentSession.fromMap(Map<String, dynamic> map) {
    final rawExercises = (map['exercises'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (e) =>
              PerformanceSessionExercise.fromMap(Map<String, dynamic>.from(e)),
        )
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    return PerformanceRecentSession(
      id: '${map['id'] ?? ''}',
      workoutPlanId: map['workout_plan_id'] as String?,
      workoutDayId: map['workout_day_id'] as String?,
      planName: _nullableTrimmed(map['plan_name']),
      dayName: _nullableTrimmed(map['day_name']),
      status: (map['status'] as String?) == 'completed'
          ? 'completed'
          : 'abandoned',
      startedAt: _parseDate(map['started_at']) ?? DateTime.now(),
      endedAt: _parseDate(map['ended_at']),
      completedAt: _parseDate(map['completed_at']),
      durationSeconds: _safeInt(map['duration_seconds']),
      setsPlanned: _safeInt(map['sets_planned']),
      setsCompleted: _safeInt(map['sets_completed']),
      exercisesPlanned: _safeInt(map['exercises_planned']),
      exercisesCompleted: _safeInt(map['exercises_completed']),
      repsCompleted: _safeInt(map['reps_completed']),
      exercises: rawExercises,
    );
  }
}

class ExecutionBreakdown {
  const ExecutionBreakdown({
    this.completed = 0,
    this.partial = 0,
    this.missed = 0,
    this.completedExercises = 0,
    this.incompleteExercises = 0,
    this.skippedExercises = 0,
  });

  final int completed;
  final int partial;
  final int missed;
  final int completedExercises;
  final int incompleteExercises;
  final int skippedExercises;

  factory ExecutionBreakdown.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const ExecutionBreakdown();
    return ExecutionBreakdown(
      completed: _safeInt(map['completed']),
      partial: _safeInt(map['partial']),
      missed: _safeInt(map['missed']),
      completedExercises: _safeInt(map['completed_exercises']),
      incompleteExercises: _safeInt(map['incomplete_exercises']),
      skippedExercises: _safeInt(map['skipped_exercises']),
    );
  }
}

class MonthlyAdherencePoint {
  const MonthlyAdherencePoint({
    required this.month,
    required this.year,
    required this.adherencePercentage,
    this.totalSessions = 0,
    this.completedExercises = 0,
    this.incompleteExercises = 0,
    this.skippedExercises = 0,
  });

  final int month; // 1..12
  final int year;
  final double adherencePercentage;
  final int totalSessions;
  final int completedExercises;
  final int incompleteExercises;
  final int skippedExercises;

  factory MonthlyAdherencePoint.fromMap(Map<String, dynamic> map) {
    return MonthlyAdherencePoint(
      month: _safeInt(map['month']).clamp(1, 12),
      year: _safeInt(map['year']),
      adherencePercentage: _safeDouble(map['adherence_percentage']).clamp(0, 100),
      totalSessions: _safeInt(map['total_sessions']),
      completedExercises: _safeInt(map['completed_exercises']),
      incompleteExercises: _safeInt(map['incomplete_exercises']),
      skippedExercises: _safeInt(map['skipped_exercises']),
    );
  }
}

class TrainerPerformanceReport {
  const TrainerPerformanceReport({
    required this.traineeId,
    required this.windowDays,
    required this.year,
    this.completedSessions = 0,
    this.abandonedSessions = 0,
    this.totalFinalizedSessions = 0,
    this.scheduledSessions = 0,
    this.missedSessions = 0,
    this.adherenceRate = 0,
    this.exerciseAdherenceRate = 0,
    this.totalSets = 0,
    this.totalReps = 0,
    this.executionBreakdown = const ExecutionBreakdown(),
    this.recentSessions = const [],
    this.monthlySummaries = const [],
  });

  final String traineeId;
  final int windowDays;
  final int year;
  final int completedSessions;
  final int abandonedSessions;
  final int totalFinalizedSessions;
  final int scheduledSessions;
  final int missedSessions;
  final double adherenceRate;
  final double exerciseAdherenceRate;
  final int totalSets;
  final int totalReps;
  final ExecutionBreakdown executionBreakdown;
  final List<PerformanceRecentSession> recentSessions;
  final List<MonthlyAdherencePoint> monthlySummaries;

  int get roundedAdherenceRate => adherenceRate.isFinite
      ? adherenceRate.round().clamp(0, 100)
      : 0;

  bool get hasAnyActivity =>
      completedSessions > 0 ||
      abandonedSessions > 0 ||
      totalSets > 0 ||
      recentSessions.isNotEmpty ||
      monthlySummaries.isNotEmpty;

  factory TrainerPerformanceReport.empty(String traineeId, {int? year}) {
    return TrainerPerformanceReport(
      traineeId: traineeId,
      windowDays: 30,
      year: year ?? DateTime.now().year,
    );
  }
}

enum BreakdownSliceKind {
  completed,
  partialOrIncomplete,
  missedOrSkipped,
}

class BreakdownDonutSlice {
  const BreakdownDonutSlice({
    required this.kind,
    required this.labelKey,
    required this.value,
    required this.percentage,
  });

  final BreakdownSliceKind kind;
  final String labelKey;
  final int value;
  final double percentage;
}

class BreakdownDonutModel {
  const BreakdownDonutModel({
    required this.useSessionBreakdown,
    required this.slices,
    required this.total,
  });

  final bool useSessionBreakdown;
  final List<BreakdownDonutSlice> slices;
  final int total;

  bool get isEmpty => total <= 0;
}

/// Pure unit-testable calculator mirroring GymGenie-Web's `workoutService.ts`
/// and `PerformanceReportsPage.tsx`.
abstract final class TrainerPerformanceCalculator {
  static TrainerPerformanceReport fromRpcMap(
    Map<String, dynamic> map, {
    required String fallbackTraineeId,
    int fallbackDays = 30,
    int? fallbackYear,
  }) {
    final rawBreakdown = map['execution_breakdown'];
    final breakdown = ExecutionBreakdown.fromMap(
      rawBreakdown is Map ? Map<String, dynamic>.from(rawBreakdown) : null,
    );

    final recentSessions = (map['recent_sessions'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (item) =>
              PerformanceRecentSession.fromMap(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);

    final monthlySummaries = (map['monthly_summaries'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (item) =>
              MonthlyAdherencePoint.fromMap(Map<String, dynamic>.from(item)),
        )
        .toList()
      ..sort((a, b) => a.month.compareTo(b.month));

    return TrainerPerformanceReport(
      traineeId: (map['trainee_id'] as String?) ?? fallbackTraineeId,
      windowDays: _safeInt(map['window_days'], fallback: fallbackDays),
      year: _safeInt(map['year'], fallback: fallbackYear ?? DateTime.now().year),
      completedSessions: _safeInt(map['completed_sessions']),
      abandonedSessions: _safeInt(map['abandoned_sessions']),
      totalFinalizedSessions: _safeInt(map['total_finalized_sessions']),
      scheduledSessions: _safeInt(map['scheduled_sessions']),
      missedSessions: _safeInt(map['missed_sessions']),
      adherenceRate: _safeDouble(map['adherence_rate']).clamp(0, 100),
      exerciseAdherenceRate:
          _safeDouble(map['exercise_adherence_rate']).clamp(0, 100),
      totalSets: _safeInt(map['total_sets']),
      totalReps: _safeInt(map['total_reps']),
      executionBreakdown: breakdown,
      recentSessions: recentSessions,
      monthlySummaries: monthlySummaries,
    );
  }

  /// Client-side fallback aggregation matching Web's `workoutService.ts:557-725`
  /// when migration `00027` (`get_trainee_workout_performance`) is not deployed.
  static TrainerPerformanceReport aggregateFromRawTables({
    required String traineeId,
    required int days,
    required int year,
    required List<Map<String, dynamic>> rawSessions,
    required List<Map<String, dynamic>> rawSummaries,
    required List<Map<String, dynamic>> rawActivePlans,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final today = DateTime(referenceNow.year, referenceNow.month, referenceNow.day);

    // 1. Scheduled workout days over the last `days` local dates.
    var scheduledSessions = 0;
    for (var offset = 0; offset < days; offset++) {
      final date = today.subtract(Duration(days: offset));
      // Postgres / JS day_of_week uses 0 = Sunday .. 6 = Saturday.
      final dow = date.weekday % 7;
      final isoDate = _formatIsoDate(date);
      for (final plan in rawActivePlans) {
        final startDate = _nullableTrimmed(plan['start_date']);
        final endDate = _nullableTrimmed(plan['end_date']);
        if (startDate != null && startDate.compareTo(isoDate) > 0) continue;
        if (endDate != null && endDate.compareTo(isoDate) < 0) continue;
        final workoutDays = (plan['workout_days'] as List? ?? const [])
            .whereType<Map>();
        for (final wd in workoutDays) {
          if (_safeInt(wd['day_of_week'], fallback: -1) == dow) {
            scheduledSessions++;
          }
        }
      }
    }

    var completedSessions = 0;
    var abandonedSessions = 0;
    var completedExercises = 0;
    var incompleteExercises = 0;
    var skippedExercises = 0;
    var totalSets = 0;
    var totalReps = 0;

    final recentSessions = <PerformanceRecentSession>[];

    for (final session in rawSessions) {
      final rawStatus = session['status'] as String?;
      final status = (rawStatus == 'completed' ||
              (rawStatus == null && session['completed_at'] != null))
          ? 'completed'
          : 'abandoned';
      if (status == 'completed') {
        completedSessions++;
      } else {
        abandonedSessions++;
      }

      final sortedLogs = (session['exercise_logs'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
        ..sort(
          (a, b) => _safeInt(a['sort_order']).compareTo(_safeInt(b['sort_order'])),
        );

      var sessionSetsPlanned = 0;
      var sessionSetsCompleted = 0;
      var sessionExercisesCompleted = 0;
      var sessionRepsCompleted = 0;
      final exercises = <PerformanceSessionExercise>[];

      for (final el in sortedLogs) {
        final exStatus = (el['status'] as String?) ?? 'incomplete';
        if (exStatus == 'completed') {
          completedExercises++;
          sessionExercisesCompleted++;
        } else if (exStatus == 'skipped') {
          skippedExercises++;
        } else {
          incompleteExercises++;
        }

        final sortedSets = (el['set_logs'] as List? ?? const [])
            .whereType<Map>()
            .map((s) => PerformanceSessionSet.fromMap(Map<String, dynamic>.from(s)))
            .toList()
          ..sort((a, b) => a.setNumber.compareTo(b.setNumber));

        final doneSets = sortedSets.where((s) => s.isCompleted).toList();
        var doneReps = 0;
        for (final s in doneSets) {
          doneReps += s.effectiveReps;
        }

        final prescribedSets = _safeInt(el['prescribed_sets']);
        final planned = prescribedSets > 0 ? prescribedSets : sortedSets.length;

        sessionSetsPlanned += planned;
        sessionSetsCompleted += doneSets.length;
        sessionRepsCompleted += doneReps;
        totalSets += doneSets.length;
        totalReps += doneReps;

        final nestedExercise = el['exercise'];
        final exerciseName = (nestedExercise is Map
                ? _nullableTrimmed(nestedExercise['name'])
                : null) ??
            _nullableTrimmed(el['exercise_name_snapshot']) ??
            '';

        exercises.add(
          PerformanceSessionExercise(
            id: '${el['id'] ?? ''}',
            exerciseId: el['exercise_id'] as String?,
            workoutPlanExerciseId: el['workout_plan_exercise_id'] as String?,
            name: exerciseName,
            status: exStatus,
            prescribedSets: planned,
            prescribedRepetitions: _safeInt(el['prescribed_repetitions']),
            completedSets: doneSets.length,
            completedReps: doneReps,
            incompleteReason: _nullableTrimmed(el['incomplete_reason']),
            skipReason: _nullableTrimmed(el['skip_reason']),
            sortOrder: _safeInt(el['sort_order']),
            sets: sortedSets,
          ),
        );
      }

      final startedAt = _parseDate(session['started_at']) ??
          _parseDate(session['created_at']) ??
          referenceNow;
      final endedAt = _parseDate(session['ended_at']) ??
          _parseDate(session['completed_at']);
      final endForDuration = endedAt ?? startedAt;
      final durationSeconds =
          math.max(0, endForDuration.difference(startedAt).inSeconds);

      recentSessions.add(
        PerformanceRecentSession(
          id: '${session['id'] ?? ''}',
          workoutPlanId: session['workout_plan_id'] as String?,
          workoutDayId: session['workout_day_id'] as String?,
          planName: _nullableTrimmed(session['plan_name_snapshot']),
          dayName: _nullableTrimmed(session['day_name_snapshot']),
          status: status,
          startedAt: startedAt,
          endedAt: endedAt,
          completedAt: _parseDate(session['completed_at']),
          durationSeconds: durationSeconds,
          setsPlanned: sessionSetsPlanned,
          setsCompleted: sessionSetsCompleted,
          exercisesPlanned: exercises.length,
          exercisesCompleted: sessionExercisesCompleted,
          repsCompleted: sessionRepsCompleted,
          exercises: exercises,
        ),
      );
    }

    final totalFinalized = completedSessions + abandonedSessions;
    final missedSessions = math.max(0, scheduledSessions - totalFinalized);
    final totalExercises =
        completedExercises + incompleteExercises + skippedExercises;
    final exerciseAdherence = totalExercises > 0
        ? ((completedExercises / totalExercises) * 1000).round() / 10.0
        : 0.0;
    final adherenceRate = scheduledSessions > 0
        ? math.min(
            100.0,
            ((completedSessions / scheduledSessions) * 1000).round() / 10.0,
          )
        : exerciseAdherence;

    final monthlySummaries = rawSummaries
        .map(MonthlyAdherencePoint.fromMap)
        .toList()
      ..sort((a, b) => a.month.compareTo(b.month));

    return TrainerPerformanceReport(
      traineeId: traineeId,
      windowDays: days,
      year: year,
      completedSessions: completedSessions,
      abandonedSessions: abandonedSessions,
      totalFinalizedSessions: totalFinalized,
      scheduledSessions: scheduledSessions,
      missedSessions: missedSessions,
      adherenceRate: adherenceRate,
      exerciseAdherenceRate: exerciseAdherence,
      totalSets: totalSets,
      totalReps: totalReps,
      executionBreakdown: ExecutionBreakdown(
        completed: completedSessions,
        partial: abandonedSessions,
        missed: missedSessions,
        completedExercises: completedExercises,
        incompleteExercises: incompleteExercises,
        skippedExercises: skippedExercises,
      ),
      recentSessions: recentSessions,
      monthlySummaries: monthlySummaries,
    );
  }

  /// Mirrors Web's `PerformanceReportsPage.tsx:115-150` donut data logic:
  /// prefers session-level breakdown (Completed / Partial / Missed) when
  /// scheduled sessions exist, otherwise exercise-level (Completed / Incomplete
  /// / Skipped exercises).
  static BreakdownDonutModel buildDonut(TrainerPerformanceReport report) {
    final useSessions = report.scheduledSessions > 0;
    final b = report.executionBreakdown;
    final rawEntries = useSessions
        ? [
            (
              BreakdownSliceKind.completed,
              'Completed sessions',
              b.completed,
            ),
            (
              BreakdownSliceKind.partialOrIncomplete,
              'Partial sessions',
              b.partial,
            ),
            (
              BreakdownSliceKind.missedOrSkipped,
              'Missed sessions',
              b.missed,
            ),
          ]
        : [
            (
              BreakdownSliceKind.completed,
              'Completed exercises',
              b.completedExercises,
            ),
            (
              BreakdownSliceKind.partialOrIncomplete,
              'Incomplete exercises',
              b.incompleteExercises,
            ),
            (
              BreakdownSliceKind.missedOrSkipped,
              'Skipped exercises',
              b.skippedExercises,
            ),
          ];

    final total = rawEntries.fold<int>(0, (sum, e) => sum + math.max(0, e.$3));
    final slices = rawEntries
        .map(
          (e) => BreakdownDonutSlice(
            kind: e.$1,
            labelKey: e.$2,
            value: math.max(0, e.$3),
            percentage: total > 0 ? (math.max(0, e.$3) / total) * 100.0 : 0.0,
          ),
        )
        .toList(growable: false);

    return BreakdownDonutModel(
      useSessionBreakdown: useSessions,
      slices: slices,
      total: total,
    );
  }

  /// Mirrors Web's `formatDuration` (`< 1 min` or `{minutes} min`).
  static int durationWholeMinutes(int durationSeconds) {
    final safeSeconds = math.max(0, durationSeconds);
    return safeSeconds ~/ 60;
  }
}

/// Single progress photo row + ephemeral short-lived signed URL (never cached
/// persistently).
class TrainerProgressPhotoItem {
  const TrainerProgressPhotoItem({
    required this.id,
    required this.traineeId,
    required this.storagePath,
    required this.slot,
    this.takenAt,
    this.signedUrl,
  });

  final String id;
  final String traineeId;
  final String storagePath;
  final String slot; // 'before' | 'after'
  final DateTime? takenAt;
  final String? signedUrl;

  TrainerProgressPhotoItem copyWith({String? signedUrl}) =>
      TrainerProgressPhotoItem(
        id: id,
        traineeId: traineeId,
        storagePath: storagePath,
        slot: slot,
        takenAt: takenAt,
        signedUrl: signedUrl ?? this.signedUrl,
      );
}

class TrainerProgressPhotoPair {
  const TrainerProgressPhotoPair({
    this.before,
    this.after,
  });

  static const empty = TrainerProgressPhotoPair();

  final TrainerProgressPhotoItem? before;
  final TrainerProgressPhotoItem? after;

  bool get hasAny => before != null || after != null;
  bool get hasBoth => before != null && after != null;
}

/// Pure mapper mirroring GymGenie-Web's `progressPhotoService.ts:16-43`.
abstract final class TrainerProgressPhotoMapper {
  static bool isValidStoragePath(String? path) {
    final clean = path?.trim() ?? '';
    return clean.isNotEmpty && !clean.contains('..') && !clean.contains('//');
  }

  static TrainerProgressPhotoPair mapRowsToSlots(
    List<Map<String, dynamic>> rows,
  ) {
    if (rows.isEmpty) return TrainerProgressPhotoPair.empty;

    final hasExplicitSlots = rows.every(
      (r) => r['slot'] == 'before' || r['slot'] == 'after',
    );

    if (hasExplicitSlots) {
      TrainerProgressPhotoItem? before;
      TrainerProgressPhotoItem? after;
      for (final row in rows) {
        final item = _fromRow(row, fallbackSlot: row['slot'] as String);
        if (item == null) continue;
        if (item.slot == 'before' && before == null) before = item;
        if (item.slot == 'after' && after == null) after = item;
      }
      if (before == null && after != null && rows.length == 1) {
        return TrainerProgressPhotoPair(
          before: TrainerProgressPhotoItem(
            id: after.id,
            traineeId: after.traineeId,
            storagePath: after.storagePath,
            slot: 'before',
            takenAt: after.takenAt,
          ),
        );
      }
      return TrainerProgressPhotoPair(before: before, after: after);
    }

    // Legacy pre-00028 fallback: sort chronologically (oldest = before, newest = after, max 2).
    final sorted = [...rows]..sort((a, b) {
        final tA = _rowTimestamp(a)?.millisecondsSinceEpoch ?? 0;
        final tB = _rowTimestamp(b)?.millisecondsSinceEpoch ?? 0;
        return tA.compareTo(tB);
      });
    final capped = sorted.length > 2 ? sorted.sublist(sorted.length - 2) : sorted;
    if (capped.length == 1) {
      return TrainerProgressPhotoPair(
        before: _fromRow(capped[0], fallbackSlot: 'before'),
      );
    }
    return TrainerProgressPhotoPair(
      before: _fromRow(capped[0], fallbackSlot: 'before'),
      after: _fromRow(capped[1], fallbackSlot: 'after'),
    );
  }

  static TrainerProgressPhotoItem? _fromRow(
    Map<String, dynamic> row, {
    required String fallbackSlot,
  }) {
    final path = (row['storage_path'] as String?)?.trim() ?? '';
    if (path.isEmpty) return null;
    return TrainerProgressPhotoItem(
      id: '${row['id'] ?? ''}',
      traineeId: (row['trainee_id'] as String?)?.trim() ?? '',
      storagePath: path,
      slot: fallbackSlot,
      takenAt: _rowTimestamp(row),
    );
  }

  static DateTime? _rowTimestamp(Map<String, dynamic> row) {
    return _parseDate(row['taken_at']) ??
        _parseDate(row['uploaded_at']) ??
        _parseDate(row['created_at']);
  }
}

int _safeInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.round() : fallback;
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

int? _nullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.round() : null;
  if (value is String) return int.tryParse(value.trim());
  return null;
}

double _safeDouble(dynamic value, {double fallback = 0}) {
  if (value == null) return fallback;
  if (value is num) return value.isFinite ? value.toDouble() : fallback;
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return (parsed != null && parsed.isFinite) ? parsed : fallback;
  }
  return fallback;
}

double? _nullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.isFinite ? value.toDouble() : null;
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value.trim());
  }
  return null;
}

String? _nullableTrimmed(dynamic value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String _formatIsoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
