import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Resolved thumbnail presentation mode for an exercise card or preview strip.
enum WorkoutThumbnailKind {
  /// Validated HTTPS exercise image (or Google Drive direct thumbnail).
  image,

  /// No exercise image, but a validated YouTube video exists — uses YouTube's
  /// static HTTPS thumbnail (`img.youtube.com/vi/<id>/hqdefault.jpg`).
  youtubeVideo,

  /// No exercise image and a non-YouTube HTTPS video exists — displays a
  /// clean placeholder with a play-icon overlay.
  externalVideo,

  /// Neither valid image nor valid video exists — displays a dumbbell
  /// placeholder without a play badge.
  placeholder,
}

/// Resolved media info for rendering a lightweight workout thumbnail without
/// modifying [WorkoutExercisePrescription] or the execution flow.
class WorkoutThumbnailMedia {
  const WorkoutThumbnailMedia({
    required this.kind,
    required this.hasImage,
    required this.hasVideo,
    this.primaryUrl,
    this.fallbackUrl,
  });

  final WorkoutThumbnailKind kind;
  final bool hasImage;
  final bool hasVideo;
  final String? primaryUrl;
  final String? fallbackUrl;

  bool get hasThumbnailUrl => primaryUrl != null && primaryUrl!.isNotEmpty;
}

/// Display wrapper around an unchanged [WorkoutExercisePrescription].
class WorkoutExerciseDisplayItem {
  const WorkoutExerciseDisplayItem({
    required this.prescription,
    required this.media,
    this.muscleGroup,
    this.restSeconds,
  });

  /// Exact prescription instance passed to `onOpenExercise` unchanged.
  final WorkoutExercisePrescription prescription;

  /// Resolved thumbnail & media badge metadata.
  final WorkoutThumbnailMedia media;

  /// Optional muscle group (opportunistically read if present in the row).
  final String? muscleGroup;

  /// Optional rest interval in seconds (opportunistically read if present).
  final int? restSeconds;

  String get displayName => prescription.name.trim();
}

/// Display summary for one workout day inside a plan.
class WorkoutDayDisplaySummary {
  const WorkoutDayDisplaySummary({
    required this.selection,
    required this.dayId,
    required this.name,
    required this.dayOfWeek,
    required this.isToday,
    required this.items,
    required this.totalSets,
    required this.muscleGroups,
  });

  /// Exact selection passed to `onOpenWorkout` unchanged.
  final WorkoutPlanSelection selection;

  final String dayId;
  final String name;
  final int? dayOfWeek;
  final bool isToday;
  final List<WorkoutExerciseDisplayItem> items;
  final int totalSets;
  final List<String> muscleGroups;

  int get exerciseCount => items.length;
  bool get hasExercises => items.isNotEmpty;

  String resolvedTitle(AppLocalizations l10n) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    if (dayOfWeek != null && dayOfWeek! >= 0 && dayOfWeek! < 7) {
      return WorkoutPlanDisplayHelper.weekdayFull(dayOfWeek!, l10n);
    }
    return l10n.text('workout day');
  }
}

/// Display summary for one assigned workout plan.
class WorkoutPlanDisplaySummary {
  const WorkoutPlanDisplaySummary({
    required this.id,
    required this.name,
    required this.durationType,
    required this.isActive,
    required this.isCurrent,
    required this.days,
    required this.totalExercises,
    required this.todayDayIndex,
    required this.previewMedia,
    this.startDate,
    this.endDate,
    this.estimatedDurationMinutes,
  });

  final String id;
  final String name;
  final String durationType;
  final bool isActive;
  final bool isCurrent;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? estimatedDurationMinutes;
  final List<WorkoutDayDisplaySummary> days;
  final int totalExercises;
  final int? todayDayIndex;
  final List<WorkoutThumbnailMedia> previewMedia;

  bool get hasDays => days.isNotEmpty;
  bool get hasTodayWorkout => todayDayIndex != null;
  int get defaultSelectedDayIndex => todayDayIndex ?? 0;

