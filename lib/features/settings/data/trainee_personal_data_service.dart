/// GymGenie — Trainee Personal Data Service
///
/// Loads and updates a trainee's own physical and fitness attributes stored in
/// `public.trainee_profiles` (`height`, `weight`, `date_of_birth`, `goal`,
/// `medical_notes`). Never modifies privileged columns on `public.profiles`.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/errors/exception_mapper.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Immutable snapshot of a trainee's editable personal data in
/// `public.trainee_profiles`.
class TraineePersonalData {
  const TraineePersonalData({
    this.heightCm,
    this.weightKg,
    this.dateOfBirth,
    this.goal,
    this.medicalNotes,
  });

  final double? heightCm;
  final double? weightKg;
  final DateTime? dateOfBirth;
  final String? goal;
  final String? medicalNotes;

  factory TraineePersonalData.fromMap(Map<String, dynamic> map) {
    return TraineePersonalData(
      heightCm: _parseNum(map['height']),
      weightKg: _parseNum(map['weight']),
      dateOfBirth: _parseDate(map['date_of_birth']),
      goal: _normalizeOptionalText(map['goal'] as String?),
      medicalNotes: _normalizeOptionalText(map['medical_notes'] as String?),
    );
  }

  static double? _parseNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) {
      return DateTime(value.year, value.month, value.day);
    }
    if (value is String && value.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(value.trim());
      if (parsed != null) {
        return DateTime(parsed.year, parsed.month, parsed.day);
      }
    }
    return null;
  }

  static String? _normalizeOptionalText(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// ISO `YYYY-MM-DD` date string suitable for Postgres `DATE` columns.
  String? get formattedDateOfBirth {
    final dob = dateOfBirth;
    if (dob == null) return null;
    final y = dob.year.toString().padLeft(4, '0');
    final m = dob.month.toString().padLeft(2, '0');
    final d = dob.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  bool equalsValues(TraineePersonalData other) {
    return _sameDouble(heightCm, other.heightCm) &&
        _sameDouble(weightKg, other.weightKg) &&
        formattedDateOfBirth == other.formattedDateOfBirth &&
        _normalizeOptionalText(goal) == _normalizeOptionalText(other.goal) &&
        _normalizeOptionalText(medicalNotes) ==
            _normalizeOptionalText(other.medicalNotes);
  }

  static bool _sameDouble(double? a, double? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null) return false;
    return (a - b).abs() < 0.005;
  }
}

/// Pure validation & formatting helpers for trainee personal measurements.
abstract final class TraineePersonalDataValidator {
  static const double minHeightCm = 100.0;
  static const double maxHeightCm = 250.0;
  static const double minWeightKg = 30.0;
  static const double maxWeightKg = 300.0;
  static const int maxGoalLength = 500;
  static const int maxMedicalNotesLength = 1000;

