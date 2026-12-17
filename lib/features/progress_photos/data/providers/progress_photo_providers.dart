/// GymGenie — Progress Photo Providers (Riverpod DI)
///
/// Wires up the progress photo data layer dependencies using Riverpod.
///
/// ```
/// SupabaseClient
///   → ProgressPhotoService
///     → ProgressPhotoRepositoryImpl
///       → IProgressPhotoRepository
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/features/progress_photos/data/repositories/progress_photo_repository_impl.dart';
import 'package:gym_genie/features/progress_photos/data/services/progress_photo_service.dart';
import 'package:gym_genie/features/progress_photos/domain/repositories/i_progress_photo_repository.dart';

/// Provides the [ProgressPhotoService] instance configured with the Supabase client.
final progressPhotoServiceProvider = Provider<ProgressPhotoService>((ref) {
  watchSessionUserId(ref);
  return ProgressPhotoServiceImpl(ref.watch(supabaseClientProvider));
});

/// Provides the [IProgressPhotoRepository] domain contract.
final progressPhotoRepositoryProvider = Provider<IProgressPhotoRepository>(
  (ref) => ProgressPhotoRepositoryImpl(ref.watch(progressPhotoServiceProvider)),
);
