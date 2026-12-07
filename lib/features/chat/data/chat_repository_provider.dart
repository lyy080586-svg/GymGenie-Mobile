import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/services/supabase_client_provider.dart';

import 'chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return SupabaseChatRepository(ref.watch(supabaseClientProvider));
});

final chatCurrentUserIdProvider = Provider<String?>(
  (ref) => ref.watch(supabaseClientProvider).auth.currentUser?.id,
);
