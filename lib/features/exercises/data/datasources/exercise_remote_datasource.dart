/// GymGenie — Remote Data Source
///
/// Calls the [ExerciseService] (never Supabase directly) and parses
/// raw JSON responses into typed DTOs.
///
/// Architecture flow:
/// ```
/// RemoteDataSource → ExerciseService → Supabase SDK
///                  ↓
///           ExerciseDto (parsed)
/// ```
///
/// Error handling: The Service Layer returns [ApiResponse]. This data
/// source unwraps it — on [ApiFailure], it throws the [AppException]
/// so the repository can catch it and return `Left(exception)`.
library;

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/exercises/data/models/exercise_dto.dart';
import 'package:gym_genie/features/exercises/data/services/exercise_service.dart';

/// Defines the contract for remote exercise data operations.
abstract class ExerciseRemoteDataSource {
  /// Fetches a paginated list of exercises (no images).
  Future<List<ExerciseDto>> getExercises({
    required int rangeStart,
    required int rangeEnd,
  });

  /// Fetches exercises by muscle group (no images).
  Future<List<ExerciseDto>> getExercisesByMuscleGroup({
    required String muscleGroup,
    required int rangeStart,
    required int rangeEnd,
  });

  /// Fetches full exercise detail with joined images.
  Future<ExerciseDto> getExerciseDetail({
    required String exerciseId,
  });

  /// Searches exercises by name (no images).
  Future<List<ExerciseDto>> searchExercises({
    required String query,
    required int rangeStart,
    required int rangeEnd,
  });
}

/// Concrete implementation backed by [ExerciseService].
class ExerciseRemoteDataSourceImpl implements ExerciseRemoteDataSource {
  const ExerciseRemoteDataSourceImpl(this._service);

  final ExerciseService _service;

  // ── List Fetching ───────────────────────────────────────────────────

  @override
  Future<List<ExerciseDto>> getExercises({
    required int rangeStart,
    required int rangeEnd,
  }) async {
    final response = await _service.getExercises(
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
    return _parseListResponse(response, 'getExercises');
  }

  @override
  Future<List<ExerciseDto>> getExercisesByMuscleGroup({
    required String muscleGroup,
    required int rangeStart,
    required int rangeEnd,
  }) async {
    final response = await _service.getExercisesByMuscleGroup(
      muscleGroup: muscleGroup,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
    return _parseListResponse(response, 'getExercisesByMuscleGroup');
  }

  @override
  Future<List<ExerciseDto>> searchExercises({
    required String query,
    required int rangeStart,
    required int rangeEnd,
  }) async {
    final response = await _service.searchExercises(
      query: query,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
    );
    return _parseListResponse(response, 'searchExercises');
  }

  // ── Detail Fetching ─────────────────────────────────────────────────

  @override
  Future<ExerciseDto> getExerciseDetail({
    required String exerciseId,
  }) async {
    final response = await _service.getExerciseDetail(
      exerciseId: exerciseId,
    );

    switch (response) {
      case ApiSuccess(:final data):
        AppLogger.d('RemoteDataSource: Parsed exercise detail');
        return ExerciseDto.fromJson(data);
      case ApiFailure(:final exception):
        AppLogger.e('RemoteDataSource.getExerciseDetail failed',
            error: exception);
        throw exception;
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────

  /// Unwraps an [ApiResponse<List<Map>>] into a list of [ExerciseDto].
  /// Throws [AppException] on failure so the repository can catch it.
  List<ExerciseDto> _parseListResponse(
    ApiResponse<List<Map<String, dynamic>>> response,
    String methodName,
  ) {
    switch (response) {
      case ApiSuccess(:final data):
        final dtos = data.map(ExerciseDto.fromJson).toList();
        AppLogger.d('RemoteDataSource.$methodName: Parsed ${dtos.length} DTOs');
        return dtos;
      case ApiFailure(:final exception):
        AppLogger.e('RemoteDataSource.$methodName failed', error: exception);
        throw exception;
    }
  }
}
