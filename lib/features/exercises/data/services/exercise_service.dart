/// GymGenie — Exercise Service (Network Abstraction Layer)
///
/// Wraps all Supabase SDK calls for exercises behind a clean interface.
/// This is the ONLY layer that directly imports and uses the Supabase SDK.
///
/// Responsibilities:
/// - Execute raw Supabase queries (select, filter, range, order)
/// - Catch SDK-specific exceptions ([PostgrestException], [AuthException])
/// - Map them to [ApiResponse] (ApiSuccess / ApiFailure)
/// - Return typed responses to the data sources
///
/// The RemoteDataSource calls THIS service — never the Supabase client directly.
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/errors/exception_mapper.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Defines the contract for exercise network operations.
abstract class ExerciseService {
  /// Fetches a paginated list of exercises (lightweight projection).
  ///
  /// Uses selective columns — no joined images.
  Future<ApiResponse<List<Map<String, dynamic>>>> getExercises({
    required int rangeStart,
    required int rangeEnd,
  });

  /// Fetches exercises filtered by muscle group (lightweight projection).
  Future<ApiResponse<List<Map<String, dynamic>>>> getExercisesByMuscleGroup({
    required String muscleGroup,
    required int rangeStart,
    required int rangeEnd,
  });

  /// Fetches full exercise detail with joined images.
  ///
  /// Uses `select('*, exercise_images(*)')` to avoid N+1 queries.
  Future<ApiResponse<Map<String, dynamic>>> getExerciseDetail({
    required String exerciseId,
  });

  /// Searches exercises by name (case-insensitive ILIKE).
  Future<ApiResponse<List<Map<String, dynamic>>>> searchExercises({
    required String query,
    required int rangeStart,
    required int rangeEnd,
  });
}

/// Concrete implementation backed by [SupabaseClient].
class ExerciseServiceImpl implements ExerciseService {
  const ExerciseServiceImpl(this._client);

  final SupabaseClient _client;

  // ── Fetching ────────────────────────────────────────────────────────

  @override
  Future<ApiResponse<List<Map<String, dynamic>>>> getExercises({
    required int rangeStart,
    required int rangeEnd,
  }) async {
    try {
      AppLogger.d(
        'ExerciseService.getExercises(range: $rangeStart-$rangeEnd)',
      );

      final response = await _client
          .from(AppConstants.exercisesTable)
          .select(AppConstants.exerciseListSelect)
          .order('created_at', ascending: false)
          .range(rangeStart, rangeEnd);

      AppLogger.d('Fetched ${response.length} exercises');
      return ApiSuccess(response);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<List<Map<String, dynamic>>>> getExercisesByMuscleGroup({
    required String muscleGroup,
    required int rangeStart,
    required int rangeEnd,
  }) async {
    try {
      AppLogger.d(
        'ExerciseService.getExercisesByMuscleGroup('
        'muscleGroup: $muscleGroup, range: $rangeStart-$rangeEnd)',
      );

      final response = await _client
          .from(AppConstants.exercisesTable)
          .select(AppConstants.exerciseListSelect)
          .eq('muscle_group', muscleGroup)
          .order('created_at', ascending: false)
          .range(rangeStart, rangeEnd);

      AppLogger.d('Fetched ${response.length} exercises for $muscleGroup');
      return ApiSuccess(response);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<Map<String, dynamic>>> getExerciseDetail({
    required String exerciseId,
  }) async {
    try {
      AppLogger.d(
        'ExerciseService.getExerciseDetail(id: $exerciseId)',
      );

      // Use foreign key join to fetch exercise + all images in ONE query.
      final response = await _client
          .from(AppConstants.exercisesTable)
          .select(AppConstants.exerciseDetailSelect)
          .eq('id', exerciseId)
          .single();

      AppLogger.d('Fetched exercise detail: ${response['name']}');
      return ApiSuccess(response);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  @override
  Future<ApiResponse<List<Map<String, dynamic>>>> searchExercises({
    required String query,
    required int rangeStart,
    required int rangeEnd,
  }) async {
    try {
      AppLogger.d(
        'ExerciseService.searchExercises('
        'query: "$query", range: $rangeStart-$rangeEnd)',
      );

      final response = await _client
          .from(AppConstants.exercisesTable)
          .select(AppConstants.exerciseListSelect)
          .ilike('name', '%$query%')
          .order('created_at', ascending: false)
          .range(rangeStart, rangeEnd);

      AppLogger.d('Search returned ${response.length} results for "$query"');
      return ApiSuccess(response);
    } catch (e, st) {
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }
}
