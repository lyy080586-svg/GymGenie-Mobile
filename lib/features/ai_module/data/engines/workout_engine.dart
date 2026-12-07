library;

import 'package:gym_genie/features/ai_module/domain/entities/exercise.dart';
import 'package:gym_genie/features/ai_module/domain/entities/workout_plan.dart';

abstract class IWorkoutEngine {
  WorkoutPlan generatePlan({
    required WorkoutGoal goal,
    required WorkoutLevel level,
  });
}

class WorkoutEngineImpl implements IWorkoutEngine {
  const WorkoutEngineImpl();

  static const exerciseLibrary = <Exercise>[
    Exercise(name: 'Barbell Bench Press', muscleGroup: _chest),
    Exercise(name: 'Incline Dumbbell Press', muscleGroup: _chest),
    Exercise(name: 'Cable Chest Fly', muscleGroup: _chest),
    Exercise(name: 'Lat Pulldown', muscleGroup: _back),
    Exercise(name: 'Seated Cable Row', muscleGroup: _back),
    Exercise(name: 'Single-Arm Dumbbell Row', muscleGroup: _back),
    Exercise(name: 'Back Squat', muscleGroup: _legs),
    Exercise(name: 'Romanian Deadlift', muscleGroup: _legs),
    Exercise(name: 'Walking Lunges', muscleGroup: _legs),
    Exercise(name: 'Overhead Press', muscleGroup: _shoulders),
    Exercise(name: 'Lateral Raise', muscleGroup: _shoulders),
    Exercise(name: 'Rear Delt Fly', muscleGroup: _shoulders),
    Exercise(name: 'Triceps Pushdown', muscleGroup: _triceps),
    Exercise(name: 'Overhead Triceps Extension', muscleGroup: _triceps),
    Exercise(name: 'Close-Grip Bench Press', muscleGroup: _triceps),
    Exercise(name: 'Barbell Curl', muscleGroup: _biceps),
    Exercise(name: 'Hammer Curl', muscleGroup: _biceps),
    Exercise(name: 'Incline Dumbbell Curl', muscleGroup: _biceps),
  ];

  @override
  WorkoutPlan generatePlan({
    required WorkoutGoal goal,
    required WorkoutLevel level,
  }) {
    final prescription = _prescriptionFor(goal);

    return WorkoutPlan(
      goal: goal,
      level: level,
      routine: switch (level) {
        WorkoutLevel.beginner => _beginnerRoutine(prescription),
        WorkoutLevel.intermediate => _intermediateRoutine(prescription),
        WorkoutLevel.advanced => _advancedRoutine(prescription),
      },
    );
  }

  List<WorkoutDay> _beginnerRoutine(_WorkoutPrescription prescription) {
    const dayNames = ['Full Body A', 'Full Body B', 'Full Body C'];
    const muscleGroups = [_chest, _back, _legs, _shoulders];

    return List<WorkoutDay>.generate(dayNames.length, (dayIndex) {
      final exercises = muscleGroups
          .map((muscleGroup) => _exerciseAt(muscleGroup, dayIndex))
          .map((exercise) => _buildWorkoutExercise(exercise, prescription))
          .toList(growable: false);

      return WorkoutDay(
        name: dayNames[dayIndex],
        exercises: exercises,
      );
    }, growable: false);
  }

  List<WorkoutDay> _intermediateRoutine(_WorkoutPrescription prescription) => [
        WorkoutDay(
          name: 'Push Day',
          exercises: _buildWorkoutExercises(
            const [_chest, _shoulders, _triceps],
            prescription,
          ),
        ),
        WorkoutDay(
          name: 'Pull Day',
          exercises: _buildWorkoutExercises(
            const [_back, _biceps],
            prescription,
          ),
        ),
        WorkoutDay(
          name: 'Legs Day',
          exercises: _buildWorkoutExercises(
            const [_legs],
            prescription,
          ),
        ),
      ];

  List<WorkoutDay> _advancedRoutine(_WorkoutPrescription prescription) => [
        WorkoutDay(
          name: 'Chest Day',
          exercises: _buildWorkoutExercises(
            const [_chest],
            prescription,
          ),
        ),
        WorkoutDay(
          name: 'Back Day',
          exercises: _buildWorkoutExercises(
            const [_back],
            prescription,
          ),
        ),
        WorkoutDay(
          name: 'Legs Day',
          exercises: _buildWorkoutExercises(
            const [_legs],
            prescription,
          ),
        ),
        WorkoutDay(
          name: 'Shoulders Day',
          exercises: _buildWorkoutExercises(
            const [_shoulders],
            prescription,
          ),
        ),
        WorkoutDay(
          name: 'Arms Day',
          exercises: _buildWorkoutExercises(
            const [_biceps, _triceps],
            prescription,
          ),
        ),
      ];

  List<WorkoutExercise> _buildWorkoutExercises(
    List<String> muscleGroups,
    _WorkoutPrescription prescription,
  ) {
    return muscleGroups
        .expand(_exercisesFor)
        .map((exercise) => _buildWorkoutExercise(exercise, prescription))
        .toList(growable: false);
  }

  WorkoutExercise _buildWorkoutExercise(
    Exercise exercise,
    _WorkoutPrescription prescription,
  ) =>
      WorkoutExercise(
        name: exercise.name,
        sets: prescription.sets,
        reps: prescription.reps,
        restTimeSeconds: prescription.restTimeSeconds,
      );

  Exercise _exerciseAt(String muscleGroup, int index) {
    final exercises = _exercisesFor(muscleGroup);
    return exercises[index % exercises.length];
  }

  List<Exercise> _exercisesFor(String muscleGroup) => exerciseLibrary
      .where((exercise) => exercise.muscleGroup == muscleGroup)
      .toList(growable: false);

  _WorkoutPrescription _prescriptionFor(WorkoutGoal goal) => switch (goal) {
        WorkoutGoal.muscleGain => const _WorkoutPrescription(
            sets: 4,
            reps: RepRange(min: 8, max: 12),
            restTimeSeconds: 90,
          ),
        WorkoutGoal.fatLoss => const _WorkoutPrescription(
            sets: 3,
            reps: RepRange(min: 12, max: 15),
            restTimeSeconds: 45,
          ),
        WorkoutGoal.strength => const _WorkoutPrescription(
            sets: 5,
            reps: RepRange(min: 3, max: 6),
            restTimeSeconds: 150,
          ),
      };
}

class _WorkoutPrescription {
  const _WorkoutPrescription({
    required this.sets,
    required this.reps,
    required this.restTimeSeconds,
  });

  final int sets;
  final RepRange reps;
  final int restTimeSeconds;
}

const _chest = 'chest';
const _back = 'back';
const _legs = 'legs';
const _shoulders = 'shoulders';
const _triceps = 'triceps';
const _biceps = 'biceps';