  /// Normalizes Arabic-Indic digits (`٠-٩`), Eastern Arabic digits (`۰-۹`),
  /// Arabic decimal separator (`٫`), and commas into ASCII numeric text.
  static String normalizeNumericInput(String raw) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const easternArabic = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (final rune in raw.trim().runes) {
      final ch = String.fromCharCode(rune);
      final idx1 = arabicIndic.indexOf(ch);
      if (idx1 != -1) {
        buffer.write(idx1);
        continue;
      }
      final idx2 = easternArabic.indexOf(ch);
      if (idx2 != -1) {
        buffer.write(idx2);
        continue;
      }
      if (ch == '٫' || ch == ',') {
        buffer.write('.');
        continue;
      }
      buffer.write(ch);
    }
    return buffer.toString();
  }

  static double? parseDecimal(String? raw) {
    if (raw == null) return null;
    final normalized = normalizeNumericInput(raw);
    if (normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }

  /// Formats a numeric value cleanly (e.g. `175.0` -> `175`, `72.5` -> `72.5`).
  static String formatDecimal(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  /// Returns an English localization key when invalid, or `null` when valid.
  static String? validateHeight(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final value = parseDecimal(raw);
    if (value == null || !value.isFinite) {
      return 'Enter a valid number for height.';
    }
    if (value < minHeightCm || value > maxHeightCm) {
      return 'Height must be between 100 and 250 cm.';
    }
    return null;
  }

  /// Returns an English localization key when invalid, or `null` when valid.
  static String? validateWeight(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final value = parseDecimal(raw);
    if (value == null || !value.isFinite) {
      return 'Enter a valid number for weight.';
    }
    if (value < minWeightKg || value > maxWeightKg) {
      return 'Weight must be between 30 and 300 kg.';
    }
    return null;
  }

  static String? validateGoal(String? raw) {
    if (raw == null) return null;
    if (raw.trim().length > maxGoalLength) {
      return 'Fitness goal must be 500 characters or fewer.';
    }
    return null;
  }

  static String? validateMedicalNotes(String? raw) {
    if (raw == null) return null;
    if (raw.trim().length > maxMedicalNotesLength) {
      return 'Medical notes must be 1000 characters or fewer.';
    }
    return null;
  }
}

/// Repository contract for reading and saving the active trainee's personal data.
abstract class TraineePersonalDataRepository {
  Future<TraineePersonalData> fetchCurrentTraineeData();
  Future<TraineePersonalData> saveCurrentTraineeData(TraineePersonalData data);
}

/// Supabase-backed implementation that calls the least-privilege
/// `public.update_my_profile(...)` SECURITY INVOKER RPC (migration 00029),
/// falling back to a direct own-row update on `public.trainee_profiles` ONLY
/// when the RPC has not yet been deployed to the database.
class SupabaseTraineePersonalDataRepository
    implements TraineePersonalDataRepository {
  SupabaseTraineePersonalDataRepository(
    this._client, {
    Duration requestTimeout = const Duration(seconds: 20),
  }) : _requestTimeout = requestTimeout;

  final SupabaseClient _client;
  final Duration _requestTimeout;

  @override
  Future<TraineePersonalData> fetchCurrentTraineeData() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const app.SessionExpiredException();
    }

    try {
      final row = await _client
          .from('trainee_profiles')
          .select('date_of_birth, height, weight, goal, medical_notes')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(_requestTimeout);

      return TraineePersonalData.fromMap(row ?? const <String, dynamic>{});
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }
  }

  @override
  Future<TraineePersonalData> saveCurrentTraineeData(
    TraineePersonalData data,
  ) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const app.SessionExpiredException();
    }

    _assertValidData(data);

    final roundedHeight = data.heightCm != null
        ? double.parse(data.heightCm!.toStringAsFixed(2))
        : null;
    final roundedWeight = data.weightKg != null
        ? double.parse(data.weightKg!.toStringAsFixed(2))
        : null;
    final dob = data.formattedDateOfBirth;
    final goal = TraineePersonalData._normalizeOptionalText(data.goal);
    final medicalNotes =
        TraineePersonalData._normalizeOptionalText(data.medicalNotes);

    try {
      final rpcResult = await _client.rpc(
        'update_my_profile',
        params: {
          'p_height': roundedHeight,
          'p_weight': roundedWeight,
          'p_date_of_birth': dob,
          'p_goal': goal,
          'p_medical_notes': medicalNotes,
        },
      ).timeout(_requestTimeout);

      if (rpcResult is Map) {
        return TraineePersonalData.fromMap(
          rpcResult.map((key, value) => MapEntry('$key', value)),
        );
      }
      return TraineePersonalData(
        heightCm: roundedHeight,
        weightKg: roundedWeight,
        dateOfBirth: data.dateOfBirth,
        goal: goal,
        medicalNotes: medicalNotes,
      );
    } on PostgrestException catch (e, st) {
      if (_isMissingUpdateMyProfileRpc(e)) {
        AppLogger.w(
          'RPC update_my_profile not found; falling back to direct trainee_profiles save.',
          error: e,
        );
        return _saveDirectToTraineeProfiles(
          userId: user.id,
          height: roundedHeight,
          weight: roundedWeight,
          dateOfBirth: dob,
          goal: goal,
          medicalNotes: medicalNotes,
          rawDateOfBirth: data.dateOfBirth,
        );
      }
      throw ExceptionMapper.map(e, st);
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }
  }

  void _assertValidData(TraineePersonalData data) {
    if (data.heightCm != null &&
        (data.heightCm! < TraineePersonalDataValidator.minHeightCm ||
            data.heightCm! > TraineePersonalDataValidator.maxHeightCm)) {
      throw const app.ValidationException(
        message: 'Height must be between 100 and 250 cm.',
      );
    }
    if (data.weightKg != null &&
        (data.weightKg! < TraineePersonalDataValidator.minWeightKg ||
            data.weightKg! > TraineePersonalDataValidator.maxWeightKg)) {
      throw const app.ValidationException(
        message: 'Weight must be between 30 and 300 kg.',
      );
    }
    if (data.goal != null &&
        data.goal!.trim().length > TraineePersonalDataValidator.maxGoalLength) {
      throw const app.ValidationException(
        message: 'Fitness goal must be 500 characters or fewer.',
      );
    }
    if (data.medicalNotes != null &&
        data.medicalNotes!.trim().length >
            TraineePersonalDataValidator.maxMedicalNotesLength) {
      throw const app.ValidationException(
        message: 'Medical notes must be 1000 characters or fewer.',
      );
    }
  }

  bool _isMissingUpdateMyProfileRpc(PostgrestException error) {
    final code = (error.code ?? '').trim().toUpperCase();
    final msg = error.message.toLowerCase();
    return code == 'PGRST202' ||
        code == '42883' ||
        (msg.contains('update_my_profile') && msg.contains('could not find'));
  }

  Future<TraineePersonalData> _saveDirectToTraineeProfiles({
    required String userId,
    required double? height,
    required double? weight,
    required String? dateOfBirth,
    required String? goal,
    required String? medicalNotes,
    required DateTime? rawDateOfBirth,
  }) async {
    try {
      final payload = <String, dynamic>{
        'date_of_birth': dateOfBirth,
        'height': height,
        'weight': weight,
        'goal': goal,
        'medical_notes': medicalNotes,
      };

      final updatedRows = await _client
          .from('trainee_profiles')
          .update(payload)
          .eq('id', userId)
          .select('date_of_birth, height, weight, goal, medical_notes')
          .timeout(_requestTimeout);

      if (updatedRows.isNotEmpty) {
        return TraineePersonalData.fromMap(updatedRows.first);
      }

      final inserted = await _client
          .from('trainee_profiles')
          .insert({'id': userId, ...payload})
          .select('date_of_birth, height, weight, goal, medical_notes')
          .single()
          .timeout(_requestTimeout);

      return TraineePersonalData.fromMap(inserted);
    } catch (e, st) {
      throw ExceptionMapper.map(e, st);
    }
  }
}

final traineePersonalDataRepositoryProvider =
    Provider<TraineePersonalDataRepository>((ref) {
  watchSessionUserId(ref);
  return SupabaseTraineePersonalDataRepository(
    ref.watch(supabaseClientProvider),
  );
});

/// Loads the active trainee's body measurements & goal for Settings summary
/// chips and profile hydration. Returns `null` immediately for non-trainees.
final traineePersonalDataProvider =
    FutureProvider<TraineePersonalData?>((ref) async {
  watchSessionUserId(ref);
  final profile = await ref.watch(currentProfileProvider.future);
  if (profile['role'] != 'trainee') return null;
  final repo = ref.watch(traineePersonalDataRepositoryProvider);
  return repo.fetchCurrentTraineeData();
});
