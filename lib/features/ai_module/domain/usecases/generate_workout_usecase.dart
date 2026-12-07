library;

import 'package:gym_genie/features/ai_module/data/engines/workout_engine.dart';
import 'package:gym_genie/features/ai_module/domain/entities/workout_plan.dart';

class GenerateWorkoutUseCase {
  const GenerateWorkoutUseCase({
    required IWorkoutEngine workoutEngine,
  }) : _workoutEngine = workoutEngine;

  final IWorkoutEngine _workoutEngine;

  WorkoutPlan execute({
    WorkoutGoal? goal,
    WorkoutLevel? level,
  }) {
    final safeGoal = goal ?? WorkoutGoal.muscleGain;
    final safeLevel = level ?? WorkoutLevel.beginner;

    return _workoutEngine.generatePlan(
      goal: safeGoal,
      level: safeLevel,
    );
  }
}
