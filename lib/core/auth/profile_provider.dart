import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

/// The database profile is the authority for role and account activation.
/// Auth metadata is deliberately not used to grant access to a role.
final currentProfileProvider =
    FutureProvider<Map<String, dynamic>>((ref) async {
  final authUserId =
      ref.watch(authNotifierProvider.select((state) => state.user?.id));
  final client = ref.watch(supabaseClientProvider);
  final user = client.auth.currentUser;
  if (authUserId == null ||
      user == null ||
      user.id != authUserId ||
      user.isAnonymous) {
    throw const AuthException('A GymGenie account is required.');
  }

  final row = await client
      .from('profiles')
      .select('id, email, full_name, phone, role, avatar_url, is_active')
      .eq('id', user.id)
      .maybeSingle();

  if (row == null) {
    throw const AuthException('Your GymGenie profile could not be found.');
  }

  final role = row['role'];
  if (!const {'owner', 'trainer', 'trainee'}.contains(role)) {
    throw const AuthException('Your account has an unsupported role.');
  }
  if (row['is_active'] != true) {
    throw const AuthException(
        'This GymGenie account is inactive. Contact the gym owner.');
  }
  return row;
});
