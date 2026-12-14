import 'dart:convert';

enum WorkoutSessionStatus { inProgress, completed, abandoned }

enum WorkoutExerciseStatus { completed, skipped, incomplete }

enum WorkoutStartOutcome { created, activeSessionExists }

class WorkoutPlanSelection {
  const WorkoutPlanSelection({
    required this.planId,
    required this.planName,
    required this.dayId,
    required this.dayName,
    required this.dayOfWeek,
    required this.exercises,
  });

  final String planId;
  final String planName;
  final String dayId;
  final String dayName;
  final int? dayOfWeek;
  final List<WorkoutExercisePrescription> exercises;

  factory WorkoutPlanSelection.fromRows(
    Map<String, dynamic> plan,
    Map<String, dynamic> day,
  ) {
    final exercises = List<Map<String, dynamic>>.from(
      day['workout_plan_exercises'] as List? ?? const [],
    )..sort(_sortRows);
    return WorkoutPlanSelection(
      planId: '${plan['id'] ?? ''}',
      planName: '${plan['name'] ?? ''}',
      dayId: '${day['id'] ?? ''}',
      dayName: '${day['name'] ?? ''}',
      dayOfWeek: (day['day_of_week'] as num?)?.toInt(),
      exercises: exercises
          .map(WorkoutExercisePrescription.fromPlanRow)
          .toList(growable: false),
    );
  }
}

int _sortRows(Map<String, dynamic> a, Map<String, dynamic> b) =>
    ((a['sort_order'] as num?)?.toInt() ?? 0)
        .compareTo((b['sort_order'] as num?)?.toInt() ?? 0);

class WorkoutExercisePrescription {
  const WorkoutExercisePrescription({
    required this.planExerciseId,
    required this.exerciseId,
    required this.name,
    required this.order,
    required this.sets,
    required this.repetitions,
    this.notes,
    this.description,
    this.imageUrl,
    this.videoUrl,
  });

  final String planExerciseId;
  final String exerciseId;
  final String name;
  final int order;
  final int sets;
  final int repetitions;
  final String? notes;
  final String? description;
  final String? imageUrl;
  final String? videoUrl;

  factory WorkoutExercisePrescription.fromPlanRow(Map<String, dynamic> row) {
    final exercise = row['exercise'];
    return WorkoutExercisePrescription(
      planExerciseId: '${row['id'] ?? ''}',
      exerciseId: '${row['exercise_id'] ?? ''}',
      name: exercise is Map ? '${exercise['name'] ?? ''}' : '',
      order: (row['sort_order'] as num?)?.toInt() ?? 0,
      sets: (row['sets'] as num?)?.toInt() ?? 0,
      repetitions: (row['repetitions'] as num?)?.toInt() ?? 0,
      notes: row['notes'] as String?,
      description: exercise is Map ? exercise['description'] as String? : null,
      imageUrl: exercise is Map ? exercise['image_url'] as String? : null,
      videoUrl: exercise is Map ? exercise['video_url'] as String? : null,
    );
  }
}

class WorkoutSetPerformance {
  const WorkoutSetPerformance({
    required this.setNumber,
    required this.targetRepetitions,
    this.actualRepetitions,
    this.weightKg,
    this.completed = false,
  });

  final int setNumber;
  final int targetRepetitions;
  final int? actualRepetitions;
  final double? weightKg;
  final bool completed;

  bool get isValid =>
      setNumber > 0 &&
      targetRepetitions > 0 &&
      (actualRepetitions == null || actualRepetitions! >= 0) &&
      (weightKg == null || (weightKg!.isFinite && weightKg! >= 0));

  WorkoutSetPerformance copyWith({
    int? actualRepetitions,
    double? weightKg,
    bool? completed,
  }) =>
      WorkoutSetPerformance(
        setNumber: setNumber,
        targetRepetitions: targetRepetitions,
        actualRepetitions: actualRepetitions ?? this.actualRepetitions,
        weightKg: weightKg ?? this.weightKg,
        completed: completed ?? this.completed,
      );
}

