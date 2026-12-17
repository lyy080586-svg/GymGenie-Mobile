import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

class OwnerRecentRegistration {
  const OwnerRecentRegistration({
    required this.id,
    required this.name,
    required this.role,
    required this.createdAt,
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String role;
  final DateTime? createdAt;
  final String? avatarUrl;
}

class OwnerDashboardSummary {
  const OwnerDashboardSummary({
    required this.totalTrainers,
    required this.activeTrainers,
    required this.totalTrainees,
    required this.activeTrainees,
    required this.activeSubscriptions,
    required this.pausedSubscriptions,
    required this.expiredSubscriptions,
    required this.expiringSoon,
    required this.recentRegistrations,
  });

  final int totalTrainers;
  final int activeTrainers;
  final int totalTrainees;
  final int activeTrainees;
  final int activeSubscriptions;
  final int pausedSubscriptions;
  final int expiredSubscriptions;
  final int expiringSoon;
  final List<OwnerRecentRegistration> recentRegistrations;

  int get inactiveAccounts =>
      (totalTrainers - activeTrainers) + (totalTrainees - activeTrainees);
}

abstract interface class OwnerDashboardDataSource {
  Future<OwnerDashboardSummary> loadSummary();
}

class SupabaseOwnerDashboardDataSource implements OwnerDashboardDataSource {
  const SupabaseOwnerDashboardDataSource(this._client);
  final SupabaseClient _client;

  @override
  Future<OwnerDashboardSummary> loadSummary() async {
    final user = _client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const AuthException('Sign in to view the gym overview.');
    }
    final profile = await _client
        .from('profiles')
        .select('role,is_active')
        .eq('id', user.id)
        .maybeSingle();
    if (profile == null ||
        profile['role'] != 'owner' ||
        profile['is_active'] != true) {
      throw const AuthException('An active gym owner account is required.');
    }

    final today = _dateOnly(DateTime.now());
    final nextWeek = _dateOnly(DateTime.now().add(const Duration(days: 7)));
    final counts = await Future.wait<int>([
      _client.from('profiles').count(CountOption.exact).eq('role', 'trainer'),
      _client
          .from('profiles')
          .count(CountOption.exact)
          .eq('role', 'trainer')
          .eq('is_active', true),
      _client.from('profiles').count(CountOption.exact).eq('role', 'trainee'),
      _client
          .from('profiles')
          .count(CountOption.exact)
          .eq('role', 'trainee')
          .eq('is_active', true),
      _client
          .from('subscriptions')
          .count(CountOption.exact)
          .eq('status', 'active')
          .lte('start_date', today)
          .gte('end_date', today),
      _client
          .from('subscriptions')
          .count(CountOption.exact)
          .eq('status', 'paused'),
      _client
          .from('subscriptions')
          .count(CountOption.exact)
          .eq('status', 'expired'),
      _client
          .from('subscriptions')
          .count(CountOption.exact)
          .eq('status', 'active')
          .lte('start_date', today)
          .gte('end_date', today)
          .lte('end_date', nextWeek),
    ]);
    final recentRows = await _client
        .from('profiles')
        .select('id,full_name,role,created_at,avatar_url')
        .inFilter('role', const ['trainer', 'trainee'])
        .order('created_at', ascending: false)
        .limit(5);

    return OwnerDashboardSummary(
      totalTrainers: counts[0],
      activeTrainers: counts[1],
      totalTrainees: counts[2],
      activeTrainees: counts[3],
      activeSubscriptions: counts[4],
      pausedSubscriptions: counts[5],
      expiredSubscriptions: counts[6],
      expiringSoon: counts[7],
      recentRegistrations: List<Map<String, dynamic>>.from(recentRows)
          .map((row) => OwnerRecentRegistration(
                id: row['id'] as String,
                name: row['full_name'] as String? ?? '',
                role: row['role'] as String? ?? '',
                avatarUrl: row['avatar_url'] as String?,
                createdAt: DateTime.tryParse(row['created_at'] as String? ?? '')
                    ?.toLocal(),
              ))
          .toList(),
    );
  }
}

final ownerDashboardDataSourceProvider = Provider<OwnerDashboardDataSource>(
  (ref) {
    watchSessionUserId(ref);
    return SupabaseOwnerDashboardDataSource(ref.watch(supabaseClientProvider));
  },
);

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
