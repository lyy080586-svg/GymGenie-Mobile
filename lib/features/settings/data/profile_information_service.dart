import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

class ProfileInformationException implements Exception {
  const ProfileInformationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Repository contract for updating the authenticated user's editable account
/// fields (`full_name`, `phone`) on `public.profiles`.
abstract class ProfileInformationRepository {
  Future<Map<String, dynamic>> updateCurrentUser({
    required String originalFullName,
    required String originalPhone,
    required String fullName,
    required String phone,
  });
}

class ProfileInformationService implements ProfileInformationRepository {
  const ProfileInformationService(this._client);
  final SupabaseClient _client;

  static String? validateFullName(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return 'Enter your full name.';
    if (normalized.length > 120) return 'Name is too long.';
    return null;
  }

  static String? validatePhone(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return null;
    final digits = normalized.runes.where((rune) =>
        (rune >= 0x30 && rune <= 0x39) ||
        (rune >= 0x660 && rune <= 0x669) ||
        (rune >= 0x6f0 && rune <= 0x6f9));
    final allowedCharacters = RegExp(
      r'^[+0-9\u0660-\u0669\u06f0-\u06f9().\-\s]+$',
    ).hasMatch(normalized);
    if (normalized.length <= 30 && allowedCharacters && digits.length >= 5) {
      return null;
    }
    return 'Enter a valid phone number.';
  }

  @override
  Future<Map<String, dynamic>> updateCurrentUser({
    required String originalFullName,
    required String originalPhone,
    required String fullName,
    required String phone,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const ProfileInformationException('Sign in to edit your profile.');
    }

    final normalizedName = fullName.trim();
    final normalizedPhone = phone.trim();
    final nameError = validateFullName(normalizedName);
    if (nameError != null) throw ProfileInformationException(nameError);
    final phoneError = validatePhone(normalizedPhone);
    if (phoneError != null) throw ProfileInformationException(phoneError);

    try {
      final updates = <String, dynamic>{};
      if (normalizedName != originalFullName.trim()) {
        updates['full_name'] = normalizedName;
      }
      if (normalizedPhone != originalPhone.trim()) {
        updates['phone'] = normalizedPhone.isEmpty ? null : normalizedPhone;
      }

      final query = _client
          .from('profiles')
          .select('id,full_name,phone,email,role,avatar_url,is_active')
          .eq('id', user.id);
      final row = updates.isEmpty
          ? await query.maybeSingle()
          : await _client
              .from('profiles')
              .update(updates)
              .eq('id', user.id)
              .select('id,full_name,phone,email,role,avatar_url,is_active')
              .maybeSingle();
      if (row == null || row['id'] != user.id) {
        throw const ProfileInformationException(
          'The profile update was not confirmed. Refresh and try again.',
        );
      }
      return Map<String, dynamic>.from(row);
    } on PostgrestException catch (error) {
      throw ProfileInformationException(error.message);
    }
  }
}

final profileInformationRepositoryProvider =
    Provider<ProfileInformationRepository>((ref) {
  watchSessionUserId(ref);
  return ProfileInformationService(ref.watch(supabaseClientProvider));
});
