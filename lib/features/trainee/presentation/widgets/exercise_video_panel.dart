import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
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

/// Optional lifecycle hooks for testing modal YouTube player creation,
/// mute/unmute toggling, pausing, and disposal.
class ExerciseYoutubePlayerHooks {
  const ExerciseYoutubePlayerHooks({
    this.onCreated,
    this.onMuteChanged,
    this.onPaused,
    this.onDisposed,
  });

  final void Function(String videoId, {required bool startMuted})? onCreated;
  final void Function(String videoId, {required bool isMuted})? onMuteChanged;
  final void Function(String videoId)? onPaused;
  final void Function(String videoId)? onDisposed;
}

final exerciseYoutubePlayerBuilderProvider =
    Provider<ExerciseYoutubePlayerBuilder?>((ref) => null);

final exerciseYoutubePlayerHooksProvider =
    Provider<ExerciseYoutubePlayerHooks?>((ref) => null);

final exerciseExternalUrlLauncherProvider =
    Provider<ExerciseExternalUrlLauncher>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Secure video section for exercise detail and guided workout screens.
///
/// - Validated YouTube HTTPS links play in-app, starting muted.
/// - Other valid HTTPS links open outside the app via [url_launcher].
/// - Non-HTTPS or malformed URLs are rejected with an honest unsupported state.
/// - When [openYoutubeInModal] is `true`, YouTube links render as a static
///   thumbnail card with a play button and open the player in a modal bottom
///   sheet instead of embedding a native platform-view WebView inside a
///   scrolling list.
class ExerciseVideoPanel extends ConsumerStatefulWidget {
  const ExerciseVideoPanel({
    required this.videoUrl,
    super.key,
    this.initiallyExpanded = false,
    this.openYoutubeInModal = false,
    this.exerciseTitle,
    this.closeModalSignal,
  });

  final String? videoUrl;
  final bool initiallyExpanded;
  final bool openYoutubeInModal;
  final String? exerciseTitle;
  final Listenable? closeModalSignal;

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

  Future<void> _openYoutubeModal(
    BuildContext context,
    ExerciseVideoTarget target,
  ) async {
    await ExerciseVideoPlayerSheet.show(
      context,
      videoId: target.youtubeVideoId!,
      externalUri: target.uri!,
      title: widget.exerciseTitle,
      closeSignal: widget.closeModalSignal,
    );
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

    if (widget.openYoutubeInModal) {
      return _YoutubeThumbnailCard(
        thumbnailUrl: target.youtubeThumbnailUrl!,
        onTap: () => _openYoutubeModal(context, target),
      );
    }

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

/// Static thumbnail preview card with a play affordance that opens the
/// modal YouTube player sheet without mounting any native platform view
/// inside scrollable content.
class _YoutubeThumbnailCard extends ConsumerWidget {
  const _YoutubeThumbnailCard({
    required this.thumbnailUrl,
    required this.onTap,
  });

  final String thumbnailUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final imageOverride = ref.watch(exerciseImageProviderOverrideProvider);

    Widget buildPlaceholder() => Container(
          key: const ValueKey('exercise-video-thumbnail-placeholder'),
          color: tokens.surfaceVariant,
          alignment: Alignment.center,
          child: Icon(
            Icons.ondemand_video_rounded,
            size: 40,
            color: tokens.onSurfaceMuted.withValues(alpha: 0.45),
          ),
        );

    final Widget thumbnailLayer;
    if (imageOverride != null) {
      final provider = imageOverride(thumbnailUrl, isThumbnail: true);
      thumbnailLayer = provider == null
          ? buildPlaceholder()
          : Image(
              image: provider,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => buildPlaceholder(),
            );
    } else {
      thumbnailLayer = Image.network(
        thumbnailUrl,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: 640,
        gaplessPlayback: true,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return buildPlaceholder();
        },
        errorBuilder: (_, __, ___) => buildPlaceholder(),
      );
    }

    return Semantics(
      button: true,
      label: l10n.text('Play exercise video'),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('guided-video-card'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 176),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(color: tokens.outline),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    thumbnailLayer,
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.black.withValues(alpha: 0.52),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: tokens.primary,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: 34,
                          color: tokens.onPrimary,
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: tokens.spacingSmMd,
                      end: tokens.spacingSmMd,
                      bottom: tokens.spacingSm,
                      child: Row(
                        children: [
                          Icon(
                            Icons.play_circle_outline_rounded,
                            size: 16,
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                          SizedBox(width: tokens.spacingXs),
                          Expanded(
                            child: Text(
                              l10n.text('Tap to watch video'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal bottom sheet hosting a single in-app YouTube player instance.
///
/// Guarantees:
/// - Only one player sheet can be open at a time.
/// - Starts muted with a visible Unmute / Mute toggle button.
/// - Pauses playback if the app moves to the background.
/// - Closes and disposes its controller when dismissed, when [closeSignal]
///   fires (e.g. rest timer starts), or when the host page is left.
class ExerciseVideoPlayerSheet extends ConsumerStatefulWidget {
  const ExerciseVideoPlayerSheet({
    required this.videoId,
    required this.externalUri,
    super.key,
    this.title,
    this.closeSignal,
  });

  final String videoId;
  final Uri externalUri;
  final String? title;
  final Listenable? closeSignal;

  static bool _isOpen = false;

  /// Whether a modal video player sheet is currently open.
  static bool get isOpen => _isOpen;

  /// Opens the YouTube player in a modal bottom sheet. No-ops if a player
  /// sheet is already open so only one player instance exists at a time.
  static Future<void> show(
    BuildContext context, {
    required String videoId,
    required Uri externalUri,
    String? title,
    Listenable? closeSignal,
  }) async {
    if (_isOpen) return;
    _isOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        enableDrag: false,
        showDragHandle: false,
        backgroundColor: context.tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(context.tokens.radiusXl),
          ),
        ),
        builder: (_) => ExerciseVideoPlayerSheet(
          videoId: videoId,
          externalUri: externalUri,
          title: title,
          closeSignal: closeSignal,
        ),
      );
    } finally {
      _isOpen = false;
    }
  }

  @override
  ConsumerState<ExerciseVideoPlayerSheet> createState() =>
      _ExerciseVideoPlayerSheetState();
}

class _ExerciseVideoPlayerSheetState
    extends ConsumerState<ExerciseVideoPlayerSheet>
    with WidgetsBindingObserver {
  YoutubePlayerController? _controller;
  ExerciseYoutubePlayerHooks? _hooks;
  bool _isMuted = true;
  bool _closingFromSignal = false;
  String? _launchError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.closeSignal?.addListener(_handleCloseSignal);
    _hooks = ref.read(exerciseYoutubePlayerHooksProvider);
    _hooks?.onCreated?.call(widget.videoId, startMuted: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _pausePlayer();
      case AppLifecycleState.resumed:
        break;
    }
  }

  void _pausePlayer() {
    if (_controller != null) {
      unawaited(_controller!.pauseVideo());
    }
    _hooks?.onPaused?.call(widget.videoId);
  }

  void _handleCloseSignal() {
    if (!mounted || _closingFromSignal) return;
    _closingFromSignal = true;
    _pausePlayer();
    // Defer Navigator mutations to the next frame so firing closeSignal from a
    // host page's dispose() or ref.listen() never mutates routes while the
    // widget tree is locked in finalizeTree().
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      if (route.isCurrent) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).removeRoute(route);
      }
    });
  }

