/// GymGenie — Exercise Repository Implementation
///
/// Implements [IExerciseRepository] from the domain layer.
/// Acts as the central orchestrator between remote and local data sources.
///
/// Strategy:
/// ```
/// 1. Check if cache is valid for the requested key
/// 2. If valid → return cached data (fast path)
/// 3. If expired/missing → fetch from remote
/// 4. On remote success → update cache, return data
/// 5. On remote failure → fall back to stale cache (offline mode)
/// 6. If no cache at all → return the error
/// ```
///
/// All returns are strictly `Either<AppException, T>` (`Result<T>`).
library;

import 'package:dartz/dartz.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/network_info.dart';
import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/exercises/data/datasources/exercise_local_datasource.dart';
import 'package:gym_genie/features/exercises/data/datasources/exercise_remote_datasource.dart';
import 'package:gym_genie/features/exercises/data/models/exercise_dto.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';

/// Concrete implementation of [IExerciseRepository].
///
/// Orchestrates cache-first data fetching with remote fallback
/// and offline resilience.
class ExerciseRepositoryImpl implements IExerciseRepository {
  const ExerciseRepositoryImpl({
    required ExerciseRemoteDataSource remoteDataSource,
    required ExerciseLocalDataSource localDataSource,
    required NetworkInfo networkInfo,
  })  : _remote = remoteDataSource,
        _local = localDataSource,
        _networkInfo = networkInfo;

  final ExerciseRemoteDataSource _remote;
  final ExerciseLocalDataSource _local;
  final NetworkInfo _networkInfo;

  // ═══════════════════════════════════════════════════════════════════
  // GET ALL EXERCISES (paginated, no images)
  // ═══════════════════════════════════════════════════════════════════

