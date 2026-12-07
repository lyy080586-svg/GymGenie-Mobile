import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

enum AccountStatusFailure {
  authentication,
  authorization,
  validation,
  conflict,
  network,
  server
}

class AccountStatusResult {
  const AccountStatusResult.success()
      : confirmed = true,
        failure = null,
        message = null;

  const AccountStatusResult.failure(this.failure, [this.message])
      : confirmed = false;

  final bool confirmed;
  final AccountStatusFailure? failure;
  final String? message;
}

/// Uses the same owner-authorized Edge Function as the Web app. Never falls
/// back to a direct profile write because status transitions also synchronize
/// Supabase Auth and the profile status state machine.
class AccountStatusService {
  const AccountStatusService(this._client);

  final SupabaseClient _client;

  Future<AccountStatusResult> setActive({
    required String profileId,
    required bool isActive,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'toggle-account-status',
        body: {'profile_id': profileId, 'is_active': isActive},
      );
      return parseResponse(
        status: response.status,
        data: response.data,
        requestedActive: isActive,
      );
    } on FunctionException catch (error) {
      return parseResponse(
        status: error.status,
        data: error.details,
        requestedActive: isActive,
        fallbackMessage: error.reasonPhrase,
      );
    } catch (error) {
      return AccountStatusResult.failure(
        AccountStatusFailure.network,
        error is AuthException ? error.message : null,
      );
    }
  }

  static AccountStatusResult parseResponse({
    required int status,
    required Object? data,
    required bool requestedActive,
    String? fallbackMessage,
  }) {
    final body = _asMap(data);
    if (status >= 200 &&
        status < 300 &&
        body?['success'] == true &&
        (body?['is_active'] == null || body?['is_active'] == requestedActive)) {
      return const AccountStatusResult.success();
    }
    return AccountStatusResult.failure(
      _failureForStatus(status),
      body?['error'] as String? ?? fallbackMessage,
    );
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static AccountStatusFailure _failureForStatus(int status) => switch (status) {
        401 => AccountStatusFailure.authentication,
        403 => AccountStatusFailure.authorization,
        400 || 422 => AccountStatusFailure.validation,
        409 || 423 => AccountStatusFailure.conflict,
        0 => AccountStatusFailure.network,
        >= 500 => AccountStatusFailure.server,
        _ => AccountStatusFailure.server,
      };
}
