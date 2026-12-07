/// GymGenie — Get Exercise Detail Use Case
///
/// Fetches the complete details for a single exercise, including
/// all joined step-by-step images from the `exercise_images` table.
/// Used by the exercise detail screen.
library;

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/usecase.dart';

/// Fetches full exercise details including joined images.
///
/// Takes the exercise UUID as a [String] parameter.
///
/// ```dart
/// final result = await getExerciseDetail('a1b2c3d4-...');
/// result.fold(
///   (failure) => showError(failure.message),
///   (exercise) => displayDetail(exercise),
/// );
/// ```
class GetExerciseDetailUseCase extends UseCase<Exercise, String> {
  GetExerciseDetailUseCase(this._repository);

  final IExerciseRepository _repository;

  @override
  Future<Result<Exercise>> call(String params) {
    return _repository.getExerciseDetail(exerciseId: params);
  }
}
