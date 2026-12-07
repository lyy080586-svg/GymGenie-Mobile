/// GymGenie — Exercise List Controller
///
/// [StateNotifier] managing paginated exercise list state.
/// Supports:
/// - Initial load (first page)
/// - Infinite scroll (appending subsequent pages)
/// - Muscle group filtering
/// - Pull-to-refresh
///
/// Does NOT handle search — that's a separate provider with debounce.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/exercises/data/providers/exercise_providers.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_all_exercises_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercises_by_muscle_group_usecase.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_list_state.dart';

/// Controller for the exercise list with infinite scroll.
class ExerciseListController extends StateNotifier<ExerciseListState> {
  ExerciseListController({
    required GetAllExercisesUseCase getAllExercises,
    required GetExercisesByMuscleGroupUseCase getByMuscleGroup,
    String? muscleGroup,
  })  : _getAllExercises = getAllExercises,
        _getByMuscleGroup = getByMuscleGroup,
        super(ExerciseListState(muscleGroup: muscleGroup)) {
    // Auto-load first page on creation.
    loadInitialPage();
  }

  /// Test-only constructor that accepts a preset state without auto-loading.
  @visibleForTesting
  ExerciseListController.testState(super.initialState)
      : _getAllExercises = null,
        _getByMuscleGroup = null;

  final GetAllExercisesUseCase? _getAllExercises;
  final GetExercisesByMuscleGroupUseCase? _getByMuscleGroup;

  /// Loads the first page of exercises.
  Future<void> loadInitialPage() async {
    if (state.isLoading) return;

    state = state.copyWith(
      isLoading: true,
      clearError: true,
      exercises: [],
      currentPage: 0,
      hasReachedEnd: false,
    );

    AppLogger.d('ExerciseListController: Loading initial page '
        '(muscleGroup: ${state.muscleGroup ?? "all"})');

    const params = PaginationParams(page: 0);
    final result = await _fetchExercises(params);

    result.fold(
      (failure) {
        AppLogger.e('Initial load failed', error: failure);
        state = state.copyWith(
          isLoading: false,
          error: failure,
        );
      },
      (exercises) {
        state = state.copyWith(
          isLoading: false,
          exercises: exercises,
          hasReachedEnd: exercises.length < AppConstants.pageSize,
          currentPage: 0,
        );
      },
    );
  }

  /// Loads the next page and appends to the existing list.
  /// Called by the [ScrollController] listener before reaching the bottom.
  Future<void> loadNextPage() async {
    // Guard: don't load if already loading or no more pages.
    if (state.isLoadingMore || state.hasReachedEnd || state.isLoading) return;

    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true, clearError: true);

    AppLogger.d('ExerciseListController: Loading page $nextPage');

    final params = PaginationParams(page: nextPage);
    final result = await _fetchExercises(params);

    result.fold(
      (failure) {
        AppLogger.e('Pagination load failed (page $nextPage)', error: failure);
        state = state.copyWith(
          isLoadingMore: false,
          error: failure,
        );
      },
      (newExercises) {
        state = state.copyWith(
          isLoadingMore: false,
          // APPEND new exercises to existing list — preserves scroll position.
          exercises: [...state.exercises, ...newExercises],
          hasReachedEnd: newExercises.length < AppConstants.pageSize,
          currentPage: nextPage,
        );
      },
    );
  }

  /// Pull-to-refresh: reloads from page 0.
  Future<void> refresh() async {
    state = state.copyWith(
      currentPage: 0,
      hasReachedEnd: false,
      clearError: true,
    );
    await loadInitialPage();
  }

  /// Dispatches the correct use case based on [muscleGroup].
  Future<Result<List<Exercise>>> _fetchExercises(
    PaginationParams params,
  ) async {
    if (state.muscleGroup != null) {
      return _getByMuscleGroup!(
        MuscleGroupParams(
          muscleGroup: state.muscleGroup!,
          pagination: params,
        ),
      );
    }
    return _getAllExercises!(params);
  }
}

// ── Riverpod Provider ───────────────────────────────────────────────────

/// Family provider: one controller per muscle group (or `null` for all).
final exerciseListControllerProvider = StateNotifierProvider.family<
    ExerciseListController, ExerciseListState, String?>(
  (ref, muscleGroup) => ExerciseListController(
    getAllExercises: ref.watch(getAllExercisesUseCaseProvider),
    getByMuscleGroup: ref.watch(getExercisesByMuscleGroupUseCaseProvider),
    muscleGroup: muscleGroup,
  ),
);
