import 'dart:convert';
import 'dart:math' as math;

import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

/// Default rest duration between sets in seconds.
///
/// The deployed `public.workout_plan_exercises` schema (migration 00001,
/// unchanged through 00018) has no rest-time column, so 120 seconds is used.
const int kDefaultRestSeconds = 120;

/// Maximum allowed rest duration after user adjustments (+30s).
const int kMaxRestSeconds = 600;

/// Step size in seconds for rest timer +/- adjustments.
const int kRestAdjustStepSeconds = 30;

/// Version of the local JSON snapshot format stored in Hive.
const int kGuidedSchemaVersion = 1;

enum GuidedPhase {
  performing,
  resting,
  summary,
}

/// Immutable exercise entry inside a guided workout session.
class GuidedExercise {
  const GuidedExercise({
    required this.planExerciseId,
    required this.exerciseId,
    required this.name,
    required this.sets,
    required this.restSeconds,
    this.targetReps,
    this.notes,
    this.description,
    this.imageUrl,
    this.videoUrl,
  });

  final String planExerciseId;
  final String exerciseId;
  final String name;
  final int sets;

  /// Target repetitions per set, or `null` when missing / non-positive.
  final int? targetReps;

  /// Rest duration in seconds after each set.
  /// Defaults to [kDefaultRestSeconds] because the database schema has no rest column.
  final int restSeconds;

  final String? notes;
  final String? description;
  final String? imageUrl;
  final String? videoUrl;

  bool get isRunnable => sets > 0;

  factory GuidedExercise.fromPrescription(WorkoutExercisePrescription p) {
    return GuidedExercise(
      planExerciseId: p.planExerciseId,
      exerciseId: p.exerciseId,
      name: p.name.trim(),
      sets: math.max(p.sets, 0),
      targetReps: p.repetitions > 0 ? p.repetitions : null,
      // Schema (`workout_plan_exercises`) has no rest field; default to 120s.
      restSeconds: kDefaultRestSeconds,
      notes: p.notes?.trim().isNotEmpty == true ? p.notes!.trim() : null,
      description: p.description?.trim().isNotEmpty == true
          ? p.description!.trim()
          : null,
      imageUrl: p.imageUrl,
      videoUrl: p.videoUrl,
    );
  }

  Map<String, dynamic> toJson() => {
        'planExerciseId': planExerciseId,
        'exerciseId': exerciseId,
        'name': name,
        'sets': sets,
        'targetReps': targetReps,
        'restSeconds': restSeconds,
        'notes': notes,
        'description': description,
        'imageUrl': imageUrl,
        'videoUrl': videoUrl,
      };

  factory GuidedExercise.fromJson(Map<String, dynamic> json) {
    final sets = (json['sets'] as num?)?.toInt();
    final restSeconds = (json['restSeconds'] as num?)?.toInt();
    if (sets == null || sets < 0 || restSeconds == null || restSeconds <= 0) {
      throw const FormatException('Invalid GuidedExercise numeric fields');
    }
    final rawTargetReps = (json['targetReps'] as num?)?.toInt();
    return GuidedExercise(
      planExerciseId: json['planExerciseId'] as String? ?? '',
      exerciseId: json['exerciseId'] as String? ?? '',
      name: (json['name'] as String? ?? '').trim(),
      sets: sets,
      targetReps:
          rawTargetReps != null && rawTargetReps > 0 ? rawTargetReps : null,
      restSeconds: restSeconds,
      notes: json['notes'] as String?,
      description: json['description'] as String?,
      imageUrl: json['imageUrl'] as String?,
      videoUrl: json['videoUrl'] as String?,
    );
  }
}

/// Record of a completed set for undo ordering, summary statistics, and sync.
class CompletedSetRef {
  const CompletedSetRef({
    required this.exerciseIndex,
    required this.setNumber,
    required this.completedAtUtc,
    this.actualReps,
    this.weightKg,
    this.setLogId,
  });

