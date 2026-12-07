/// GymGenie — Exercise Detail Provider
///
/// Uses [FutureProvider.family] to fetch full exercise details
/// (with joined images) via [GetExerciseDetailUseCase].
/// Returns [AsyncValue<Exercise>] for elegant loading/error/data states.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/features/exercises/data/providers/exercise_providers.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';

/// Provides the full exercise detail for a given [exerciseId].
///
/// Usage:
/// ```dart
/// final detailAsync = ref.watch(exerciseDetailProvider(exerciseId));
/// detailAsync.when(
///   data: (exercise) => ...,
///   loading: () => ...,
///   error: (e, st) => ...,
/// );
/// ```
final exerciseDetailProvider =
    FutureProvider.family<Exercise, String>((ref, exerciseId) async {
  final useCase = ref.watch(getExerciseDetailUseCaseProvider);
  final result = await useCase(exerciseId);

  return result.fold(
    (failure) => throw failure,
    (exercise) => exercise,
  );
});
