/// GymGenie — Application Constants
///
/// Centralized location for all magic numbers and string literals
/// used across the app. Keeps the codebase DRY and easy to tune.
library;

abstract final class AppConstants {
  // ── Pagination ────────────────────────────────────────────────────────
  /// Number of exercises fetched per page.
  static const int pageSize = 20;

  // ── Cache ─────────────────────────────────────────────────────────────
  /// How long cached data is considered fresh (in minutes).
  static const int cacheExpiryMinutes = 15;

  /// Hive box name for exercise cache.
  static const String exerciseCacheBox = 'exercise_cache';

  /// Hive box name for auth session cache.
  static const String authBox = 'auth_box';

  // ── Search ────────────────────────────────────────────────────────────
  /// Debounce duration for the search input (milliseconds).
  static const int searchDebounceMs = 300;

  /// Minimum characters before a search query is fired.
  static const int searchMinLength = 2;

  // ── App Info ──────────────────────────────────────────────────────────
  /// Display version synced with `pubspec.yaml`.
  static const String appVersion = '1.0.0';

  // ── Authentication ────────────────────────────────────────────────────
  /// Unified minimum password length enforced across all mobile auth flows.
  static const int passwordMinLength = 8;

  // ── Supabase Tables ───────────────────────────────────────────────────
  static const String exercisesTable = 'exercises';
  static const String exerciseImagesTable = 'exercise_images';
  static const String progressPhotosTable = 'progress_photos';

  // ── Supabase Storage Buckets ──────────────────────────────────────────
  static const String avatarsBucket = 'avatars';
  static const String progressPhotosBucket = 'progress-photos';

  // ── Supabase Queries ──────────────────────────────────────────────────
  /// Selective column list for the exercises listing screen.
  /// Avoids fetching heavy text fields until the detail screen.
  static const String exerciseListSelect =
      'id, name, muscle_group, thumbnail_url, reps, created_at';

  /// Full select with joined images for the detail screen.
  static const String exerciseDetailSelect =
      '*, exercise_images(id, image_url, step_number)';

  // ── Animation Durations ───────────────────────────────────────────────
  static const int defaultAnimationMs = 300;
  static const int fastAnimationMs = 150;

  // ── Muscle Groups ─────────────────────────────────────────────────────
  static const List<String> muscleGroups = [
    'chest',
    'back',
    'legs',
    'shoulders',
    'arms',
    'abs',
  ];
}
