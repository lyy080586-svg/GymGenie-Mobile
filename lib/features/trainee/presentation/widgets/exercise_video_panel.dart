import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Optional override for building the in-app YouTube player (used in widget
/// tests and goldens where headless WebViewPlatform is unavailable).
typedef ExerciseYoutubePlayerBuilder = Widget Function(
  BuildContext context,
  String videoId, {
  required bool startMuted,
});

/// Optional override for launching external HTTPS video links.
typedef ExerciseExternalUrlLauncher = Future<bool> Function(Uri uri);

final exerciseYoutubePlayerBuilderProvider =
    Provider<ExerciseYoutubePlayerBuilder?>((ref) => null);

final exerciseExternalUrlLauncherProvider =
    Provider<ExerciseExternalUrlLauncher>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Secure video section for exercise detail and guided workout screens.
///
/// - Validated YouTube HTTPS links play in-app, starting muted.
/// - Other valid HTTPS links open outside the app via [url_launcher].
/// - Non-HTTPS or malformed URLs are rejected with an honest unsupported state.
/// - When [initiallyExpanded] is `false`, YouTube links render behind a
///   collapsible "Watch demo video" button so an iframe is not mounted on
///   every set automatically.
class ExerciseVideoPanel extends ConsumerStatefulWidget {
  const ExerciseVideoPanel({
    required this.videoUrl,
    super.key,
    this.initiallyExpanded = false,
  });

  final String? videoUrl;
  final bool initiallyExpanded;

  @override
  ConsumerState<ExerciseVideoPanel> createState() => _ExerciseVideoPanelState();
}

class _ExerciseVideoPanelState extends ConsumerState<ExerciseVideoPanel> {
  late bool _expanded = widget.initiallyExpanded;
  String? _videoLaunchError;

  @override
  void didUpdateWidget(covariant ExerciseVideoPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _expanded = widget.initiallyExpanded;
      _videoLaunchError = null;
    }
  }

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
    final target = ExerciseVideoTarget.parse(widget.videoUrl);

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spacingSm,
            runSpacing: tokens.spacingXs,
            children: [
              Text(
                l10n.text('Exercise video'),
                style: textTheme.titleMedium?.copyWith(
                  color: tokens.onSurface,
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
            ExerciseVideoKind.youtube => _buildYoutubeBody(context, target),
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

  Widget _buildYoutubeBody(BuildContext context, ExerciseVideoTarget target) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    if (!_expanded) {
      return GgButton(
        label: l10n.text('Watch demo video'),
        variant: GgButtonVariant.outlined,
        icon: Icons.play_circle_outline_rounded,
        expand: true,
        onPressed: () => setState(() => _expanded = true),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          child: _MutedYoutubeVideoFrame(videoId: target.youtubeVideoId!),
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
  void didUpdateWidget(covariant _MutedYoutubeVideoFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId) {
      _controller?.close();
      _controller = null;
    }
  }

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
