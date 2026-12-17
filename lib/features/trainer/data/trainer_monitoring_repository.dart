/// GymGenie — Trainer Monitoring Repository & Shared Providers
///
/// Reuses existing Supabase tables, RLS policies, and RPCs shared with
/// GymGenie-Web:
///   - `trainer_assignments` + `profiles` (assigned trainees)
///   - `public.get_trainee_workout_performance` RPC (00027) with automatic
///     client-side fallback to `workout_sessions`, `workout_exercise_logs`,
///     `workout_set_logs`, `monthly_workout_summaries`, and `workout_plans`
///   - `public.progress_photos` + private `progress-photos` Storage bucket
///     via ephemeral 5-minute signed URLs (never cached persistently).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/errors/exception_mapper.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';

abstract interface class TrainerMonitoringRepository {
  Future<List<AssignedTraineeSummary>> fetchAssignedTrainees();

  Future<TrainerPerformanceReport> fetchPerformanceReport(
    String traineeId, {
    int days = 30,
    int? year,
  });

  Future<TrainerProgressPhotoPair> fetchProgressPhotos(String traineeId);
}

class SupabaseTrainerMonitoringRepository
    implements TrainerMonitoringRepository {
  SupabaseTrainerMonitoringRepository(
    this._client, {
    Duration requestTimeout = const Duration(seconds: 20),
  }) : _requestTimeout = requestTimeout;

  static const int signedUrlTtlSeconds = 300; // 5 minutes (matches Web)

  final SupabaseClient _client;
  final Duration _requestTimeout;

  String _requireTrainerId() {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const app.SessionExpiredException();
    }
    return user.id;
  }

  @override
  Future<List<AssignedTraineeSummary>> fetchAssignedTrainees() async {
    final trainerId = _requireTrainerId();
    try {
      final assignments = await _client
          .from('trainer_assignments')
          .select('trainee_id')
          .eq('trainer_id', trainerId)
          .eq('is_active', true)
          .timeout(_requestTimeout);

      final ids = (assignments as List)
          .map((row) => (row as Map)['trainee_id'] as String?)
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      if (ids.isEmpty) return const [];

      final profiles = await _client
          .from('profiles')
          .select('id,full_name,email,avatar_url,is_active')
          .inFilter('id', ids)
          .order('full_name')
          .timeout(_requestTimeout);

      return (profiles as List)
          .whereType<Map>()
          .map(
            (row) => AssignedTraineeSummary.fromMap(
              Map<String, dynamic>.from(row),
            ),
          )
          .where((t) => t.id.isNotEmpty)
          .toList(growable: false);
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }
  }

  @override
  Future<TrainerPerformanceReport> fetchPerformanceReport(
    String traineeId, {
    int days = 30,
    int? year,
  }) async {
    _requireTrainerId();
    final targetYear = year ?? DateTime.now().year;

    try {
      final rpcResult = await _client.rpc(
        'get_trainee_workout_performance',
        params: {
          'p_trainee_id': traineeId,
          'p_days': days,
          'p_year': targetYear,
        },
      ).timeout(_requestTimeout);

      if (rpcResult is Map) {
        return TrainerPerformanceCalculator.fromRpcMap(
          rpcResult.map((k, v) => MapEntry('$k', v)),
          fallbackTraineeId: traineeId,
          fallbackDays: days,
          fallbackYear: targetYear,
        );
      }
      return TrainerPerformanceReport.empty(traineeId, year: targetYear);
    } on PostgrestException catch (e, st) {
      if (_isMissingRpc(e, 'get_trainee_workout_performance')) {
        AppLogger.w(
          'RPC get_trainee_workout_performance not found; using client-side fallback.',
          error: e,
        );
        return _fetchPerformanceFallback(
          traineeId: traineeId,
          days: days,
          year: targetYear,
        );
      }
      throw ExceptionMapper.map(e, st);
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }
  }

  Future<TrainerPerformanceReport> _fetchPerformanceFallback({
    required String traineeId,
    required int days,
    required int year,
  }) async {
    try {
      final cutoffIso = DateTime.now()
          .toUtc()
          .subtract(Duration(days: days))
          .toIso8601String();

      final results = await Future.wait<List<dynamic>>([
        _client
            .from('workout_sessions')
            .select(
              '*, exercise_logs:workout_exercise_logs(*, exercise:exercises(*), set_logs:workout_set_logs(*))',
            )
            .eq('trainee_id', traineeId)
            .inFilter('status', const ['completed', 'abandoned'])
            .gte('started_at', cutoffIso)
            .order('started_at', ascending: false)
            .timeout(_requestTimeout),
        _client
            .from('monthly_workout_summaries')
            .select('*')
            .eq('trainee_id', traineeId)
            .eq('year', year)
            .order('month', ascending: true)
            .timeout(_requestTimeout),
        _client
            .from('workout_plans')
            .select('id, is_active, start_date, end_date, workout_days(id, day_of_week)')
            .eq('trainee_id', traineeId)
            .eq('is_active', true)
            .timeout(_requestTimeout),
      ]);

      final rawSessions = results[0]
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
      final rawSummaries = results[1]
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
      final rawPlans = results[2]
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);

      return TrainerPerformanceCalculator.aggregateFromRawTables(
        traineeId: traineeId,
        days: days,
        year: year,
        rawSessions: rawSessions,
        rawSummaries: rawSummaries,
        rawActivePlans: rawPlans,
      );
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }
  }

  @override
  Future<TrainerProgressPhotoPair> fetchProgressPhotos(String traineeId) async {
    _requireTrainerId();
    List<Map<String, dynamic>> rows;

    try {
      final raw = await _client
          .from(AppConstants.progressPhotosTable)
          .select('*')
          .eq('trainee_id', traineeId)
          .order('taken_at', ascending: true)
          .limit(2)
          .timeout(_requestTimeout);
      rows = (raw as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    } on PostgrestException catch (e, st) {
      // Fallback for pre-00028 schema without `taken_at`.
      if ((e.code ?? '').trim() == '42703') {
        try {
          final legacyRaw = await _client
              .from(AppConstants.progressPhotosTable)
              .select('*')
              .eq('trainee_id', traineeId)
              .order('uploaded_at', ascending: true)
              .limit(2)
              .timeout(_requestTimeout);
          rows = (legacyRaw as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(growable: false);
        } catch (fallbackErr, fallbackSt) {
          throw ExceptionMapper.map(fallbackErr, fallbackSt);
        }
      } else {
        throw ExceptionMapper.map(e, st);
      }
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }

    final mapped = TrainerProgressPhotoMapper.mapRowsToSlots(rows);
    if (!mapped.hasAny) return TrainerProgressPhotoPair.empty;

    final signedUrls = await Future.wait<String?>([
      mapped.before != null
          ? _createSignedUrl(mapped.before!.storagePath, traineeId: traineeId)
          : Future.value(null),
      mapped.after != null
          ? _createSignedUrl(mapped.after!.storagePath, traineeId: traineeId)
          : Future.value(null),
    ]);

    return TrainerProgressPhotoPair(
      before: mapped.before?.copyWith(signedUrl: signedUrls[0]),
      after: mapped.after?.copyWith(signedUrl: signedUrls[1]),
    );
  }

  /// Creates an ephemeral short-lived signed URL (5 minutes) from the private
  /// `progress-photos` bucket. Never persisted to local storage.
  Future<String?> _createSignedUrl(
    String storagePath, {
    required String traineeId,
  }) async {
    final cleanPath = storagePath.trim();
    final cleanTraineeId = traineeId.trim();
    if (!TrainerProgressPhotoMapper.isValidStoragePath(cleanPath) ||
        cleanTraineeId.isEmpty ||
        !cleanPath.toLowerCase().startsWith('${cleanTraineeId.toLowerCase()}/')) {
      return null;
    }
    try {
      final url = await _client.storage
          .from(AppConstants.progressPhotosBucket)
          .createSignedUrl(cleanPath, signedUrlTtlSeconds)
          .timeout(_requestTimeout);
      return url.trim().isEmpty ? null : url.trim();
    } catch (e) {
      AppLogger.w('Failed to create signed URL for trainee progress photo', error: e);
      return null;
    }
  }

  bool _isMissingRpc(PostgrestException error, String fnName) {
    final code = (error.code ?? '').trim().toUpperCase();
    final msg = error.message.toLowerCase();
    return code == 'PGRST202' ||
        code == '42883' ||
        (msg.contains(fnName) && msg.contains('could not find'));
  }
}

final trainerMonitoringRepositoryProvider =
    Provider<TrainerMonitoringRepository>((ref) {
  watchSessionUserId(ref);
  return SupabaseTrainerMonitoringRepository(
    ref.watch(supabaseClientProvider),
  );
});

/// Loads the currently signed-in trainer's assigned trainees.
final trainerAssignedTraineesProvider =
    FutureProvider.autoDispose<List<AssignedTraineeSummary>>((ref) async {
  watchSessionUserId(ref);
  return ref.watch(trainerMonitoringRepositoryProvider).fetchAssignedTrainees();
});

/// Shared selected trainee ID remembered across Trainer Performance Monitoring
/// and Trainer Progress Photos during the session, reset on logout/user switch.
final selectedTrainerTraineeIdProvider = StateProvider<String?>((ref) {
  watchSessionUserId(ref);
  return null;
});
