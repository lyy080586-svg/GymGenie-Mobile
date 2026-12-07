/// GymGenie — Search Exercises Use Case
///
/// Searches exercises by name with support for pagination.
/// Designed to work with a debounced search input (300ms) on the
/// presentation layer. The debouncing is NOT the use case's concern —
/// it belongs in the UI/provider layer.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/usecase.dart';

/// Parameters for the [SearchExercisesUseCase].
class SearchParams extends Equatable {
  const SearchParams({
    required this.query,
    required this.pagination,
  });

  /// The search query string (case-insensitive, min 2 characters).
  final String query;

  /// Pagination parameters for the search results.
  final PaginationParams pagination;

  @override
  List<Object?> get props => [query, pagination];
}

/// Searches exercises by name with pagination.
///
/// ```dart
/// final result = await searchExercises(
///   SearchParams(
///     query: 'bench',
///     pagination: PaginationParams(page: 0),
///   ),
/// );
/// ```
class SearchExercisesUseCase extends UseCase<List<Exercise>, SearchParams> {
  SearchExercisesUseCase(this._repository);

  final IExerciseRepository _repository;

  @override
  Future<Result<List<Exercise>>> call(SearchParams params) {
    return _repository.searchExercises(
      query: params.query,
      params: params.pagination,
    );
  }
}