  factory WorkoutPlanDisplaySummary.fromRow(
    Map<String, dynamic> plan, {
    DateTime? now,
  }) {
    final currentNow = now ?? DateTime.now();
    final todayWeekday = currentNow.weekday % 7;
    final rawDays = List<Map<String, dynamic>>.from(
      plan['workout_days'] as List? ?? const [],
    )..sort(_compareSortOrder);

    final isActive = plan['is_active'] != false;
    final startDate = _parseDate(plan['start_date']);
    final endDate = _parseDate(plan['end_date']);
    final isCurrent = isActive &&
        WorkoutPlanDisplayHelper.isWithinDateRange(
          now: currentNow,
          startDate: startDate,
          endDate: endDate,
          rawStart: plan['start_date'],
          rawEnd: plan['end_date'],
        );

    final daySummaries = <WorkoutDayDisplaySummary>[];
    int? todayDayIndex;
    var totalExercises = 0;

    for (var i = 0; i < rawDays.length; i++) {
      final rawDay = rawDays[i];
      final selection = WorkoutPlanSelection.fromRows(plan, rawDay);
      final rawExercises = List<Map<String, dynamic>>.from(
        rawDay['workout_plan_exercises'] as List? ?? const [],
      )..sort(_compareSortOrder);

      final items = <WorkoutExerciseDisplayItem>[];
      var daySets = 0;
      final muscleGroups = <String>[];
      final seenMuscles = <String>{};

      for (var j = 0; j < selection.exercises.length; j++) {
        final prescription = selection.exercises[j];
        final rawRow = j < rawExercises.length ? rawExercises[j] : null;
        final rawExercise = rawRow?['exercise'] is Map
            ? Map<String, dynamic>.from(rawRow!['exercise'] as Map)
            : null;

        final muscle = _cleanOptionalString(
          rawExercise?['muscle_group'] ?? rawRow?['muscle_group'],
        );
        final restSeconds = _parsePositiveInt(
          rawRow?['rest_seconds'] ?? rawRow?['rest_time_seconds'],
        );

        if (prescription.sets > 0) {
          daySets += prescription.sets;
        }
        if (muscle != null) {
          final normalized = muscle.toLowerCase();
          if (seenMuscles.add(normalized)) {
            muscleGroups.add(muscle);
          }
        }

        items.add(
          WorkoutExerciseDisplayItem(
            prescription: prescription,
            media: WorkoutPlanDisplayHelper.resolveThumbnail(
              imageUrl: prescription.imageUrl,
              videoUrl: prescription.videoUrl,
            ),
            muscleGroup: muscle,
            restSeconds: restSeconds,
          ),
        );
      }

      final dayOfWeek = selection.dayOfWeek;
      final isToday = isCurrent && dayOfWeek == todayWeekday;
      if (isToday && todayDayIndex == null) {
        todayDayIndex = i;
      }

      totalExercises += items.length;
      daySummaries.add(
        WorkoutDayDisplaySummary(
          selection: selection,
          dayId: selection.dayId.isNotEmpty ? selection.dayId : 'day-$i',
          name: selection.dayName,
          dayOfWeek: dayOfWeek,
          isToday: isToday,
          items: List.unmodifiable(items),
          totalSets: daySets,
          muscleGroups: List.unmodifiable(muscleGroups),
        ),
      );
    }

    final previewMedia = WorkoutPlanDisplayHelper.collectPreviewMedia(
      daySummaries,
      maxItems: 4,
    );

    return WorkoutPlanDisplaySummary(
      id: '${plan['id'] ?? ''}',
      name: (plan['name'] as String?)?.trim() ?? '',
      durationType: (plan['duration_type'] as String?)?.trim().toLowerCase() ?? '',
      isActive: isActive,
      isCurrent: isCurrent,
      startDate: startDate,
      endDate: endDate,
      estimatedDurationMinutes: _parsePositiveInt(
        plan['estimated_duration_minutes'] ?? plan['estimated_duration'],
      ),
      days: List.unmodifiable(daySummaries),
      totalExercises: totalExercises,
      todayDayIndex: todayDayIndex,
      previewMedia: List.unmodifiable(previewMedia),
    );
  }
}

/// Pure, unit-testable helper for workout plan display calculations,
/// thumbnail fallback resolution, and localized formatting.
class WorkoutPlanDisplayHelper {
  const WorkoutPlanDisplayHelper._();

