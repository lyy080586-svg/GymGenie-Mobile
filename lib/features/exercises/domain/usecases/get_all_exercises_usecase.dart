/// GymGenie — Get All Exercises Use Case
///
/// Fetches a paginated list of all exercises regardless of muscle group.
/// Used by the "All Exercises" view and as a fallback when no filter is active.
library;

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/usecase.dart';

/// Fetches all exercises with pagination.
///
/// ```dart
/// final result = await getAllExercises(PaginationParams(page: 0));
/// result.fold(
///   (failure) => showError(failure.message),
///   (exercises) => displayList(exercises),
/// );
/// ```
class GetAllExercisesUseCase extends UseCase<List<Exercise>, PaginationParams> {
  GetAllExercisesUseCase(this._repository);

  final IExerciseRepository _repository;

  @override
  Future<Result<List<Exercise>>> call(PaginationParams params) {
    return _repository.getExercises(params: params);
  }
}
