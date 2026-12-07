/// GymGenie — Supabase Client Provider
///
/// Initializes and provides the Supabase client as a Riverpod provider.
/// The client is configured with credentials from [EnvConfig].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/config/env_config.dart';
import 'package:gym_genie/core/utils/app_logger.dart';

/// Initializes Supabase. Call once in `main()` before `runApp()`.
Future<void> initializeSupabase() async {
  AppLogger.i('Initializing Supabase...');
  await Supabase.initialize(
    url: EnvConfig.supabaseUrl,
    anonKey: EnvConfig.supabaseAnonKey,
    authOptions: const FlutterAuthClientOptions(
      // Persist auth sessions automatically.
      authFlowType: AuthFlowType.pkce,
    ),
  );
  AppLogger.i('Supabase initialized successfully.');
}

/// Provides the [SupabaseClient] singleton.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Provides the [GoTrueClient] for auth operations.
final supabaseAuthProvider = Provider<GoTrueClient>(
  (ref) => ref.watch(supabaseClientProvider).auth,
);
