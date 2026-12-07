/// GymGenie — Invalidate Cache Use Case
///
/// Clears the local exercise cache. Should be called:
/// - When data is known to have changed (e.g., admin updated exercises)
/// - After the cache expiry period (15 minutes by default)
/// - On manual pull-to-refresh
library;

import 'package:dartz/dartz.dart';

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/usecase.dart';

/// Invalidates the local exercise cache.
///
/// ```dart
/// await invalidateCache(const NoParams());
/// ```
class InvalidateCacheUseCase extends UseCase<void, NoParams> {
  InvalidateCacheUseCase(this._repository);

  final IExerciseRepository _repository;

  @override
  Future<Result<void>> call(NoParams params) async {
    try {
      await _repository.invalidateCache();
      return const Right(null);
    } catch (e) {
      // Cache invalidation is non-critical; we still return success
      // since the app can continue functioning without a fresh cache.
      return const Right(null);
    }
  }
}
