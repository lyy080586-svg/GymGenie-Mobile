library;

import 'package:equatable/equatable.dart';

enum WorkoutGoal {
  muscleGain,
  fatLoss,
  strength,
}

enum WorkoutLevel {
  beginner,
  intermediate,
  advanced,
}

class RepRange extends Equatable {
  const RepRange({
    required this.min,
    required this.max,
  });

  final int min;
  final int max;

  @override
  List<Object?> get props => [min, max];
}

class WorkoutExercise extends Equatable {
  const WorkoutExercise({
    required this.name,
    required this.sets,
    required this.reps,
    required this.restTimeSeconds,
  });

  final String name;
  final int sets;
  final RepRange reps;
  final int restTimeSeconds;

  @override
  List<Object?> get props => [name, sets, reps, restTimeSeconds];
}

class WorkoutDay extends Equatable {
  const WorkoutDay({
    required this.name,
    required this.exercises,
  });

  final String name;
  final List<WorkoutExercise> exercises;

  @override
  List<Object?> get props => [name, exercises];
}

class WorkoutPlan extends Equatable {
  const WorkoutPlan({
    required this.goal,
    required this.level,
    required this.routine,
  });

  final WorkoutGoal goal;
  final WorkoutLevel level;
  final List<WorkoutDay> routine;

  @override
  List<Object?> get props => [goal, level, routine];
}
