/// GymGenie — Domain Result Type
///
/// Defines a type alias for the standard return type used across
/// repository interfaces and use cases. Wraps [dartz]'s [Either]
/// for a consistent error-handling contract in the domain layer.
///
/// - **Left** → [AppException] (failure)
/// - **Right** → [T] (success)
///
/// This keeps the domain layer decoupled from the `ApiResponse` sealed
/// class used in the data/service layer. The repository implementation
/// is responsible for mapping `ApiResponse` → `Either`.
library;

import 'package:dartz/dartz.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';

/// Standard result type for domain operations.
///
/// Usage in a use case:
/// ```dart
/// final Result<List<Exercise>> result = await repository.getExercises(...);
/// result.fold(
///   (failure) => print('Error: ${failure.message}'),
///   (exercises) => print('Got ${exercises.length} exercises'),
/// );
/// ```
typedef Result<T> = Either<AppException, T>;
