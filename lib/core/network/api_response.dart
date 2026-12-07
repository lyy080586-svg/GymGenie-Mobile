/// GymGenie — API Response Contract
///
/// Standardized response wrapper used across the data layer.
/// Every remote data source call returns an [ApiResponse], ensuring
/// a consistent contract between the Service Layer and Data Sources.
library;

import 'package:equatable/equatable.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';

/// A sealed result type representing either a successful response or a failure.
///
/// Usage:
/// ```dart
/// final result = await exerciseService.getExercises();
/// switch (result) {
///   case ApiSuccess(:final data):
///     print('Got ${data.length} exercises');
///   case ApiFailure(:final exception):
///     print('Error: ${exception.message}');
/// }
/// ```
sealed class ApiResponse<T> extends Equatable {
  const ApiResponse();
}

/// Represents a successful API response containing [data].
final class ApiSuccess<T> extends ApiResponse<T> {
  const ApiSuccess(this.data);

  /// The successfully retrieved data.
  final T data;

  @override
  List<Object?> get props => [data];
}

/// Represents a failed API response containing an [AppException].
final class ApiFailure<T> extends ApiResponse<T> {
  const ApiFailure(this.exception);

  /// The typed application exception describing what went wrong.
  final AppException exception;

  @override
  List<Object?> get props => [exception];
}
