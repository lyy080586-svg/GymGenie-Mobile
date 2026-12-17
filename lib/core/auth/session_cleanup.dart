/// GymGenie — Central Session Isolation & Cache Cleanup
///
/// Prevents cross-account state or private image leaks when a user signs out,
/// switches accounts, or loses their session due to expiry or revocation.
library;

import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/chat/data/chat_repository_provider.dart';
import 'package:gym_genie/features/home/presentation/widgets/role_app_shell.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/features/progress_photos/data/providers/progress_photo_providers.dart';
import 'package:gym_genie/features/settings/data/profile_information_service.dart';
import 'package:gym_genie/features/settings/data/profile_picture_service.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/data/trainee_progress_photos_repository.dart';
import 'package:gym_genie/features/trainee/data/workout_consistency_service.dart';
import 'package:gym_genie/features/trainee/data/workout_session_repository.dart';
import 'package:gym_genie/features/trainee/data/workout_sync_outbox.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';
import 'package:gym_genie/features/trainee/presentation/providers/trainee_plans_provider.dart';
import 'package:gym_genie/features/trainee/presentation/providers/trainee_progress_photos_controller.dart';
import 'package:gym_genie/features/trainer/data/trainer_monitoring_repository.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';

/// Dedicated disk cache manager for private progress photos.
///
/// Kept isolated from public exercise/food thumbnails with a short stale period
/// and emptied on every logout, session expiry, or user switch so private
/// body photos never persist on disk across accounts.
class ProgressPhotosCacheManager extends CacheManager with ImageCacheManager {
  static const String key = 'gymgenie_progress_photos_cache';

  static final ProgressPhotosCacheManager instance =
      ProgressPhotosCacheManager._();

  ProgressPhotosCacheManager._()
      : super(
          Config(
            key,
            stalePeriod: const Duration(minutes: 10),
            maxNrOfCacheObjects: 16,
          ),
        );
}

/// Provides the dedicated [BaseCacheManager] used by progress photo widgets.
/// Overridable in tests to avoid platform-channel disk I/O.
final progressPhotosCacheManagerProvider = Provider<BaseCacheManager>(
  (_) => ProgressPhotosCacheManager.instance,
);

/// Abstraction over image cache clearing so tests can verify cleanup runs on
/// logout, session revocation, and account switches.
abstract interface class SessionImageCacheCleaner {
  Future<void> clearAll();
}

class DefaultSessionImageCacheCleaner implements SessionImageCacheCleaner {
  const DefaultSessionImageCacheCleaner(this._progressPhotosCacheManager);

  final BaseCacheManager _progressPhotosCacheManager;

  @override
  Future<void> clearAll() async {
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (error) {
      AppLogger.w('In-memory image cache clear skipped: $error');
    }

    try {
      await _progressPhotosCacheManager.emptyCache();
    } catch (error) {
      AppLogger.w('Progress photos disk cache clear skipped: $error');
    }

    try {
      await DefaultCacheManager().emptyCache();
    } catch (error) {
      AppLogger.w('Default disk image cache clear skipped: $error');
    }
  }
}

final sessionImageCacheCleanerProvider = Provider<SessionImageCacheCleaner>(
  (ref) => DefaultSessionImageCacheCleaner(
    ref.watch(progressPhotosCacheManagerProvider),
  ),
);

/// Watches the authenticated user's ID from [authNotifierProvider] so
/// user-scoped providers automatically rebuild on logout, session expiry, or
/// account switch.
///
/// Returns `null` safely in isolated widget/golden tests where Supabase has
/// not been initialized and [authServiceProvider] was not overridden.
String? watchSessionUserId(Ref ref) {
  try {
    return ref.watch(authNotifierProvider.select((state) => state.user?.id));
  } catch (_) {
    return null;
  }
}

/// Widget-side counterpart to [watchSessionUserId].
String? watchSessionUserIdFromWidget(WidgetRef ref) {
  try {
    return ref.watch(authNotifierProvider.select((state) => state.user?.id));
  } catch (_) {
    return null;
  }
}

/// Watches the authentication status from [authNotifierProvider], returning
/// `null` only in isolated tests where auth is uninitialized.
AuthStatus? watchSessionAuthStatus(Ref ref) {
  try {
    return ref.watch(authNotifierProvider.select((state) => state.status));
  } catch (_) {
    return null;
  }
}

/// Viewer-scoped cache key for trainee progress photo thumbnails & previews.
String traineeProgressPhotoCacheKey({
  required String viewerId,
  required String photoId,
  required String storagePath,
}) =>
    'trainee-progress-$viewerId-$photoId-$storagePath';

/// Viewer-scoped cache key for trainer progress photo comparison views.
String trainerProgressPhotoCacheKey({
  required String viewerId,
  required String photoId,
  required String storagePath,
}) =>
    'trainer-progress-$viewerId-$photoId-$storagePath';

/// Clears all in-memory and disk image caches and invalidates every
/// user-scoped Riverpod provider on the root [ProviderContainer].
///
/// Using [ProviderContainer.invalidate] avoids circular dependency assertions
/// when invoked from [authNotifierProvider] while user-scoped providers watch
/// [authNotifierProvider].
///
/// Must run on explicit sign-out, session expiry/revocation, and any change of
/// the active authenticated user ID.
Future<void> clearSessionScopedState(ProviderContainer container) async {
  // 1. Invalidate user-scoped Riverpod providers immediately so no widget can
  //    read the previous account's snapshot on the next frame.
  container.invalidate(traineeProgressPhotosControllerProvider);
  container.invalidate(traineeProgressPhotosRepositoryProvider);
  container.invalidate(workoutConsistencyDataSourceProvider);
  container.invalidate(consistencyPeriodProvider);
  container.invalidate(traineePlansProvider);
  container.invalidate(traineePlansReaderProvider);
  container.invalidate(trainerAssignedTraineesProvider);
  container.invalidate(selectedTrainerTraineeIdProvider);
  container.invalidate(trainerMonitoringRepositoryProvider);
  container.invalidate(trainerPlanServiceProvider);
  container.invalidate(trainerTodayDataSourceProvider);
  container.invalidate(ownerDashboardDataSourceProvider);
  container.invalidate(ownerPeopleSegmentProvider);
  container.invalidate(currentProfileProvider);
  container.invalidate(profileInformationRepositoryProvider);
  container.invalidate(traineePersonalDataRepositoryProvider);
  container.invalidate(traineePersonalDataProvider);
  container.invalidate(profilePictureServiceProvider);
  container.invalidate(progressPhotoServiceProvider);
  container.invalidate(progressPhotoRepositoryProvider);
  container.invalidate(chatRepositoryProvider);
  container.invalidate(chatCurrentUserIdProvider);
  container.invalidate(workoutSessionRepositoryProvider);
  container.invalidate(workoutTrackingRemoteProvider);
  container.invalidate(workoutSyncServiceProvider);

  // 2. Purge all decoded in-memory images and disk-cached files (including the
  //    dedicated private progress-photos cache and DefaultCacheManager).
  await container.read(sessionImageCacheCleanerProvider).clearAll();
}
