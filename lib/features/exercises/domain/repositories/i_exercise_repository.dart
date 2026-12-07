/// GymGenie — Exercise Repository Interface
///
/// Defines the contract for all exercise data operations.
/// This abstract class lives in the **domain layer** and has NO
/// knowledge of Supabase, Hive, or any data source implementation.
///
/// The concrete implementation in the data layer will:
/// - Call the Service Layer (not Supabase SDK directly)
/// - Manage cache-vs-remote strategy
/// - Map DTOs to domain entities
/// - Map errors to [AppException] via [Result]
library;

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';

/// Abstract repository defining all exercise data operations.
///
/// All methods return [Result<T>] which is `Either<AppException, T>`:
/// - Left → failure with typed exception
/// - Right → success with data
abstract class IExerciseRepository {
  /// Fetches a paginated list of all exercises.
  ///
  /// Returns a lightweight projection (no joined images) suitable
  /// for the exercise list screen. Uses selective column queries
  /// to minimize payload.
  ///
  /// [params] controls page index and size.
  Future<Result<List<Exercise>>> getExercises({
    required PaginationParams params,
  });

  /// Fetches exercises filtered by [muscleGroup] with pagination.
  ///
  /// [muscleGroup] must be one of: chest, back, legs, shoulders, arms, abs.
  /// Returns a lightweight projection without joined images.
  Future<Result<List<Exercise>>> getExercisesByMuscleGroup({
    required String muscleGroup,
    required PaginationParams params,
  });

  /// Fetches full exercise details including joined step-by-step images.
  ///
  /// Uses the Supabase foreign key join:
  /// `select('*, exercise_images(*)')` under the hood.
  ///
  /// [exerciseId] is the UUID of the exercise.
  Future<Result<Exercise>> getExerciseDetail({
    required String exerciseId,
  });

  /// Searches exercises by name with debounced input.
  ///
  /// [query] is the search term (case-insensitive, minimum 2 characters).
  /// Returns a paginated list of matching exercises.
  Future<Result<List<Exercise>>> searchExercises({
    required String query,
    required PaginationParams params,
  });

  /// Invalidates the local cache for exercises.
  ///
  /// Should be called when data is known to have changed,
  /// or after the cache expiry period (15 minutes default).
  Future<void> invalidateCache();
}
