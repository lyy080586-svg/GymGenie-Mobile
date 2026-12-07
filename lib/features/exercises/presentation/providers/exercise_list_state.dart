/// GymGenie — Exercise List State
///
/// Immutable state model for the exercise list screen.
/// Tracks exercises, pagination, loading states, and errors.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';

/// Represents the full state of the exercise list screen.
class ExerciseListState extends Equatable {
  const ExerciseListState({
    this.exercises = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasReachedEnd = false,
    this.error,
    this.currentPage = 0,
    this.muscleGroup,
  });

  /// The accumulated list of exercises across all loaded pages.
  final List<Exercise> exercises;

  /// Whether the initial page is loading.
  final bool isLoading;

  /// Whether a subsequent page is being fetched (pagination spinner).
  final bool isLoadingMore;

  /// Whether the server returned fewer items than [pageSize],
  /// indicating there are no more pages to fetch.
  final bool hasReachedEnd;

  /// The last error encountered, if any.
  final AppException? error;

  /// The current zero-based page index.
  final int currentPage;

  /// The muscle group filter, or `null` for "all exercises".
  final String? muscleGroup;

  /// Whether the list has data to display.
  bool get hasData => exercises.isNotEmpty;

  /// Whether the initial load failed with no data.
  bool get hasError => error != null && exercises.isEmpty;

  /// Whether the list is in its initial empty+loading state.
  bool get isInitialLoading => isLoading && exercises.isEmpty;

  ExerciseListState copyWith({
    List<Exercise>? exercises,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasReachedEnd,
    AppException? error,
    int? currentPage,
    String? muscleGroup,
    bool clearError = false,
  }) {
    return ExerciseListState(
      exercises: exercises ?? this.exercises,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasReachedEnd: hasReachedEnd ?? this.hasReachedEnd,
      error: clearError ? null : (error ?? this.error),
      currentPage: currentPage ?? this.currentPage,
      muscleGroup: muscleGroup ?? this.muscleGroup,
    );
  }

  @override
  List<Object?> get props => [
        exercises,
        isLoading,
        isLoadingMore,
        hasReachedEnd,
        error,
        currentPage,
        muscleGroup,
      ];
}
