/// GymGenie — Local Data Source (Hive Cache)
///
/// Provides local caching for exercise data using Hive.
/// Implements a TTL (Time-To-Live) strategy: cached data expires after
/// [AppConstants.cacheExpiryMinutes] minutes (default 15).
///
/// Cache key strategy:
/// - List queries: `exercises_<muscleGroup>_<page>` or `exercises_all_<page>`
/// - Detail queries: `exercise_detail_<exerciseId>`
/// - Search queries: `exercises_search_<query>_<page>`
///
/// Data is stored as JSON strings with a timestamp wrapper:
/// ```json
/// {
///   "timestamp": "2024-01-01T00:00:00.000Z",
///   "data": [ ... ]  // or { ... } for single items
/// }
/// ```
library;

import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/exercises/data/models/exercise_dto.dart';

/// Defines the contract for local cache operations on exercises.
abstract class ExerciseLocalDataSource {
  /// Retrieves cached exercises for the given [cacheKey].
  /// Returns `null` if no cache exists or if it has expired.
  Future<List<ExerciseDto>?> getCachedExercises(String cacheKey);

  /// Retrieves a cached exercise detail.
  /// Returns `null` if no cache exists or if it has expired.
  Future<ExerciseDto?> getCachedExerciseDetail(String cacheKey);

  /// Stores a list of exercises in the cache with a timestamp.
  Future<void> cacheExercises(String cacheKey, List<ExerciseDto> exercises);

  /// Stores a single exercise detail in the cache with a timestamp.
  Future<void> cacheExerciseDetail(String cacheKey, ExerciseDto exercise);

  /// Clears all cached exercise data.
  Future<void> clearCache();

  /// Checks if the cache for the given key is still valid (not expired).
  bool isCacheValid(String cacheKey);
}

/// Concrete implementation backed by Hive.
class ExerciseLocalDataSourceImpl implements ExerciseLocalDataSource {
  ExerciseLocalDataSourceImpl(this._box);

  final Box<String> _box;

  // ── Cache Key Builders ──────────────────────────────────────────────

  /// Builds a cache key for a list of exercises by muscle group + page.
  static String listKey({String? muscleGroup, required int page}) =>
      'exercises_${muscleGroup ?? 'all'}_$page';

  /// Builds a cache key for an exercise detail.
  static String detailKey(String exerciseId) => 'exercise_detail_$exerciseId';

  /// Builds a cache key for search results.
  static String searchKey({required String query, required int page}) =>
      'exercises_search_${query.toLowerCase().trim()}_$page';

  // ── Read Operations ─────────────────────────────────────────────────

  @override
  Future<List<ExerciseDto>?> getCachedExercises(String cacheKey) async {
    try {
      if (!isCacheValid(cacheKey)) return null;

      final raw = _box.get(cacheKey);
      if (raw == null) return null;

      final wrapper = json.decode(raw) as Map<String, dynamic>;
      final dataList = wrapper['data'] as List;

      final dtos = dataList
          .map((item) => ExerciseDto.fromJson(item as Map<String, dynamic>))
          .toList();

      AppLogger.d('Cache HIT for key "$cacheKey": ${dtos.length} exercises');
      return dtos;
    } catch (e) {
      AppLogger.w('Cache read failed for "$cacheKey"', error: e);
      // Corrupted cache — remove and return null.
      await _box.delete(cacheKey);
      return null;
    }
  }

  @override
  Future<ExerciseDto?> getCachedExerciseDetail(String cacheKey) async {
    try {
      if (!isCacheValid(cacheKey)) return null;

      final raw = _box.get(cacheKey);
      if (raw == null) return null;

      final wrapper = json.decode(raw) as Map<String, dynamic>;
      final data = wrapper['data'] as Map<String, dynamic>;

      AppLogger.d('Cache HIT for detail key "$cacheKey"');
      return ExerciseDto.fromJson(data);
    } catch (e) {
      AppLogger.w('Cache read failed for "$cacheKey"', error: e);
      await _box.delete(cacheKey);
      return null;
    }
  }

  // ── Write Operations ────────────────────────────────────────────────

  @override
  Future<void> cacheExercises(
    String cacheKey,
    List<ExerciseDto> exercises,
  ) async {
    try {
      final wrapper = {
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'data': exercises.map((dto) => dto.toJson()).toList(),
      };
      await _box.put(cacheKey, json.encode(wrapper));
      AppLogger.d(
        'Cached ${exercises.length} exercises under key "$cacheKey"',
      );
    } catch (e) {
      AppLogger.w('Cache write failed for "$cacheKey"', error: e);
      // Cache write failure is non-critical — don't throw.
    }
  }

  @override
  Future<void> cacheExerciseDetail(
    String cacheKey,
    ExerciseDto exercise,
  ) async {
    try {
      final wrapper = {
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'data': exercise.toJson(),
      };
      await _box.put(cacheKey, json.encode(wrapper));
      AppLogger.d('Cached exercise detail under key "$cacheKey"');
    } catch (e) {
      AppLogger.w('Cache write failed for "$cacheKey"', error: e);
    }
  }

  // ── Cache Management ────────────────────────────────────────────────

  @override
  Future<void> clearCache() async {
    try {
      final count = _box.length;
      await _box.clear();
      AppLogger.i('Cache cleared: removed $count entries');
    } catch (e) {
      AppLogger.e('Cache clear failed', error: e);
      throw const CacheException(message: 'Failed to clear cache');
    }
  }

  @override
  bool isCacheValid(String cacheKey) {
    try {
      final raw = _box.get(cacheKey);
      if (raw == null) {
        AppLogger.d('Cache MISS for key "$cacheKey": no entry');
        return false;
      }

      final wrapper = json.decode(raw) as Map<String, dynamic>;
      final timestampStr = wrapper['timestamp'] as String?;
      if (timestampStr == null) {
        AppLogger.d('Cache MISS for key "$cacheKey": no timestamp');
        return false;
      }

      final timestamp = DateTime.parse(timestampStr);
      final now = DateTime.now().toUtc();
      final age = now.difference(timestamp);
      const maxAge = Duration(minutes: AppConstants.cacheExpiryMinutes);
      final isValid = age < maxAge;

      if (!isValid) {
        AppLogger.d(
          'Cache EXPIRED for key "$cacheKey": '
          'age=${age.inMinutes}m, max=${maxAge.inMinutes}m',
        );
      }

      return isValid;
    } catch (e) {
      AppLogger.w('Cache validity check failed for "$cacheKey"', error: e);
      return false;
    }
  }
}
