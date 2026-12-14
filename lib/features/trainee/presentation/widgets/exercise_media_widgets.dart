import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Optional test/golden override returning an [ImageProvider] for a resolved
/// URL without making network requests. Return `null` to use default behavior.
typedef ExerciseImageProviderOverride = ImageProvider? Function(
  String url, {
  required bool isThumbnail,
});

/// Optional override for building the in-app YouTube player (used in widget
/// tests and goldens where headless WebViewPlatform is unavailable).
typedef ExerciseYoutubePlayerBuilder = Widget Function(
  BuildContext context,
  String videoId, {
  required bool startMuted,
});

/// Optional override for launching external HTTPS video links.
typedef ExerciseExternalUrlLauncher = Future<bool> Function(Uri uri);

final exerciseImageProviderOverrideProvider =
    Provider<ExerciseImageProviderOverride?>((ref) => null);

final exerciseYoutubePlayerBuilderProvider =
    Provider<ExerciseYoutubePlayerBuilder?>((ref) => null);

final exerciseExternalUrlLauncherProvider =
    Provider<ExerciseExternalUrlLauncher>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Compact, memory-bounded thumbnail for exercise rows in workout lists.
///
/// - Resolves Google Drive links to static, downsized thumbnails (`sz=w240`)
///   so lists avoid decoding multi-MB animated GIFs.
/// - Caps decoded raster dimensions via [ResizeImage] to keep memory usage low
///   across long exercise lists.
/// - Displays an accessible placeholder when no valid HTTPS image exists or
///   when loading fails.
class ExerciseThumbnail extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final resolved = ExerciseImageUrls.resolve(imageUrl);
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

    if (resolved == null) {
      return Semantics(
        label: semanticLabel,
        image: true,
        child: placeholder(),
      );
    }

    final url = resolved.thumbnailUrl;
    final cacheExtent = (size * 3).round().clamp(96, 256);
    final baseProvider = imageOverride?.call(url, isThumbnail: true) ??
        NetworkImage(url);
    final provider = ResizeImage(
      baseProvider,
      width: cacheExtent,
      height: cacheExtent,
    );

    return Semantics(
      label: semanticLabel,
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
          child: Image(
            image: provider,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded || frame != null) return child;
              return Center(
                child: Icon(
                  Icons.fitness_center_rounded,
                  size: size * 0.36,
                  color: tokens.onSurfaceMuted.withValues(alpha: 0.6),
                ),
              );
            },
            errorBuilder: (_, __, ___) => placeholder(),
          ),
        ),
      ),
    );
  }
}

/// Full-size exercise detail screen reachable from trainee workout rows.
///
/// Displays:
/// - Full image / animated GIF (primary `lh3.googleusercontent.com/d/<id>`
///   with automatic fallback to `drive.google.com/thumbnail?sz=w1200`)
/// - Prescribed sets, repetitions, and trainer notes
/// - Exercise description
/// - Secure video section: validated YouTube URLs play in-app muted; other
///   valid `https://` video URLs open externally via `url_launcher`.
class TraineeExerciseDetailPage extends ConsumerStatefulWidget {
  const TraineeExerciseDetailPage({
    required this.prescription,
    super.key,
  });

  final WorkoutExercisePrescription prescription;

  @override
  ConsumerState<TraineeExerciseDetailPage> createState() =>
      _TraineeExerciseDetailPageState();
}

