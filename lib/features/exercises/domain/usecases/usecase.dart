/// GymGenie — Base Use Case
///
/// Defines the contract that all use cases must follow.
/// Each use case encapsulates a single business action and is callable
/// via the `call()` method (enabling `useCase(params)` syntax).
///
/// Type parameters:
/// - [T]: The success return type.
/// - [P]: The parameters type (use [NoParams] for parameterless use cases).
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/core/types/result.dart';

/// Base class for all use cases.
///
/// ```dart
/// class GetExercisesUseCase extends UseCase<List<Exercise>, PaginationParams> {
///   @override
///   Future<Result<List<Exercise>>> call(PaginationParams params) { ... }
/// }
///
/// // Usage:
/// final result = await getExercisesUseCase(PaginationParams(page: 0));
/// ```
abstract class UseCase<T, P> {
  /// Executes the use case with the given [params].
  Future<Result<T>> call(P params);
}

/// Marker class for use cases that don't require parameters.
///
/// ```dart
/// class InvalidateCacheUseCase extends UseCase<void, NoParams> {
///   @override
///   Future<Result<void>> call(NoParams params) { ... }
/// }
///
/// // Usage:
/// await invalidateCacheUseCase(const NoParams());
/// ```
class NoParams extends Equatable {
  const NoParams();

  @override
  List<Object?> get props => [];
}
