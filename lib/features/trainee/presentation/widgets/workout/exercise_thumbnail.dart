import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_image_logger.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/web_no_referrer_image.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Cached, memory-bounded workout exercise thumbnail supporting:
/// 1. Direct/Google Drive HTTPS exercise image (with Drive fallback).
/// 2. Validated YouTube static thumbnail (`hqdefault` -> `default` fallback)
///    when no image exists.
/// 3. Clean tinted dumbbell placeholder when neither image nor video thumbnail
///    is available or when loading fails.
/// 4. Subtle play-icon overlay whenever a valid HTTPS video exists.
class WorkoutExerciseThumbnail extends ConsumerStatefulWidget {
  const WorkoutExerciseThumbnail({
    required this.media,
    super.key,
    this.size = 64,
    this.semanticLabel,
    this.showPlayOverlay = true,
    this.borderRadius,
  });

  final WorkoutThumbnailMedia media;
  final double size;
  final String? semanticLabel;
  final bool showPlayOverlay;
  final BorderRadius? borderRadius;

  @override
  ConsumerState<WorkoutExerciseThumbnail> createState() =>
      _WorkoutExerciseThumbnailState();
}

class _WorkoutExerciseThumbnailState
    extends ConsumerState<WorkoutExerciseThumbnail> {
  bool _useFallback = false;
  bool _failed = false;
  final Set<String> _loggedUrls = <String>{};

  @override
  void didUpdateWidget(covariant WorkoutExerciseThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media.primaryUrl != widget.media.primaryUrl ||
        oldWidget.media.fallbackUrl != widget.media.fallbackUrl ||
        oldWidget.media.kind != widget.media.kind) {
      _useFallback = false;
      _failed = false;
      _loggedUrls.clear();
    }
  }

  void _handleError({
    required String activeUrl,
    required Object error,
    StackTrace? stackTrace,
  }) {
    final fallbackUrl = widget.media.fallbackUrl;
    final canFallback = !_useFallback &&
        fallbackUrl != null &&
        fallbackUrl.isNotEmpty &&
        fallbackUrl != activeUrl;

    if (_loggedUrls.add(activeUrl)) {
      logExerciseImageErrorInDebug(
        surface: 'WorkoutExerciseThumbnail',
        url: activeUrl,
        error: error,
        stackTrace: stackTrace,
        willRetryFallback: canFallback,
      );
    }

    if (canFallback) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_useFallback) {
          setState(() => _useFallback = true);
        }
      });
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) {
        setState(() => _failed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final size = widget.size;
    final radius = widget.borderRadius ?? BorderRadius.circular(tokens.radiusMd);
    final media = widget.media;
    final imageOverride = ref.watch(exerciseImageProviderOverrideProvider);
    final showPlay = widget.showPlayOverlay && media.hasVideo;

    final semantic = [
      if (widget.semanticLabel?.trim().isNotEmpty == true)
        widget.semanticLabel!.trim(),
      if (showPlay) l10n.text('Video available'),
    ].join(', ');

    Widget buildPlaceholder({required bool isVideoFallback}) {
      final bg = isVideoFallback
          ? tokens.primaryContainer.withValues(alpha: 0.72)
          : tokens.surfaceVariant;
      final fg = isVideoFallback
          ? tokens.onPrimaryContainer
          : tokens.onSurfaceMuted;

      return Container(
        key: ValueKey(
          isVideoFallback
              ? 'workout-thumbnail-video-placeholder'
              : 'workout-thumbnail-placeholder',
        ),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: Border.all(color: tokens.outline),
        ),
        alignment: Alignment.center,
        child: Icon(
          isVideoFallback
              ? Icons.play_circle_outline_rounded
              : Icons.fitness_center_rounded,
          size: (size * 0.44).clamp(16, 30),
          color: fg,
        ),
      );
    }

    Widget staticLoadingBox() => Container(
          width: size,
          height: size,
          color: tokens.surfaceVariant,
          alignment: Alignment.center,
          child: Icon(
            Icons.fitness_center_rounded,
            size: (size * 0.36).clamp(14, 24),
            color: tokens.onSurfaceMuted.withValues(alpha: 0.5),
          ),
        );

    Widget shimmerBox() => Shimmer.fromColors(
          baseColor: tokens.surfaceVariant,
          highlightColor: tokens.surface,
          child: Container(
            width: size,
            height: size,
            color: tokens.surfaceVariant,
          ),
        );

    Widget wrapWithPlayBadge(Widget child, {required bool hasVisualImage}) {
      if (!showPlay || !hasVisualImage) return child;
      final badgeSize = (size * 0.36).clamp(18.0, 26.0);
      return Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          PositionedDirectional(
            end: 4,
            bottom: 4,
            child: Container(
              key: const ValueKey('workout-thumbnail-play-badge'),
              width: badgeSize,
              height: badgeSize,
              decoration: BoxDecoration(
                color: tokens.primary.withValues(alpha: 0.92),
                shape: BoxShape.circle,
                border: Border.all(
                  color: tokens.onPrimary.withValues(alpha: 0.9),
                  width: 1.2,
                ),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.play_arrow_rounded,
                size: badgeSize * 0.68,
                color: tokens.onPrimary,
              ),
            ),
          ),
        ],
      );
    }

    final hasUrl = media.hasThumbnailUrl && !_failed;
    if (!hasUrl) {
      final isVideoOnly = media.hasVideo;
      return Semantics(
        label: semantic.isEmpty ? null : semantic,
        image: true,
        child: buildPlaceholder(isVideoFallback: isVideoOnly),
      );
    }

    final activeUrl = _useFallback && media.fallbackUrl != null
        ? media.fallbackUrl!
        : media.primaryUrl!;

    final overriddenProvider = imageOverride?.call(activeUrl, isThumbnail: true);
    final useWebHtmlImg =
        kIsWeb && kSupportsWebNoReferrerImage && overriddenProvider == null;
    final cacheExtent = (size * 3).round().clamp(96, 256);

    final Widget imageWidget;
    if (useWebHtmlImg) {
      imageWidget = buildWebNoReferrerImage(
        key: ValueKey('workout-thumbnail-web-image:$activeUrl'),
        url: activeUrl,
        fit: BoxFit.cover,
        semanticLabel: semantic,
        loadingPlaceholder: shimmerBox(),
        onLoaded: () {},
        onError: (error) => _handleError(activeUrl: activeUrl, error: error),
      );
    } else if (overriddenProvider != null) {
      imageWidget = Image(
        key: ValueKey('workout-thumbnail-image:$activeUrl'),
        image: ResizeImage(
          overriddenProvider,
          width: cacheExtent,
          height: cacheExtent,
        ),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return staticLoadingBox();
        },
        errorBuilder: (_, error, stackTrace) {
          _handleError(
            activeUrl: activeUrl,
            error: error,
            stackTrace: stackTrace,
          );
          if (!_useFallback && media.fallbackUrl != null) {
            return staticLoadingBox();
          }
          return buildPlaceholder(isVideoFallback: media.hasVideo);
        },
      );
    } else {
      imageWidget = CachedNetworkImage(
        key: ValueKey('workout-thumbnail-cached:$activeUrl'),
        imageUrl: activeUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: cacheExtent,
        memCacheHeight: cacheExtent,
        placeholder: (_, __) => shimmerBox(),
        errorWidget: (_, __, error) {
          _handleError(activeUrl: activeUrl, error: error);
          if (!_useFallback && media.fallbackUrl != null) {
            return shimmerBox();
          }
          return buildPlaceholder(isVideoFallback: media.hasVideo);
        },
      );
    }

    return Semantics(
      label: semantic.isEmpty ? null : semantic,
      image: true,
      child: wrapWithPlayBadge(
        ClipRRect(
          borderRadius: radius,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: radius,
              border: Border.all(color: tokens.outline),
            ),
            child: imageWidget,
          ),
        ),
        hasVisualImage: true,
      ),
    );
  }
}