  static const List<String> _fullWeekdays = <String>[
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  static const List<String> _shortWeekdays = <String>[
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  static const Map<String, String> _muscleGroupKeys = <String, String>{
    'chest': 'Chest',
    'back': 'Back (muscle)',
    'legs': 'Legs',
    'shoulders': 'Shoulders',
    'arms': 'Arms',
    'biceps': 'Biceps',
    'triceps': 'Triceps',
    'core': 'Core',
    'abs': 'Core',
    'glutes': 'Glutes',
    'calves': 'Calves',
    'cardio': 'Cardio',
    'full_body': 'Full body',
    'full body': 'Full body',
    'upper_body': 'Upper body',
    'upper body': 'Upper body',
    'lower_body': 'Lower body',
    'lower body': 'Lower body',
  };

  /// Mirrors Web's Exercise Library media priority while enforcing HTTPS-only:
  /// 1. Exercise image (`ExerciseImageUrls.resolve`, including Drive CDN).
  /// 2. Validated YouTube video thumbnail (`img.youtube.com/vi/<id>/hqdefault.jpg`).
  /// 3. External HTTPS video placeholder with play overlay.
  /// 4. Dumbbell placeholder without play overlay.
  static WorkoutThumbnailMedia resolveThumbnail({
    required String? imageUrl,
    required String? videoUrl,
  }) {
    final image = ExerciseImageUrls.resolve(imageUrl);
    final video = ExerciseVideoTarget.parse(videoUrl);
    final hasVideo = video.kind == ExerciseVideoKind.youtube ||
        video.kind == ExerciseVideoKind.externalHttps;

    if (image != null) {
      return WorkoutThumbnailMedia(
        kind: WorkoutThumbnailKind.image,
        hasImage: true,
        hasVideo: hasVideo,
        primaryUrl: image.thumbnailUrl,
        fallbackUrl: image.thumbnailFallbackUrl,
      );
    }

    if (video.kind == ExerciseVideoKind.youtube &&
        video.youtubeVideoId != null) {
      final id = video.youtubeVideoId!;
      return WorkoutThumbnailMedia(
        kind: WorkoutThumbnailKind.youtubeVideo,
        hasImage: false,
        hasVideo: true,
        primaryUrl: 'https://img.youtube.com/vi/$id/hqdefault.jpg',
        fallbackUrl: 'https://img.youtube.com/vi/$id/default.jpg',
      );
    }

    if (video.kind == ExerciseVideoKind.externalHttps) {
      return const WorkoutThumbnailMedia(
        kind: WorkoutThumbnailKind.externalVideo,
        hasImage: false,
        hasVideo: true,
      );
    }

    return const WorkoutThumbnailMedia(
      kind: WorkoutThumbnailKind.placeholder,
      hasImage: false,
      hasVideo: false,
    );
  }

  /// Selects the best default plan index:
  /// 1. First current plan that has today's workout.
  /// 2. First current/active plan.
  /// 3. Index 0.
  static int defaultPlanIndex(List<WorkoutPlanDisplaySummary> plans) {
    if (plans.isEmpty) return 0;
    final withToday = plans.indexWhere((p) => p.isCurrent && p.hasTodayWorkout);
    if (withToday >= 0) return withToday;
    final current = plans.indexWhere((p) => p.isCurrent);
    if (current >= 0) return current;
    return 0;
  }

  /// Collects up to [maxItems] preview thumbnails across a plan's days,
  /// prioritizing exercises that have real image/video thumbnails before
  /// placeholders while deduplicating identical URLs.
  static List<WorkoutThumbnailMedia> collectPreviewMedia(
    List<WorkoutDayDisplaySummary> days, {
    int maxItems = 4,
  }) {
    final withThumbnails = <WorkoutThumbnailMedia>[];
    final fallbacks = <WorkoutThumbnailMedia>[];
    final seenUrls = <String>{};

    for (final day in days) {
      for (final item in day.items) {
        final media = item.media;
        if (media.hasThumbnailUrl) {
          if (seenUrls.add(media.primaryUrl!)) {
            withThumbnails.add(media);
          }
        } else {
          fallbacks.add(media);
        }
      }
    }

    final result = <WorkoutThumbnailMedia>[
      ...withThumbnails.take(maxItems),
    ];
    if (result.length < maxItems) {
      result.addAll(fallbacks.take(maxItems - result.length));
    }
    return result;
  }

  static bool isWithinDateRange({
    required DateTime now,
    required DateTime? startDate,
    required DateTime? endDate,
    Object? rawStart,
    Object? rawEnd,
  }) {
    if (rawStart != null && '$rawStart'.trim().isNotEmpty && startDate == null) {
      return false;
    }
    if (rawEnd != null && '$rawEnd'.trim().isNotEmpty && endDate == null) {
      return false;
    }
    final today = DateTime(now.year, now.month, now.day);
    if (startDate != null &&
        today.isBefore(DateTime(startDate.year, startDate.month, startDate.day))) {
      return false;
    }
    if (endDate != null &&
        today.isAfter(DateTime(endDate.year, endDate.month, endDate.day))) {
      return false;
    }
    return true;
  }

  /// Formats sets and reps cleanly without returning `"—"` when missing.
  static String? formatSetsAndReps(
    int sets,
    int reps,
    AppLocalizations l10n,
  ) {
    if (sets > 0 && reps > 0) {
      return '$sets × $reps';
    }
    if (sets > 0) {
      return formatSetCount(sets, l10n);
    }
    if (reps > 0) {
      return l10n.targetReps(reps);
    }
    return null;
  }

  /// Formats an optional rest duration in seconds into a compact localized string.
  static String? formatRestDuration(int? seconds, AppLocalizations l10n) {
    if (seconds == null || seconds <= 0) return null;
    if (seconds >= 60 && seconds % 60 == 0) {
      return l10n.text(
        '{minutes} min rest',
        values: {'minutes': seconds ~/ 60},
      );
    }
    return l10n.text('{seconds}s rest', values: {'seconds': seconds});
  }

  /// Formats estimated duration in minutes when provided by the backend.
  static String? formatEstimatedDuration(int? minutes, AppLocalizations l10n) {
    if (minutes == null || minutes <= 0) return null;
    return l10n.text('{minutes} min', values: {'minutes': minutes});
  }

  /// Localizes known duration types (`weekly`, `monthly`).
  static String? localizeDurationType(String raw, AppLocalizations l10n) {
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized == 'weekly' || normalized == 'monthly') {
      final localized = l10n.text(normalized);
      if (l10n.locale.languageCode == 'en' && localized.isNotEmpty) {
        return '${localized[0].toUpperCase()}${localized.substring(1)}';
      }
      return localized;
    }
    return raw.trim();
  }

  /// Localizes common muscle group slugs; preserves unknown custom labels.
  static String localizeMuscleGroup(String raw, AppLocalizations l10n) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final key = _muscleGroupKeys[trimmed.toLowerCase()];
    if (key != null) return l10n.text(key);
    return trimmed;
  }