  final int exerciseIndex;
  final int setNumber;
  final DateTime completedAtUtc;
  final int? actualReps;
  final double? weightKg;
  final String? setLogId;

  Map<String, dynamic> toJson() => {
        'exerciseIndex': exerciseIndex,
        'setNumber': setNumber,
        'completedAtUtc': completedAtUtc.toUtc().toIso8601String(),
        if (actualReps != null) 'actualReps': actualReps,
        if (weightKg != null) 'weightKg': weightKg,
        if (setLogId != null) 'setLogId': setLogId,
      };

  factory CompletedSetRef.fromJson(Map<String, dynamic> json) {
    final exerciseIndex = (json['exerciseIndex'] as num?)?.toInt();
    final setNumber = (json['setNumber'] as num?)?.toInt();
    final completedAtRaw = json['completedAtUtc'] as String?;
    final completedAt =
        completedAtRaw == null ? null : DateTime.tryParse(completedAtRaw);
    if (exerciseIndex == null ||
        exerciseIndex < 0 ||
        setNumber == null ||
        setNumber <= 0 ||
        completedAt == null) {
      throw const FormatException('Invalid CompletedSetRef');
    }
    return CompletedSetRef(
      exerciseIndex: exerciseIndex,
      setNumber: setNumber,
      completedAtUtc: completedAt.toUtc(),
      actualReps: (json['actualReps'] as num?)?.toInt(),
      weightKg: (json['weightKg'] as num?)?.toDouble(),
      setLogId: json['setLogId'] as String?,
    );
  }
}

/// Complete immutable snapshot of an in-progress or finished guided workout.
class GuidedWorkoutState {
  const GuidedWorkoutState({
    required this.planId,
    required this.planName,
    required this.dayId,
    required this.dayName,
    required this.localDate,
    required this.startedAtUtc,
    required this.exercises,
    required this.completedSets,
    required this.currentExercise,
    required this.phase,
    this.restDeadlineUtc,
    this.restTotalSeconds = 0,
    this.log = const [],
    this.endedEarly = false,
    this.endedAtUtc,
    this.sessionId,
    this.isFinalized = false,
    this.hasServerSessionStarted = false,
    this.recoveredFromKill = false,
  });

  final String planId;
  final String planName;
  final String dayId;
  final String dayName;

  /// Local calendar date (`yyyy-MM-dd`) on which this workout started.
  final String localDate;

  final DateTime startedAtUtc;
  final List<GuidedExercise> exercises;

  /// Number of completed sets per exercise index (parallel to [exercises]).
  final List<int> completedSets;

  /// Index into [exercises] of the currently active exercise.
  final int currentExercise;

  final GuidedPhase phase;
  final DateTime? restDeadlineUtc;
  final int restTotalSeconds;
  final List<CompletedSetRef> log;
  final bool endedEarly;
  final DateTime? endedAtUtc;

  /// Client-generated UUIDv4 session ID used when backend persistence is active.
  final String? sessionId;

  /// True once the trainee has finalized/saved the session (`finish_workout_session`).
  /// Once finalized, Undo and further set edits are permanently locked out.
  final bool isFinalized;

  /// True once `start_workout_session` has been enqueued (on the first completed
  /// set) so 0-set workouts never create empty server rows.
  final bool hasServerSessionStarted;

  /// True when an interrupted `in_progress` session was auto-abandoned on app
  /// relaunch so the workout screen can show a recovery summary and offer to
  /// start fresh.
  final bool recoveredFromKill;

  /// Timestamp of the last completed set, or `null` when 0 sets were completed.
  DateTime? get lastCompletedSetAtUtc =>
      log.isEmpty ? null : log.last.completedAtUtc;

  /// Indices of exercises that have at least 1 prescribed set.
  List<int> get runnableIndices => [
        for (var i = 0; i < exercises.length; i++)
          if (exercises[i].isRunnable) i,
      ];