  @override
  Future<Result<List<Exercise>>> getExercises({
    required PaginationParams params,
  }) async {
    final cacheKey = ExerciseLocalDataSourceImpl.listKey(
      page: params.page,
    );

    return _fetchList(
      cacheKey: cacheKey,
      remoteFetch: () => _remote.getExercises(
        rangeStart: params.rangeStart,
        rangeEnd: params.rangeEnd,
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // GET EXERCISES BY MUSCLE GROUP (paginated, no images)
  // ═══════════════════════════════════════════════════════════════════

  @override
  Future<Result<List<Exercise>>> getExercisesByMuscleGroup({
    required String muscleGroup,
    required PaginationParams params,
  }) async {
    final cacheKey = ExerciseLocalDataSourceImpl.listKey(
      muscleGroup: muscleGroup,
      page: params.page,
    );

    return _fetchList(
      cacheKey: cacheKey,
      remoteFetch: () => _remote.getExercisesByMuscleGroup(
        muscleGroup: muscleGroup,
        rangeStart: params.rangeStart,
        rangeEnd: params.rangeEnd,
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // GET EXERCISE DETAIL (with joined images)
  // ═══════════════════════════════════════════════════════════════════

  @override
  Future<Result<Exercise>> getExerciseDetail({
    required String exerciseId,
  }) async {
    final cacheKey = ExerciseLocalDataSourceImpl.detailKey(exerciseId);

    // 1. Try cache first.
    final cached = await _local.getCachedExerciseDetail(cacheKey);
    if (cached != null) {
      AppLogger.d('Repository: Returning cached detail for $exerciseId');
      return Right(cached.toEntity());
    }

    // 2. Check network.
    if (!await _networkInfo.isConnected) {
      AppLogger.w('Repository: Offline — no cache for detail $exerciseId');
      return const Left(
        NetworkException(
          message: 'You are offline and no cached data is available.',
        ),
      );
    }

    // 3. Fetch from remote.
    try {
      final dto = await _remote.getExerciseDetail(exerciseId: exerciseId);

      // 4. Cache the result.
      await _local.cacheExerciseDetail(cacheKey, dto);

      return Right(dto.toEntity());
    } on AppException catch (e) {
      return Left(e);
    } catch (e, st) {
      AppLogger.e('Repository: Unexpected error in getExerciseDetail',
          error: e, stackTrace: st);
      return Left(UnknownException(
        message: 'Failed to load exercise details.',
        originalError: e,
      ));
    }
  }

  // ═══════════════════════════════════════════════════════════════════
  // SEARCH EXERCISES (paginated, no images)
  // ═══════════════════════════════════════════════════════════════════

  @override
  Future<Result<List<Exercise>>> searchExercises({
    required String query,
    required PaginationParams params,
  }) async {
    final cacheKey = ExerciseLocalDataSourceImpl.searchKey(
      query: query,
      page: params.page,
    );

    return _fetchList(
      cacheKey: cacheKey,
      remoteFetch: () => _remote.searchExercises(
        query: query,
        rangeStart: params.rangeStart,
        rangeEnd: params.rangeEnd,
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // INVALIDATE CACHE
  // ═══════════════════════════════════════════════════════════════════

  @override
  Future<void> invalidateCache() async {
    await _local.clearCache();
  }

  // ═══════════════════════════════════════════════════════════════════
  // PRIVATE: Generalized list-fetch with cache strategy
  // ═══════════════════════════════════════════════════════════════════

  /// Generalized method for all list-fetching operations.
  ///
  /// Implements the cache-first strategy:
  /// 1. Valid cache → return it
  /// 2. Network available → fetch remote, cache result
  /// 3. Network error → fall back to stale cache
  /// 4. No cache at all → return the error
  Future<Result<List<Exercise>>> _fetchList({
    required String cacheKey,
    required Future<List<ExerciseDto>> Function() remoteFetch,
  }) async {
    // ── Step 1: Try valid cache ─────────────────────────────────────
    final cached = await _local.getCachedExercises(cacheKey);
    if (cached != null) {
      AppLogger.d('Repository: Cache HIT for "$cacheKey"');
      return Right(cached.map((dto) => dto.toEntity()).toList());
    }

    // ── Step 2: Check network ───────────────────────────────────────
    if (!await _networkInfo.isConnected) {
      // Try stale cache (expired but still present).
      final stale = await _local.getCachedExercises(cacheKey);
      if (stale != null) {
        AppLogger.w(
          'Repository: Offline — returning stale cache for "$cacheKey"',
        );
        return Right(stale.map((dto) => dto.toEntity()).toList());
      }

      AppLogger.w('Repository: Offline — no cache for "$cacheKey"');
      return const Left(
        NetworkException(
          message: 'You are offline and no cached data is available.',
        ),
      );
    }

    // ── Step 3: Fetch from remote ───────────────────────────────────
    try {
      final dtos = await remoteFetch();

      // ── Step 4: Cache the result ──────────────────────────────────
      await _local.cacheExercises(cacheKey, dtos);

      return Right(dtos.map((dto) => dto.toEntity()).toList());
    } on AppException catch (e) {
      // ── Step 5: Remote failed → try stale cache ───────────────────
      final stale = await _tryStaleCache(cacheKey);
      if (stale != null) return Right(stale);

      // ── Step 6: No cache → propagate error ────────────────────────
      return Left(e);
    } catch (e, st) {
      AppLogger.e('Repository: Unexpected error', error: e, stackTrace: st);

      final stale = await _tryStaleCache(cacheKey);
      if (stale != null) return Right(stale);

      return Left(UnknownException(
        message: 'An unexpected error occurred.',
        originalError: e,
      ));
    }
  }

  /// Attempts to read stale (expired) cache as a fallback.
  /// Returns `null` if no cache exists at all.
  Future<List<Exercise>?> _tryStaleCache(String cacheKey) async {
    try {
      // Re-read from the local data source — the mock or implementation
      // may still have data even if TTL has expired.
      final stale = await _local.getCachedExercises(cacheKey);
      if (stale != null && stale.isNotEmpty) {
        AppLogger.w(
          'Repository: Remote failed — returning stale cache for "$cacheKey"',
        );
        return stale.map((dto) => dto.toEntity()).toList();
      }
    } catch (_) {
      // Ignore cache read errors during fallback.
    }
    return null;
  }
}
