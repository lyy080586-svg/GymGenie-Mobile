import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_image_logger.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_video_panel.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/web_no_referrer_image.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

export 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
export 'package:gym_genie/features/trainee/presentation/widgets/exercise_video_panel.dart';

/// Compact, memory-bounded thumbnail for exercise rows in workout lists.
///
/// - Resolves Google Drive links to static, downsized thumbnails (`=w240`
///   directly on `lh3.googleusercontent.com`, with `drive.google.com/thumbnail`
///   fallback) so lists avoid decoding multi-MB animated GIFs.
/// - Caps decoded raster dimensions via [ResizeImage] on native platforms to
///   keep memory usage low across long exercise lists.
/// - On Flutter Web, uses an HTML `<img>` with `referrerPolicy="no-referrer"`
///   to avoid CORS redirect blocks and `Referer`-triggered HTTP 429 responses.
/// - Displays an accessible placeholder when no valid HTTPS image exists or
///   when loading fails.
class ExerciseThumbnail extends ConsumerStatefulWidget {
  const ExerciseThumbnail({
    required this.imageUrl,
    super.key,
    this.size = 56,
    this.semanticLabel,
  });

  final String? imageUrl;
  final double size;
  final String? semanticLabel;

  @override
  ConsumerState<ExerciseThumbnail> createState() => _ExerciseThumbnailState();
}

class _ExerciseThumbnailState extends ConsumerState<ExerciseThumbnail> {
  bool _useFallback = false;
  bool _failed = false;
  final Set<String> _loggedErrorUrls = <String>{};

  @override
  void didUpdateWidget(covariant ExerciseThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _useFallback = false;
      _failed = false;
      _loggedErrorUrls.clear();
    }
  }

  void _handleError({
    required String activeUrl,
    required ExerciseImageUrls resolved,
    required Object error,
    StackTrace? stackTrace,
  }) {
    final canFallback = !_useFallback && resolved.thumbnailFallbackUrl != null;
    if (_loggedErrorUrls.add(activeUrl)) {
      logExerciseImageErrorInDebug(
        surface: 'ExerciseThumbnail',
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
    final size = widget.size;
    final resolved = ExerciseImageUrls.resolve(widget.imageUrl);
    final imageOverride = ref.watch(exerciseImageProviderOverrideProvider);
    final radius = BorderRadius.circular(tokens.radiusMd);

    Widget placeholder() => Container(
          key: const ValueKey('exercise-thumbnail-placeholder'),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: tokens.surfaceVariant,
            borderRadius: radius,
            border: Border.all(color: tokens.outline),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.fitness_center_rounded,
            size: size * 0.42,
            color: tokens.onSurfaceMuted,
          ),
        );

    if (resolved == null || _failed) {
      return Semantics(
        label: widget.semanticLabel,
        image: true,
        child: placeholder(),
      );
    }

    final url = _useFallback && resolved.thumbnailFallbackUrl != null
        ? resolved.thumbnailFallbackUrl!
        : resolved.thumbnailUrl;

    final loadingIcon = Center(
      child: Icon(
        Icons.fitness_center_rounded,
        size: size * 0.36,
        color: tokens.onSurfaceMuted.withValues(alpha: 0.6),
      ),
    );

    final useWebHtmlImg =
        kIsWeb && kSupportsWebNoReferrerImage && imageOverride == null;

    final Widget imageWidget;
    if (useWebHtmlImg) {
      imageWidget = buildWebNoReferrerImage(
        key: ValueKey('exercise-thumbnail-web-image:$url'),
        url: url,
        fit: BoxFit.cover,
        semanticLabel: widget.semanticLabel ?? '',
        loadingPlaceholder: loadingIcon,
        onLoaded: () {},
        onError: (error) => _handleError(
          activeUrl: url,
          resolved: resolved,
          error: error,
        ),
      );
    } else {
      final cacheExtent = (size * 3).round().clamp(96, 256);
      final baseProvider = imageOverride?.call(url, isThumbnail: true) ??
          NetworkImage(url);
      final provider = ResizeImage(
        baseProvider,
        width: cacheExtent,
        height: cacheExtent,
      );

      imageWidget = Image(
        key: ValueKey('exercise-thumbnail-image:$url'),
        image: provider,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return loadingIcon;
        },
        errorBuilder: (_, error, stackTrace) {
          _handleError(
            activeUrl: url,
            resolved: resolved,
            error: error,
            stackTrace: stackTrace,
          );
          if (!_useFallback && resolved.thumbnailFallbackUrl != null) {
            return loadingIcon;
          }
          return placeholder();
        },
      );
    }

    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: ClipRRect(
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
    );
  }
}

/// Full-size exercise detail screen reachable from trainee workout rows.
class TraineeExerciseDetailPage extends StatelessWidget {
  const TraineeExerciseDetailPage({
    required this.prescription,
    super.key,
  });

  final WorkoutExercisePrescription prescription;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final p = prescription;
    final exerciseName = p.name.trim().isEmpty
        ? l10n.text('Exercise unavailable')
        : p.name.trim();

    return GgScaffold(
      title: l10n.text('Exercise Details'),
      constrainBody: false,
      body: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          tokens.spacingMd,
          0,
          tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: GgConstrainedContent(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExerciseMediaStage(
                imageUrl: p.imageUrl,
                semanticLabel: exerciseName,
              ),
              SizedBox(height: tokens.spacingMd),
              Text(
                exerciseName,
                style: textTheme.headlineSmall?.copyWith(
                  color: tokens.onSurface,
                ),
              ),
              if (p.sets > 0 || p.repetitions > 0) ...[
                SizedBox(height: tokens.spacingSm),
                Wrap(
                  spacing: tokens.spacingSm,
                  runSpacing: tokens.spacingXs,
                  children: [
                    GgStatusChip(
                      label: '${p.sets} ${l10n.text('sets')}',
                      tone: GgStatusTone.info,
                      icon: Icons.repeat_rounded,
                    ),
                    GgStatusChip(
                      label: '${p.repetitions} ${l10n.text('repetitions')}',
                      tone: GgStatusTone.energy,
                      icon: Icons.fitness_center_rounded,
                    ),
                  ],
                ),
              ],
              if (p.notes?.trim().isNotEmpty == true) ...[
                SizedBox(height: tokens.spacingMd),
                GgCard(
                  variant: GgCardVariant.highlighted,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.text('Trainer notes'),
                        style: textTheme.labelMedium?.copyWith(
                          color: tokens.onPrimaryContainer,
                        ),
                      ),
                      SizedBox(height: tokens.spacingXs),
                      Text(
                        p.notes!.trim(),
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: tokens.spacingMd),
              GgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Description'),
                      style: textTheme.titleMedium?.copyWith(
                        color: tokens.onSurface,
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      p.description?.trim().isNotEmpty == true
                          ? p.description!.trim()
                          : l10n.text(
                              'No description provided for this exercise.',
                            ),
                      style: textTheme.bodyMedium?.copyWith(
                        color: p.description?.trim().isNotEmpty == true
                            ? tokens.onSurface
                            : tokens.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.spacingMd),
              ExerciseVideoPanel(
                videoUrl: p.videoUrl,
                initiallyExpanded: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