  /// 1-based ordinal position of [exerciseIndex] among runnable exercises.
  int runnablePosition(int exerciseIndex) {
    final pos = runnableIndices.indexOf(exerciseIndex);
    return pos >= 0 ? pos + 1 : 0;
  }

  /// Total prescribed sets across all runnable exercises.
  int get totalSets => runnableIndices.fold<int>(
        0,
        (sum, i) => sum + exercises[i].sets,
      );

  /// Total completed sets across all runnable exercises.
  int get completedSetCount => runnableIndices.fold<int>(
        0,
        (sum, i) => sum + completedSets[i],
      );

  bool isExerciseDone(int index) {
    if (index < 0 || index >= exercises.length) return false;
    final ex = exercises[index];
    return ex.isRunnable && completedSets[index] >= ex.sets;
  }

  int get completedExerciseCount =>
      runnableIndices.where(isExerciseDone).length;

  bool get allDone =>
      runnableIndices.isNotEmpty && runnableIndices.every(isExerciseDone);

  /// 1-based set number currently being performed for [currentExercise].
  int get currentSetNumber {
    if (currentExercise < 0 || currentExercise >= exercises.length) return 0;
    final ex = exercises[currentExercise];
    if (!ex.isRunnable) return 0;
    return (completedSets[currentExercise] + 1).clamp(1, ex.sets);
  }

  bool get canUndo => log.isNotEmpty && !isFinalized;

  GuidedWorkoutState copyWith({
    List<int>? completedSets,
    int? currentExercise,
    GuidedPhase? phase,
    DateTime? restDeadlineUtc,
    bool clearRestDeadline = false,
    int? restTotalSeconds,
    List<CompletedSetRef>? log,
    bool? endedEarly,
    DateTime? endedAtUtc,
    bool clearEndedAt = false,
    String? sessionId,
    bool? isFinalized,
    bool? hasServerSessionStarted,
    bool? recoveredFromKill,
  }) {
    return GuidedWorkoutState(
      planId: planId,
      planName: planName,
      dayId: dayId,
      dayName: dayName,
      localDate: localDate,
      startedAtUtc: startedAtUtc,
      exercises: exercises,
      completedSets: completedSets ?? this.completedSets,
      currentExercise: currentExercise ?? this.currentExercise,
      phase: phase ?? this.phase,
      restDeadlineUtc:
          clearRestDeadline ? null : (restDeadlineUtc ?? this.restDeadlineUtc),
      restTotalSeconds: restTotalSeconds ?? this.restTotalSeconds,
      log: log ?? this.log,
      endedEarly: endedEarly ?? this.endedEarly,
      endedAtUtc: clearEndedAt ? null : (endedAtUtc ?? this.endedAtUtc),
      sessionId: sessionId ?? this.sessionId,
      isFinalized: isFinalized ?? this.isFinalized,
      hasServerSessionStarted:
          hasServerSessionStarted ?? this.hasServerSessionStarted,
      recoveredFromKill: recoveredFromKill ?? this.recoveredFromKill,
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': kGuidedSchemaVersion,
        'planId': planId,
        'planName': planName,
        'dayId': dayId,
        'dayName': dayName,
        'localDate': localDate,
        'startedAtUtc': startedAtUtc.toUtc().toIso8601String(),
        'exercises': exercises.map((e) => e.toJson()).toList(growable: false),
        'completedSets': completedSets,
        'currentExercise': currentExercise,
        'phase': phase.name,
        'restDeadlineUtc': restDeadlineUtc?.toUtc().toIso8601String(),
        'restTotalSeconds': restTotalSeconds,
        'log': log.map((entry) => entry.toJson()).toList(growable: false),
        'endedEarly': endedEarly,
        'endedAtUtc': endedAtUtc?.toUtc().toIso8601String(),
        if (sessionId != null) 'sessionId': sessionId,
        'isFinalized': isFinalized,
        'hasServerSessionStarted': hasServerSessionStarted,
        'recoveredFromKill': recoveredFromKill,
      };

  String encode() => jsonEncode(toJson());

  factory GuidedWorkoutState.decode(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('GuidedWorkoutState root must be a JSON map');
    }
    return GuidedWorkoutState.fromJson(decoded);
  }

