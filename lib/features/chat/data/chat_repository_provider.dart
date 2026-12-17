import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

import 'chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  ref.watch(chatCurrentUserIdProvider);
  return SupabaseChatRepository(ref.watch(supabaseClientProvider));
});

final chatCurrentUserIdProvider = Provider<String?>((ref) {
  final authState = ref.watch(authNotifierProvider);
  if (authState.status == AuthStatus.unauthenticated) {
    return null;
  }
  return authState.user?.id ?? ref.watch(supabaseClientProvider).auth.currentUser?.id;
});
