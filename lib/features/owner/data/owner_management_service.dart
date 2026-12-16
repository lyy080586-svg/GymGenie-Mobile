import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/config/env_config.dart';
import 'package:gym_genie/core/constants/app_constants.dart';

class OwnerWorkflowFailure implements Exception {
  const OwnerWorkflowFailure(
    this.message, {
    this.stage,
    this.partial = false,
  });

  final String message;
  final String? stage;
  final bool partial;

  @override
  String toString() => message;
}

class SubscriptionActionResult {
  const SubscriptionActionResult({
    required this.confirmed,
    this.warning,
  });

  final bool confirmed;
  final String? warning;
}

/// Owner operations use the authenticated anon-key client and existing RLS.
/// Auth user creation is isolated so the Owner's session is never replaced.
class OwnerManagementService {
  const OwnerManagementService(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> getTrainers() async {
    final rows = await _client
        .from('profiles')
        .select('id, full_name, email, is_active')
        .eq('role', 'trainer')
        .order('full_name')
        .range(0, 199);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> getTrainee(String traineeId) async {
    final profile = await _client
        .from('profiles')
        .select(
            'id, full_name, email, phone, avatar_url, is_active, created_at')
        .eq('id', traineeId)
        .eq('role', 'trainee')
        .maybeSingle();
    if (profile == null) {
      throw const OwnerWorkflowFailure('This trainee could not be found.');
    }

    final assignment = await _client
        .from('trainer_assignments')
        .select('id, trainer_id, assigned_at')
        .eq('trainee_id', traineeId)
        .eq('is_active', true)
        .maybeSingle();
    Map<String, dynamic>? trainer;
    if (assignment != null) {
      trainer = await _client
          .from('profiles')
          .select('id, full_name, email, avatar_url, is_active')
          .eq('id', assignment['trainer_id'] as String)
          .maybeSingle();
    }

    final subscriptions = await getSubscriptions(traineeId);
    return {
      ...profile,
      'assignment': assignment,
      'trainer': trainer,
      'subscriptions': subscriptions,
    };
  }

  Future<List<Map<String, dynamic>>> getSubscriptions(String traineeId) async {
    final rows = await _client
        .from('subscriptions')
        .select(
          'id, trainee_id, start_date, end_date, renewal_date, status, created_by, created_at',
        )
        .eq('trainee_id', traineeId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> getSubscriptionHistory(
    String subscriptionId,
  ) async {
    final rows = await _client
        .from('subscription_history')
        .select(
          'id, action, previous_status, new_status, previous_end_date, new_end_date, created_at',
        )
        .eq('subscription_id', subscriptionId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> updateTraineeProfile({
    required String traineeId,
    required String fullName,
    required String phone,
    String? originalFullName,
    String? originalPhone,
    String? dateOfBirth,
    double? height,
    double? weight,
    String? goal,
    String? medicalNotes,
    bool includeTraineeFields = false,
    Map<String, dynamic>? originalTraineeFields,
  }) async {
    final normalizedName = fullName.trim();
    if (normalizedName.isEmpty || normalizedName.length > 120) {
      throw const OwnerWorkflowFailure('Enter a valid trainee name.');
    }
    final profileUpdates = <String, dynamic>{};
    if (originalFullName == null || normalizedName != originalFullName.trim()) {
      profileUpdates['full_name'] = normalizedName;
    }
    final normalizedPhone = phone.trim();
    if (originalPhone == null || normalizedPhone != originalPhone.trim()) {
      profileUpdates['phone'] =
          normalizedPhone.isEmpty ? null : normalizedPhone;
    }
    if (profileUpdates.isNotEmpty) {
      final rows = await _client
          .from('profiles')
          .update(profileUpdates)
          .eq('id', traineeId)
          .eq('role', 'trainee')
          .select('id');
      final updated = List<Map<String, dynamic>>.from(rows);
      if (updated.length != 1 || updated.single['id'] != traineeId) {
        throw const OwnerWorkflowFailure(
          'The trainee profile update was not confirmed.',
        );
      }
    }

    if (includeTraineeFields) {
      final requestedFields = <String, dynamic>{
        'date_of_birth':
            dateOfBirth?.trim().isEmpty == true ? null : dateOfBirth?.trim(),
        'height': height,
        'weight': weight,
        'goal': goal?.trim().isEmpty == true ? null : goal?.trim(),
        'medical_notes':
            medicalNotes?.trim().isEmpty == true ? null : medicalNotes?.trim(),
      };
      final traineeFields = <String, dynamic>{};
      if (originalTraineeFields == null) {
        traineeFields.addAll(requestedFields);
      } else {
        for (final entry in requestedFields.entries) {
          final previous = originalTraineeFields[entry.key];
          final next = entry.value;
          final unchanged = switch (entry.key) {
            'height' || 'weight' => _sameNumber(previous, next),
            _ => (previous as String? ?? '').trim() ==
                (next as String? ?? '').trim(),
          };
          if (!unchanged) traineeFields[entry.key] = next;
        }
      }
      if (traineeFields.isEmpty) return;
      final subProfileRows = await _client
          .from('trainee_profiles')
          .update(traineeFields)
          .eq('id', traineeId)
          .select('id');
      if (List<Map<String, dynamic>>.from(subProfileRows).isEmpty) {
        await _client.from('trainee_profiles').insert({
          'id': traineeId,
          ...traineeFields,
        });
      }
    }
  }

  /// Health-related fields are fetched only when the owner explicitly opens
  /// the edit form, not as part of the member directory or details projection.
  Future<Map<String, dynamic>> getTraineeEditableFields(
    String traineeId,
  ) async {
    final profile = await _client
        .from('profiles')
        .select('id, full_name, phone')
        .eq('id', traineeId)
        .eq('role', 'trainee')
        .maybeSingle();
    if (profile == null) {
      throw const OwnerWorkflowFailure('This trainee could not be found.');
    }
    final rows = await _client
        .from('trainee_profiles')
        .select('date_of_birth, height, weight, goal, medical_notes')
        .eq('id', traineeId)
        .maybeSingle();
    return {
      ...Map<String, dynamic>.from(profile),
      if (rows != null) ...Map<String, dynamic>.from(rows),
    };
  }

  Future<Map<String, dynamic>> getTrainerForEdit(String trainerId) async {
    final profile = await _client
        .from('profiles')
        .select('id, full_name, email, phone, role')
        .eq('id', trainerId)
        .eq('role', 'trainer')
        .maybeSingle();
    if (profile == null) {
      throw const OwnerWorkflowFailure('This trainer could not be found.');
    }
    final trainerProfile = await _client
        .from('trainer_profiles')
        .select('specialization, bio')
        .eq('id', trainerId)
        .maybeSingle();
    return {
      ...Map<String, dynamic>.from(profile),
      'specialization': trainerProfile?['specialization'],
      'bio': trainerProfile?['bio'],
    };
  }

  Future<void> updateTrainerProfile({
    required String trainerId,
    required Map<String, dynamic> originalProfile,
    required String fullName,
    required String phone,
    required String specialization,
    required String bio,
  }) async {
    final normalizedName = fullName.trim();
    if (normalizedName.isEmpty || normalizedName.length > 120) {
      throw const OwnerWorkflowFailure('Enter a valid trainer name.');
    }
    final normalizedPhone = phone.trim();
    final profileUpdates = <String, dynamic>{};
    if (normalizedName !=
        (originalProfile['full_name'] as String? ?? '').trim()) {
      profileUpdates['full_name'] = normalizedName;
    }
    if (normalizedPhone != (originalProfile['phone'] as String? ?? '').trim()) {
      profileUpdates['phone'] =
          normalizedPhone.isEmpty ? null : normalizedPhone;
    }
    if (profileUpdates.isNotEmpty) {
      final rows = await _client
          .from('profiles')
          .update(profileUpdates)
          .eq('id', trainerId)
          .eq('role', 'trainer')
          .select('id');
      final updated = List<Map<String, dynamic>>.from(rows);
      if (updated.length != 1 || updated.single['id'] != trainerId) {
        throw const OwnerWorkflowFailure(
          'The trainer profile update was not confirmed.',
        );
      }
    }

    final requestedFields = {
      'specialization':
          specialization.trim().isEmpty ? null : specialization.trim(),
      'bio': bio.trim().isEmpty ? null : bio.trim(),
    };
    final fields = <String, dynamic>{};
    for (final entry in requestedFields.entries) {
      final original = (originalProfile[entry.key] as String?)?.trim();
      if (entry.value != original) fields[entry.key] = entry.value;
    }
    if (fields.isEmpty) return;
    final subProfileRows = await _client
        .from('trainer_profiles')
        .update(fields)
        .eq('id', trainerId)
        .select('id');
    if (List<Map<String, dynamic>>.from(subProfileRows).isEmpty) {
      await _client.from('trainer_profiles').insert({
        'id': trainerId,
        ...fields,
      });
    }
  }

  Future<void> assignTrainer({
    required String traineeId,
    required String trainerId,
  }) async {
    final assignmentId = await _client.rpc(
      'assign_trainer_to_trainee',
      params: {
        'p_trainer_id': trainerId,
        'p_trainee_id': traineeId,
      },
    );
    if (assignmentId is! String || assignmentId.isEmpty) {
      throw const OwnerWorkflowFailure(
        'The trainer assignment was not confirmed by the server.',
      );
    }
  }

  Future<void> removeTrainer({required String traineeId}) async {
    await _client.rpc(
      'terminate_trainer_assignment',
      params: {'p_trainee_id': traineeId},
    );
  }

  Future<String?> createTrainee({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required DateTime startDate,
    required DateTime endDate,
    String? trainerId,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
      throw const OwnerWorkflowFailure('Enter a valid email address.');
    }
    if (password.length < AppConstants.passwordMinLength) {
      throw const OwnerWorkflowFailure(
        'The temporary password must contain at least 8 characters.',
      );
    }
    if (fullName.trim().isEmpty) {
      throw const OwnerWorkflowFailure('Enter the trainee name.');
    }
    if (endDate.isBefore(startDate)) {
      throw const OwnerWorkflowFailure(
        'The subscription end date must be on or after its start date.',
      );
    }

    final currentOwnerId = _client.auth.currentUser?.id;
    if (currentOwnerId == null) {
      throw const OwnerWorkflowFailure(
          'Your session has expired. Sign in again.');
    }

    String? traineeId;
    var stage = 'profile';
    try {
      final existing = await _client
          .from('profiles')
          .select('id, role')
          .eq('email', normalizedEmail)
          .maybeSingle();
      if (existing != null) {
        throw const OwnerWorkflowFailure(
          'This email is already linked to a GymGenie account.',
        );
      } else {
        stage = 'account';
        final isolatedAuth = GoTrueClient(
          url: '${EnvConfig.supabaseUrl}/auth/v1',
          headers: {'apikey': EnvConfig.supabaseAnonKey},
          autoRefreshToken: false,
        );
        try {
          final signup = await isolatedAuth.signUp(
            email: normalizedEmail,
            password: password,
            data: {
              'full_name': fullName.trim(),
              'phone': phone.trim().isEmpty ? null : phone.trim(),
              'role': 'trainee',
            },
          );
          traineeId = signup.user?.id;
          if (traineeId == null) {
            throw const OwnerWorkflowFailure(
              'The account service did not return a trainee account.',
              stage: 'account',
            );
          }
        } catch (error) {
          // Auth may create the user and then lose its response. Recover only
          // when the trigger-created database profile confirms a trainee.
          final recovered = await _client
              .from('profiles')
              .select('id, role')
              .eq('email', normalizedEmail)
              .maybeSingle();
          if (recovered == null || recovered['role'] != 'trainee') {
            if (error is OwnerWorkflowFailure) rethrow;
            throw OwnerWorkflowFailure(
              'The trainee account could not be confirmed: ${_safeMessage(error)}',
              stage: 'account',
            );
          }
          traineeId = recovered['id'] as String;
        }
      }

      stage = 'profile';
      await updateTraineeProfile(
        traineeId: traineeId,
        fullName: fullName,
        phone: phone,
      );

      if (trainerId != null && trainerId.isNotEmpty) {
        stage = 'assignment';
        final currentAssignment = await _client
            .from('trainer_assignments')
            .select('id, trainer_id')
            .eq('trainee_id', traineeId)
            .eq('is_active', true)
            .maybeSingle();
        if (currentAssignment?['trainer_id'] != trainerId) {
          await assignTrainer(traineeId: traineeId, trainerId: trainerId);
        }
      }

      stage = 'subscription';
      final subscription = await _client
          .from('subscriptions')
          .insert({
            'trainee_id': traineeId,
            'start_date': _dateOnly(startDate),
            'end_date': _dateOnly(endDate),
            'status': 'active',
            'created_by': currentOwnerId,
          })
          .select('id')
          .single();
      final subscriptionId = subscription['id'] as String;

      String? historyWarning;
      try {
        await _client.from('subscription_history').insert({
          'subscription_id': subscriptionId,
          'action': 'created',
          'new_status': 'active',
          'new_end_date': _dateOnly(endDate),
          'performed_by': currentOwnerId,
          'notes': 'Initial subscription created',
        });
      } catch (_) {
        historyWarning =
            'The trainee and subscription were created, but the history record was not confirmed.';
      }
      return historyWarning;
    } on OwnerWorkflowFailure {
      rethrow;
    } catch (error) {
      throw OwnerWorkflowFailure(
        'Trainee setup stopped at $stage. ${_safeMessage(error)}${traineeId == null ? '' : ' The account remains in place; refresh the trainee list and continue from trainee details.'}',
        stage: stage,
        partial: traineeId != null,
      );
    }
  }

  Future<String?> createSubscription({
    required String traineeId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    if (endDate.isBefore(startDate)) {
      throw const OwnerWorkflowFailure(
        'The subscription end date must be on or after its start date.',
      );
    }
    final ownerId = _client.auth.currentUser?.id;
    if (ownerId == null) {
      throw const OwnerWorkflowFailure(
          'Your session has expired. Sign in again.');
    }
    final row = await _client
        .from('subscriptions')
        .insert({
          'trainee_id': traineeId,
          'start_date': _dateOnly(startDate),
          'end_date': _dateOnly(endDate),
          'status': 'active',
          'created_by': ownerId,
        })
        .select('id')
        .single();
    return _createHistory(
      subscriptionId: row['id'] as String,
      ownerId: ownerId,
      action: 'created',
      newStatus: 'active',
      newEndDate: _dateOnly(endDate),
    );
  }

  Future<SubscriptionActionResult> pauseSubscription(
    Map<String, dynamic> subscription,
  ) async {
    return _updateAndRecord(
      subscription,
      updates: {
        'status': 'paused',
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      action: 'paused',
      newStatus: 'paused',
    );
  }

  Future<SubscriptionActionResult> resumeSubscription(
    Map<String, dynamic> subscription,
  ) async {
    return _updateAndRecord(
      subscription,
      updates: {
        'status': 'active',
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      action: 'activated',
      newStatus: 'active',
    );
  }

  Future<SubscriptionActionResult> cancelSubscription(
    Map<String, dynamic> subscription,
  ) async {
    final result = await _updateAndRecord(
      subscription,
      updates: {
        'status': 'cancelled',
        'updated_at': DateTime.now().toUtc().toIso8601String()
      },
      action: 'cancelled',
      newStatus: 'cancelled',
    );
    if (!result.confirmed) return result;
    final accountWarning = await _setAccountStatus(
      subscription['trainee_id'] as String,
      false,
    );
    return SubscriptionActionResult(
      confirmed: true,
      warning: _joinWarnings(result.warning, accountWarning),
    );
  }

  Future<SubscriptionActionResult> renewSubscription(
    Map<String, dynamic> subscription,
    DateTime newEndDate,
  ) async {
    final endDate = _dateOnly(newEndDate);
    final result = await _updateAndRecord(
      subscription,
      updates: {
        'end_date': endDate,
        'renewal_date': _dateOnly(DateTime.now()),
        'status': 'active',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      action: 'renewed',
      newStatus: 'active',
      newEndDate: endDate,
    );
    if (!result.confirmed) return result;
    final accountWarning = await _setAccountStatus(
      subscription['trainee_id'] as String,
      true,
    );
    return SubscriptionActionResult(
      confirmed: true,
      warning: _joinWarnings(result.warning, accountWarning),
    );
  }

  Future<SubscriptionActionResult> _updateAndRecord(
    Map<String, dynamic> subscription, {
    required Map<String, dynamic> updates,
    required String action,
    required String newStatus,
    String? newEndDate,
  }) async {
    final ownerId = _client.auth.currentUser?.id;
    if (ownerId == null) {
      throw const OwnerWorkflowFailure(
          'Your session has expired. Sign in again.');
    }
    final id = subscription['id'] as String;
    final rows = await _client
        .from('subscriptions')
        .update(updates)
        .eq('id', id)
        .select('id');
    final confirmedRows = List<Map<String, dynamic>>.from(rows);
    if (confirmedRows.length != 1 || confirmedRows.single['id'] != id) {
      return const SubscriptionActionResult(
        confirmed: false,
        warning: 'The server did not confirm exactly one subscription update.',
      );
    }

    final historyWarning = await _createHistory(
      subscriptionId: id,
      ownerId: ownerId,
      action: action,
      previousStatus: subscription['status'] as String?,
      newStatus: newStatus,
      previousEndDate: subscription['end_date'] as String?,
      newEndDate: newEndDate,
    );
    return SubscriptionActionResult(
      confirmed: true,
      warning: historyWarning,
    );
  }

  Future<String?> _createHistory({
    required String subscriptionId,
    required String ownerId,
    required String action,
    required String newStatus,
    String? previousStatus,
    String? previousEndDate,
    String? newEndDate,
  }) async {
    try {
      await _client.from('subscription_history').insert({
        'subscription_id': subscriptionId,
        'action': action,
        'previous_status': previousStatus,
        'new_status': newStatus,
        'previous_end_date': previousEndDate,
        'new_end_date': newEndDate,
        'performed_by': ownerId,
      });
      return null;
    } catch (_) {
      return 'The subscription changed, but the history record was not confirmed.';
    }
  }

  Future<String?> _setAccountStatus(String traineeId, bool active) async {
    try {
      final response = await _client.functions.invoke(
        'toggle-account-status',
        body: {'profile_id': traineeId, 'is_active': active},
      );
      if (response.status >= 200 &&
          response.status < 300 &&
          response.data is Map &&
          response.data['success'] == true) {
        return null;
      }
    } catch (_) {
      // The result is ambiguous; never retry a status transition automatically.
    }
    return 'Subscription updated, but account activation could not be confirmed. Refresh the trainee profile before retrying.';
  }
}

String _safeMessage(Object error) {
  if (error is PostgrestException) return error.message;
  if (error is AuthException) return error.message;
  return 'Check the connection and account status, then retry.';
}

bool _sameNumber(Object? first, Object? second) {
  final firstNumber = first is num ? first : num.tryParse('$first');
  final secondNumber = second is num ? second : num.tryParse('$second');
  return firstNumber == secondNumber;
}

String _dateOnly(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String? _joinWarnings(String? first, String? second) {
  if (first == null) return second;
  if (second == null) return first;
  return '$first $second';
}