  /// Plural-aware workout day count for EN and AR.
  static String formatDayCount(int count, AppLocalizations l10n) {
    if (l10n.locale.languageCode == 'ar') {
      if (count <= 0) return l10n.text('No workout days');
      if (count == 1) return l10n.text('1 day');
      if (count == 2) return l10n.text('2 days');
      final mod100 = count % 100;
      if (mod100 >= 3 && mod100 <= 10) {
        return l10n.text('{count} days', values: {'count': count});
      }
      return l10n.text('{count} days (11+)', values: {'count': count});
    }
    if (count == 1) return l10n.text('1 day');
    return l10n.text('{count} days', values: {'count': count});
  }

  /// Plural-aware total sets count for EN and AR.
  static String formatSetCount(int count, AppLocalizations l10n) {
    if (l10n.locale.languageCode == 'ar') {
      if (count <= 0) return l10n.text('0 sets');
      if (count == 1) return l10n.text('1 set');
      if (count == 2) return l10n.text('2 sets');
      final mod100 = count % 100;
      if (mod100 >= 3 && mod100 <= 10) {
        return l10n.text('{count} sets', values: {'count': count});
      }
      return l10n.text('{count} sets (11+)', values: {'count': count});
    }
    if (count == 1) return l10n.text('1 set');
    return l10n.text('{count} sets', values: {'count': count});
  }

  static String weekdayFull(int dayOfWeek, AppLocalizations l10n) {
    final idx = dayOfWeek.clamp(0, 6);
    return l10n.text(_fullWeekdays[idx]);
  }

  static String weekdayShort(int dayOfWeek, AppLocalizations l10n) {
    final idx = dayOfWeek.clamp(0, 6);
    return l10n.text(_shortWeekdays[idx]);
  }
}

int _compareSortOrder(Map<String, dynamic> a, Map<String, dynamic> b) =>
    ((a['sort_order'] as num?)?.toInt() ?? 0)
        .compareTo((b['sort_order'] as num?)?.toInt() ?? 0);

DateTime? _parseDate(Object? value) {
  if (value == null) return null;
  final text = '$value'.trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text);
}

int? _parsePositiveInt(Object? value) {
  if (value == null) return null;
  final parsed = value is num ? value.toInt() : int.tryParse('$value'.trim());
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}

String? _cleanOptionalString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