class _TraineeExerciseDetailPageState
    extends ConsumerState<TraineeExerciseDetailPage> {
  bool _useFallbackImage = false;
  bool _imageFailed = false;
  String? _videoLaunchError;

  Future<void> _openExternalVideo(Uri uri) async {
    setState(() => _videoLaunchError = null);
    final launcher = ref.read(exerciseExternalUrlLauncherProvider);
    try {
      final launched = await launcher(uri);
      if (!launched && mounted) {
        setState(() {
          _videoLaunchError = context.l10n.text('Could not open video link.');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _videoLaunchError = context.l10n.text('Could not open video link.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final p = widget.prescription;
    final exerciseName =
        p.name.trim().isEmpty ? l10n.text('Exercise unavailable') : p.name.trim();
    final imageUrls = ExerciseImageUrls.resolve(p.imageUrl);
    final videoTarget = ExerciseVideoTarget.parse(p.videoUrl);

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
              _buildImageStage(context, imageUrls, exerciseName),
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
              _buildVideoSection(context, videoTarget),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageStage(
    BuildContext context,
    ExerciseImageUrls? imageUrls,
    String exerciseName,
  ) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final imageOverride = ref.watch(exerciseImageProviderOverrideProvider);

    Widget missingStage() => Container(
          key: const ValueKey('exercise-detail-image-placeholder'),
          height: 200,
          decoration: BoxDecoration(
            color: tokens.surfaceVariant,
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            border: Border.all(color: tokens.outline),
          ),
          alignment: Alignment.center,
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.fitness_center_rounded,
                size: 40,
                color: tokens.onSurfaceMuted,
              ),
              SizedBox(height: tokens.spacingSm),
              Text(
                l10n.text('No exercise image available'),
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
              ),
            ],
          ),
        );

    if (imageUrls == null || _imageFailed) {
      return missingStage();
    }

    final activeUrl = _useFallbackImage && imageUrls.detailFallbackUrl != null
        ? imageUrls.detailFallbackUrl!
        : imageUrls.detailPrimaryUrl;

    // Do NOT apply ResizeImage here so animated GIF frames continue to play.
    final provider = imageOverride?.call(activeUrl, isThumbnail: false) ??
        NetworkImage(activeUrl);

    return ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusLg),
      child: Container(
        height: 240,
        width: double.infinity,
        decoration: BoxDecoration(
          color: tokens.surfaceVariant,
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          border: Border.all(color: tokens.outline),
        ),
        child: Image(
          key: ValueKey('exercise-detail-image:$activeUrl'),
          image: provider,
          fit: BoxFit.contain,
          semanticLabel: exerciseName,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) {
            if (!_useFallbackImage && imageUrls.detailFallbackUrl != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _useFallbackImage = true);
              });
              return Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tokens.primary,
                ),
              );
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_imageFailed) {
                setState(() => _imageFailed = true);
              }
            });
            return missingStage();
          },
        ),
      ),
    );
  }

  Widget _buildVideoSection(BuildContext context, ExerciseVideoTarget target) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.text('Exercise video'),
                  style: textTheme.titleMedium?.copyWith(
                    color: tokens.onSurface,
                  ),
                ),
              ),
              if (target.kind == ExerciseVideoKind.youtube)
                GgStatusChip(
                  label: l10n.text('Starts muted'),
                  tone: GgStatusTone.neutral,
                  icon: Icons.volume_off_rounded,
                ),
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          switch (target.kind) {
            ExerciseVideoKind.youtube => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    child: _MutedYoutubeVideoFrame(
                      videoId: target.youtubeVideoId!,
                    ),
                  ),
                  SizedBox(height: tokens.spacingSmMd),
                  GgButton(
                    label: l10n.text('Open in YouTube'),
                    variant: GgButtonVariant.outlined,
                    icon: Icons.open_in_new_rounded,
                    expand: true,
                    onPressed: () => _openExternalVideo(target.uri!),
                  ),
                ],
              ),
            ExerciseVideoKind.externalHttps => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.ondemand_video_rounded,
                        color: tokens.primary,
                        size: 20,
                      ),
                      SizedBox(width: tokens.spacingSm),
                      Expanded(
                        child: Text(
                          target.uri!.host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: tokens.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spacingXs),
                  Text(
                    l10n.text(
                      'This video opens outside GymGenie in your browser.',
                    ),
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                    ),
                  ),
                  SizedBox(height: tokens.spacingMd),
                  GgButton(
                    label: l10n.text('Open video'),
                    variant: GgButtonVariant.secondary,
                    icon: Icons.open_in_new_rounded,
                    expand: true,
                    onPressed: () => _openExternalVideo(target.uri!),
                  ),
                ],
              ),
            ExerciseVideoKind.none => Text(
                l10n.text('No video available for this exercise.'),
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
              ),
            ExerciseVideoKind.invalid => Container(
                key: const ValueKey('exercise-video-invalid'),
                padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
                decoration: BoxDecoration(
                  color: tokens.warningContainer,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 20,
                      color: tokens.onWarningContainer,
                    ),
                    SizedBox(width: tokens.spacingSm),
                    Expanded(
                      child: Text(
                        l10n.text('Video link is not supported.'),
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.onWarningContainer,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          },
          if (_videoLaunchError != null) ...[
            SizedBox(height: tokens.spacingSm),
            Text(
              _videoLaunchError!,
              style: textTheme.bodySmall?.copyWith(color: tokens.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _MutedYoutubeVideoFrame extends ConsumerStatefulWidget {
  const _MutedYoutubeVideoFrame({required this.videoId});

  final String videoId;

  @override
  ConsumerState<_MutedYoutubeVideoFrame> createState() =>
      _MutedYoutubeVideoFrameState();
}

class _MutedYoutubeVideoFrameState
    extends ConsumerState<_MutedYoutubeVideoFrame> {
  YoutubePlayerController? _controller;

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  YoutubePlayerController _ensureController() {
    return _controller ??= YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: false,
      params: const YoutubePlayerParams(
        mute: true,
        showControls: true,
        showFullscreenButton: true,
        strictRelatedVideos: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overrideBuilder = ref.watch(exerciseYoutubePlayerBuilderProvider);
    if (overrideBuilder != null) {
      return overrideBuilder(context, widget.videoId, startMuted: true);
    }

    return YoutubePlayer(
      controller: _ensureController(),
      aspectRatio: 16 / 9,
    );
  }
}