class WorkoutSessionExercise {
  const WorkoutSessionExercise({
    required this.id,
    required this.prescription,
    required this.status,
    required this.sets,
    this.incompleteReason,
    this.skipReason,
  });

  final String id;
  final WorkoutExercisePrescription prescription;
  final WorkoutExerciseStatus? status;
  final List<WorkoutSetPerformance> sets;
  final String? incompleteReason;
  final String? skipReason;

  WorkoutSessionExercise copyWith({
    WorkoutExerciseStatus? status,
    List<WorkoutSetPerformance>? sets,
    String? incompleteReason,
    String? skipReason,
  }) =>
      WorkoutSessionExercise(
        id: id,
        prescription: prescription,
        status: status ?? this.status,
        sets: sets ?? this.sets,
        incompleteReason: incompleteReason ?? this.incompleteReason,
        skipReason: skipReason ?? this.skipReason,
      );
}

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.plan,
    required this.startedAt,
    required this.status,
    required this.exercises,
    this.endedAt,
  });

  final String id;
  final WorkoutPlanSelection plan;
  final DateTime startedAt;
  final DateTime? endedAt;
  final WorkoutSessionStatus status;
  final List<WorkoutSessionExercise> exercises;

  Duration? get duration =>
      endedAt?.difference(startedAt) ??
      (status == WorkoutSessionStatus.inProgress
          ? DateTime.now().difference(startedAt)
          : null);

  WorkoutSession copyWith({
    WorkoutSessionStatus? status,
    DateTime? endedAt,
    List<WorkoutSessionExercise>? exercises,
  }) =>
      WorkoutSession(
        id: id,
        plan: plan,
        startedAt: startedAt,
        endedAt: endedAt ?? this.endedAt,
        status: status ?? this.status,
        exercises: exercises ?? this.exercises,
      );
}

class WorkoutStartResult {
  const WorkoutStartResult({required this.outcome, required this.session});
  final WorkoutStartOutcome outcome;
  final WorkoutSession session;
}

class WorkoutRestTimerState {
  const WorkoutRestTimerState({this.deadlineUtc, this.pausedMilliseconds});

  final DateTime? deadlineUtc;
  final int? pausedMilliseconds;

  bool get isRunning => deadlineUtc != null;
  bool get isPaused => pausedMilliseconds != null;

  Duration get remaining {
    if (pausedMilliseconds case final milliseconds?) {
      return Duration(milliseconds: milliseconds.clamp(0, 86400000));
    }
    if (deadlineUtc case final deadline?) {
      final value = deadline.difference(DateTime.now().toUtc());
      return value.isNegative ? Duration.zero : value;
    }
    return Duration.zero;
  }

  String encode() => jsonEncode({
        'deadlineUtc': deadlineUtc?.toIso8601String(),
        'pausedMilliseconds': pausedMilliseconds,
      });

  factory WorkoutRestTimerState.decode(String encoded) {
    final value = jsonDecode(encoded) as Map<String, dynamic>;
    return WorkoutRestTimerState(
      deadlineUtc: DateTime.tryParse('${value['deadlineUtc'] ?? ''}')?.toUtc(),
      pausedMilliseconds: (value['pausedMilliseconds'] as num?)?.toInt(),
    );
  }
}

class WorkoutStartValidation {
  const WorkoutStartValidation._();

  static String? validatePlan(WorkoutPlanSelection selection) {
    if (selection.planId.isEmpty || selection.dayId.isEmpty) {
      return 'missingPlan';
    }
    if (selection.exercises.isEmpty) return 'emptyWorkout';
    for (final exercise in selection.exercises) {
      if (exercise.planExerciseId.isEmpty ||
          exercise.exerciseId.isEmpty ||
          exercise.name.trim().isEmpty ||
          exercise.sets <= 0 ||
          exercise.repetitions <= 0) {
        return 'invalidExercise';
      }
    }
    return null;
  }

  static String? validateExerciseStatus(
    WorkoutExerciseStatus status,
    String? reason,
  ) {
    if (status == WorkoutExerciseStatus.incomplete &&
        (reason == null || reason.trim().isEmpty)) {
      return 'incompleteReasonRequired';
    }
    return null;
  }
}
