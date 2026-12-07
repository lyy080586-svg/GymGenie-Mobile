/// GymGenie — Exercise Search Provider
///
/// Implements debounced search with 300ms delay.
/// Uses a [StateNotifier] to manage search state independently
/// from the main exercise list.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/exercises/data/providers/exercise_providers.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/usecases/search_exercises_usecase.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_list_state.dart';

/// Controller for debounced exercise search with pagination.
class ExerciseSearchController extends StateNotifier<ExerciseListState> {
  ExerciseSearchController({
    required SearchExercisesUseCase searchExercises,
  })  : _searchExercises = searchExercises,
        super(const ExerciseListState());

  /// Test-only constructor.
  @visibleForTesting
  ExerciseSearchController.testState()
      : _searchExercises = null,
        super(const ExerciseListState());

  final SearchExercisesUseCase? _searchExercises;
  Timer? _debounceTimer;
  String _lastQuery = '';

  /// The current search query.
  String get currentQuery => _lastQuery;

  /// Updates the search query with a 300ms debounce.
  ///
  /// If the query is too short, clears results immediately.
  /// Otherwise, waits 300ms after the last keystroke before firing.
  void onSearchChanged(String query) {
    _debounceTimer?.cancel();

    final trimmed = query.trim();

    // Clear results if query is too short.
    if (trimmed.length < AppConstants.searchMinLength) {
      if (_lastQuery.isNotEmpty) {
        _lastQuery = '';
        state = const ExerciseListState();
      }
      return;
    }

    // Don't re-search the same query.
    if (trimmed == _lastQuery) return;

    _debounceTimer = Timer(
      const Duration(milliseconds: AppConstants.searchDebounceMs),
      () => _executeSearch(trimmed),
    );
  }

  /// Executes the search query (first page).
  Future<void> _executeSearch(String query) async {
    _lastQuery = query;
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      exercises: [],
      currentPage: 0,
      hasReachedEnd: false,
    );

    AppLogger.d('SearchController: Searching "$query"');

    final result = await _searchExercises!(
      SearchParams(
        query: query,
        pagination: const PaginationParams(page: 0),
      ),
    );

    if (_lastQuery != query) return; // Query changed during fetch.

    result.fold(
      (failure) {
        state = state.copyWith(isLoading: false, error: failure);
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

  /// Loads the next page of search results.
  Future<void> loadNextPage() async {
    if (state.isLoadingMore || state.hasReachedEnd || _lastQuery.isEmpty)
      return;

    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true);

    final result = await _searchExercises!(
      SearchParams(
        query: _lastQuery,
        pagination: PaginationParams(page: nextPage),
      ),
    );

    result.fold(
      (failure) {
        state = state.copyWith(isLoadingMore: false, error: failure);
      },
      (newExercises) {
        state = state.copyWith(
          isLoadingMore: false,
          exercises: [...state.exercises, ...newExercises],
          hasReachedEnd: newExercises.length < AppConstants.pageSize,
          currentPage: nextPage,
        );
      },
    );
  }

  /// Clears the search and resets state.
  void clearSearch() {
    _debounceTimer?.cancel();
    _lastQuery = '';
    state = const ExerciseListState();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }
}

// ── Riverpod Provider ───────────────────────────────────────────────────

/// Provides the debounced search controller.
final exerciseSearchControllerProvider =
    StateNotifierProvider<ExerciseSearchController, ExerciseListState>(
  (ref) => ExerciseSearchController(
    searchExercises: ref.watch(searchExercisesUseCaseProvider),
  ),
);
