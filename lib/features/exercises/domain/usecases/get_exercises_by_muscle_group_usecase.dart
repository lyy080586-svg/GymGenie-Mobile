/// GymGenie — Get Exercises by Muscle Group Use Case
///
/// Fetches a paginated list of exercises filtered by a specific muscle group.
/// This is the primary use case for the exercise list screen when a user
/// taps on a muscle group card from the home page.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/usecase.dart';

/// Parameters for the [GetExercisesByMuscleGroupUseCase].
class MuscleGroupParams extends Equatable {
  const MuscleGroupParams({
    required this.muscleGroup,
    required this.pagination,
  });

  /// The target muscle group (chest, back, legs, shoulders, arms, abs).
  final String muscleGroup;

  /// Pagination parameters for the query.
  final PaginationParams pagination;

  @override
  List<Object?> get props => [muscleGroup, pagination];
}

/// Fetches exercises filtered by muscle group with pagination.
///
/// ```dart
/// final result = await getByMuscleGroup(
///   MuscleGroupParams(
///     muscleGroup: 'chest',
///     pagination: PaginationParams(page: 0),
///   ),
/// );
/// ```
class GetExercisesByMuscleGroupUseCase
    extends UseCase<List<Exercise>, MuscleGroupParams> {
  GetExercisesByMuscleGroupUseCase(this._repository);

  final IExerciseRepository _repository;

  @override
  Future<Result<List<Exercise>>> call(MuscleGroupParams params) {
    return _repository.getExercisesByMuscleGroup(
      muscleGroup: params.muscleGroup,
      params: params.pagination,
    );
  }
}
