/// GymGenie — Exercise List Page
///
/// Paginated exercise list with:
/// - Infinite scroll via [ScrollController]
/// - Debounced search bar (300ms)
/// - Pull-to-refresh
/// - Shimmer loading / error states
/// - Pagination spinner at bottom
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/config/feature_flags.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/error_retry_widget.dart';
import 'package:gym_genie/core/widgets/shimmer_loading.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_list_controller.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_list_state.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_search_controller.dart';
import 'package:gym_genie/features/exercises/presentation/widgets/exercise_card.dart';

class ExerciseListPage extends ConsumerStatefulWidget {
  const ExerciseListPage({super.key, this.muscleGroup});

  final String? muscleGroup;

  @override
  ConsumerState<ExerciseListPage> createState() => _ExerciseListPageState();
}

class _ExerciseListPageState extends ConsumerState<ExerciseListPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Triggers next page load when the user scrolls near the bottom.
  /// Fires at 80% scroll position for smooth preloading.
  void _onScroll() {
    if (!_scrollController.hasClients) return;

    final maxExtent = _scrollController.position.maxScrollExtent;
    final currentExtent = _scrollController.position.pixels;
    final threshold = maxExtent * 0.8;

    if (currentExtent >= threshold) {
      if (_isSearching) {
        ref.read(exerciseSearchControllerProvider.notifier).loadNextPage();
      } else {
        ref
            .read(exerciseListControllerProvider(widget.muscleGroup).notifier)
            .loadNextPage();
      }
    }
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        ref.read(exerciseSearchControllerProvider.notifier).clearSearch();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final listState =
        ref.watch(exerciseListControllerProvider(widget.muscleGroup));
    final searchState = ref.watch(exerciseSearchControllerProvider);

    // Use search state when actively searching, otherwise list state.
    final activeState =
        _isSearching && _searchController.text.trim().length >= 2
            ? searchState
            : listState;

    // Show snackbar on pagination errors (non-initial errors).
    ref.listen<ExerciseListState>(
      exerciseListControllerProvider(widget.muscleGroup),
      (prev, next) {
        if (next.error != null && next.hasData) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(next.error!.message),
              action: SnackBarAction(
                label: 'Retry',
                onPressed: () => ref
                    .read(exerciseListControllerProvider(widget.muscleGroup)
                        .notifier)
                    .loadNextPage(),
              ),
            ),
          );
        }
      },
    );

    final title = widget.muscleGroup != null
        ? '${widget.muscleGroup![0].toUpperCase()}${widget.muscleGroup!.substring(1)}'
        : 'All Exercises';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: _isSearching
            ? _SearchField(
                controller: _searchController,
                onChanged: (q) => ref
                    .read(exerciseSearchControllerProvider.notifier)
                    .onSearchChanged(q),
              )
            : Text(title),
        actions: [
          if (FeatureFlags.isSearchEnabled)
            IconButton(
              icon: Icon(
                _isSearching ? Icons.close_rounded : Icons.search_rounded,
              ),
              onPressed: _toggleSearch,
            ),
        ],
      ),
      body: _buildBody(activeState),
    );
  }

  Widget _buildBody(ExerciseListState state) {
    // Initial loading
    if (state.isInitialLoading) {
      return const ShimmerLoadingList();
    }

    // Initial error (no data)
    if (state.hasError) {
      return ErrorRetryWidget(
        message: state.error!.message,
        onRetry: () {
          if (_isSearching) {
            ref
                .read(exerciseSearchControllerProvider.notifier)
                .onSearchChanged(_searchController.text);
          } else {
            ref
                .read(
                    exerciseListControllerProvider(widget.muscleGroup).notifier)
                .loadInitialPage();
          }
        },
      );
    }

    // Empty state
    if (!state.hasData && !state.isLoading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 64,
              color: context.tokens.onSurfaceMuted,
            ),
            const SizedBox(height: AppTheme.spacingMd),
            Text(
              _isSearching
                  ? 'No exercises found for "${_searchController.text}"'
                  : 'No exercises available',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: context.tokens.onSurfaceMuted,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // Data list with infinite scroll
    return RefreshIndicator(
      onRefresh: () => _isSearching
          ? Future.value()
          : ref
              .read(exerciseListControllerProvider(widget.muscleGroup).notifier)
              .refresh(),
      color: context.tokens.primary,
      backgroundColor: context.tokens.surface,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spacingMd,
          vertical: AppTheme.spacingSm,
        ),
        // +1 for the pagination spinner at the bottom.
        itemCount: state.exercises.length + (state.isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          // Pagination spinner
          if (index == state.exercises.length) {
            return Padding(
              padding: EdgeInsets.all(AppTheme.spacingLg),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.tokens.primary,
                ),
              ),
            );
          }

          return ExerciseCard(exercise: state.exercises[index]);
        },
      ),
    );
  }
}

/// Debounced search text field in the app bar.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: true,
      textInputAction: TextInputAction.search,
      style: TextStyle(color: context.tokens.onSurface),
      decoration: InputDecoration(
        hintText: 'Search exercises...',
        border: InputBorder.none,
        filled: false,
        contentPadding: EdgeInsets.zero,
      ),
      onChanged: onChanged,
    );
  }
}