  void _toggleMute() {
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    if (_controller != null) {
      unawaited(nextMuted ? _controller!.mute() : _controller!.unMute());
    }
    _hooks?.onMuteChanged?.call(widget.videoId, isMuted: nextMuted);
  }

  Future<void> _openExternal() async {
    setState(() => _launchError = null);
    final launcher = ref.read(exerciseExternalUrlLauncherProvider);
    try {
      final launched = await launcher(widget.externalUri);
      if (!launched && mounted) {
        setState(() {
          _launchError = context.l10n.text('Could not open video link.');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _launchError = context.l10n.text('Could not open video link.');
        });
      }
    }
  }

  YoutubePlayerController _ensureController() {
    return _controller ??= YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        mute: true,
        showControls: true,
        showFullscreenButton: true,
        strictRelatedVideos: true,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.closeSignal?.removeListener(_handleCloseSignal);
    ExerciseVideoPlayerSheet._isOpen = false;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(controller.pauseVideo());
      unawaited(controller.close());
    }
    _hooks?.onDisposed?.call(widget.videoId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final overrideBuilder = ref.watch(exerciseYoutubePlayerBuilderProvider);

    final sheetTitle = (widget.title?.trim().isNotEmpty ?? false)
        ? widget.title!.trim()
        : l10n.text('Exercise video');

    final Widget playerWidget = overrideBuilder != null
        ? overrideBuilder(context, widget.videoId, startMuted: true)
        : YoutubePlayer(
            controller: _ensureController(),
            aspectRatio: 16 / 9,
          );

    return SafeArea(
      top: false,
      child: Padding(
        key: const ValueKey('exercise-video-modal-sheet'),
        padding: EdgeInsetsDirectional.fromSTEB(
          tokens.spacingMd,
          tokens.spacingSmMd,
          tokens.spacingMd,
          tokens.spacingMd,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sheetTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          color: tokens.onSurface,
                        ),
                      ),
                      SizedBox(height: tokens.spacingXs),
                      GgStatusChip(
                        key: const ValueKey('video-sheet-mute-status'),
                        label: l10n.text(_isMuted ? 'Muted' : 'Sound on'),
                        tone: _isMuted
                            ? GgStatusTone.neutral
                            : GgStatusTone.info,
                        icon: _isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                      ),
                    ],
                  ),
                ),
                SizedBox(width: tokens.spacingSm),
                IconButton(
                  key: const ValueKey('video-sheet-close-button'),
                  tooltip: l10n.text('Close'),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            SizedBox(height: tokens.spacingSmMd),
            ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: playerWidget,
              ),
            ),
            SizedBox(height: tokens.spacingMd),
            Row(
              children: [
                Expanded(
                  child: GgButton(
                    key: const ValueKey('video-sheet-mute-toggle'),
                    label: l10n.text(_isMuted ? 'Unmute' : 'Mute'),
                    icon: _isMuted
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                    variant: _isMuted
                        ? GgButtonVariant.primary
                        : GgButtonVariant.secondary,
                    minHeight: 48,
                    expand: true,
                    onPressed: _toggleMute,
                  ),
                ),
                SizedBox(width: tokens.spacingSm),
                Expanded(
                  child: GgButton(
                    key: const ValueKey('video-sheet-open-external'),
                    label: l10n.text('Open in YouTube'),
                    icon: Icons.open_in_new_rounded,
                    variant: GgButtonVariant.outlined,
                    minHeight: 48,
                    expand: true,
                    onPressed: _openExternal,
                  ),
                ),
              ],
            ),
            if (_launchError != null) ...[
              SizedBox(height: tokens.spacingSm),
              Text(
                _launchError!,
                style: textTheme.bodySmall?.copyWith(color: tokens.error),
              ),
            ],
          ],
        ),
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