/// Compact horizontal strip of up to 4 exercise thumbnails for a plan card,
/// with a `+N` badge when the plan has more exercises.
class WorkoutPreviewThumbnailStrip extends StatelessWidget {
  const WorkoutPreviewThumbnailStrip({
    required this.mediaList,
    required this.totalExercises,
    super.key,
    this.thumbnailSize = 36,
  });

  final List<WorkoutThumbnailMedia> mediaList;
  final int totalExercises;
  final double thumbnailSize;

  @override
  Widget build(BuildContext context) {
    if (mediaList.isEmpty) return const SizedBox.shrink();

    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final visible = mediaList.take(4).toList(growable: false);
    final overflowCount = totalExercises - visible.length;

    return Wrap(
      spacing: tokens.spacingXs,
      runSpacing: tokens.spacingXs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < visible.length; i++)
          WorkoutExerciseThumbnail(
            key: ValueKey('plan-preview-thumb-$i'),
            media: visible[i],
            size: thumbnailSize,
            showPlayOverlay: false,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
          ),
        if (overflowCount > 0)
          Container(
            height: thumbnailSize,
            constraints: BoxConstraints(minWidth: thumbnailSize),
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingXs,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(color: tokens.outline),
            ),
            alignment: Alignment.center,
            child: Text(
              '+$overflowCount',
              style: textTheme.labelSmall?.copyWith(
                color: tokens.onSurfaceMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