  factory GuidedWorkoutState.fromJson(Map<String, dynamic> json) {
    final version = (json['schemaVersion'] as num?)?.toInt();
    if (version != kGuidedSchemaVersion) {
      throw FormatException('Unsupported GuidedWorkoutState version: $version');
    }

    final planId = (json['planId'] as String? ?? '').trim();
    final dayId = (json['dayId'] as String? ?? '').trim();
    final localDate = (json['localDate'] as String? ?? '').trim();
    final startedAt = DateTime.tryParse(json['startedAtUtc'] as String? ?? '');
    if (planId.isEmpty ||
        dayId.isEmpty ||
        localDate.length != 10 ||
        startedAt == null) {
      throw const FormatException('Missing required GuidedWorkoutState fields');
    }

    final rawExercises = json['exercises'];
    final rawCompleted = json['completedSets'];
    if (rawExercises is! List ||
        rawCompleted is! List ||
        rawExercises.isEmpty ||
        rawCompleted.length != rawExercises.length) {
      throw const FormatException('Invalid exercises/completedSets arrays');
    }

    final exercises = rawExercises
        .map((e) => GuidedExercise.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(growable: false);
    final completedSets = rawCompleted.map((v) {
      final count = (v as num).toInt();
      if (count < 0) throw const FormatException('Negative completedSets');
      return count;
    }).toList(growable: false);

    final currentExercise = (json['currentExercise'] as num?)?.toInt();
    if (currentExercise == null ||
        currentExercise < 0 ||
        currentExercise >= exercises.length) {
      throw const FormatException('Invalid currentExercise index');
    }

    final phaseName = json['phase'] as String?;
    final phase = GuidedPhase.values.where((p) => p.name == phaseName).firstOrNull;
    if (phase == null) {
      throw FormatException('Invalid GuidedPhase: $phaseName');
    }

    final deadlineRaw = json['restDeadlineUtc'] as String?;
    final restDeadline =
        deadlineRaw == null ? null : DateTime.tryParse(deadlineRaw)?.toUtc();
    if (deadlineRaw != null && restDeadline == null) {
      throw const FormatException('Invalid restDeadlineUtc');
    }

    final endedAtRaw = json['endedAtUtc'] as String?;
    final endedAt =
        endedAtRaw == null ? null : DateTime.tryParse(endedAtRaw)?.toUtc();
    if (endedAtRaw != null && endedAt == null) {
      throw const FormatException('Invalid endedAtUtc');
    }

    final rawLog = json['log'] as List? ?? const [];
    final log = rawLog
        .map((e) =>
            CompletedSetRef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(growable: false);
    for (final entry in log) {
      if (entry.exerciseIndex >= exercises.length) {
        throw const FormatException('Log entry exerciseIndex out of bounds');
      }
    }

    return GuidedWorkoutState(
      planId: planId,
      planName: json['planName'] as String? ?? '',
      dayId: dayId,
      dayName: json['dayName'] as String? ?? '',
      localDate: localDate,
      startedAtUtc: startedAt.toUtc(),
      exercises: exercises,
      completedSets: completedSets,
      currentExercise: currentExercise,
      phase: phase,
      restDeadlineUtc: restDeadline,
      restTotalSeconds: (json['restTotalSeconds'] as num?)?.toInt() ?? 0,
      log: log,
      endedEarly: json['endedEarly'] == true,
      endedAtUtc: endedAt,
      sessionId: json['sessionId'] as String?,
      isFinalized: json['isFinalized'] == true,
      hasServerSessionStarted: json['hasServerSessionStarted'] == true,
      recoveredFromKill: json['recoveredFromKill'] == true,
    );
  }
}
