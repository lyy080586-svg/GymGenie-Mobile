/// GymGenie — Exercise Detail Page
///
/// Full exercise detail screen showing:
/// - YouTube video player (lazy-loaded)
/// - Step-by-step image carousel
/// - Description, tips, common mistakes
/// - Reps recommendation
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import 'package:gym_genie/core/config/feature_flags.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/error_retry_widget.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise_image.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_detail_provider.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ExerciseDetailPage extends ConsumerStatefulWidget {
  const ExerciseDetailPage({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  ConsumerState<ExerciseDetailPage> createState() => _ExerciseDetailPageState();
}

class _ExerciseDetailPageState extends ConsumerState<ExerciseDetailPage> {
  YoutubePlayerController? _ytController;

  @override
  void dispose() {
    _ytController?.dispose();
    super.dispose();
  }

  /// Lazily initializes the YouTube player only when needed.
  void _initYouTubePlayer(String url) {
    if (_ytController != null) return;
    final videoId = YoutubePlayer.convertUrlToId(url);
    if (videoId == null) return;

    _ytController = YoutubePlayerController(
      initialVideoId: videoId,
      flags: const YoutubePlayerFlags(
        autoPlay: false,
        mute: false,
        enableCaption: false,
      ),
    );
    // Trigger rebuild to show the player.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(exerciseDetailProvider(widget.exerciseId));

    return Scaffold(
      body: detailAsync.when(
        loading: () => Center(
          child: CircularProgressIndicator(color: context.tokens.primary),
        ),
        error: (error, _) => SafeArea(
          child: Column(
            children: [
              AppBar(
                leading: IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                title: Text(context.l10n.text('Exercise Details')),
              ),
              Expanded(
                child: ErrorRetryWidget(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(exerciseDetailProvider(widget.exerciseId)),
                ),
              ),
            ],
          ),
        ),
        data: (exercise) {
          // Lazy-init YouTube player.
          if (exercise.hasVideo && FeatureFlags.isVideoPlayerEnabled) {
            _initYouTubePlayer(exercise.youtubeUrl!);
          }
          return _buildContent(context, exercise);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, Exercise exercise) {
    return CustomScrollView(
      slivers: [
        // ── Collapsing App Bar with thumbnail ───────────────────────
        SliverAppBar(
          expandedHeight: 200,
          pinned: true,
          leading: IconButton(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: context.tokens.imageOverlayTop,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background: exercise.thumbnailUrl != null
                ? CachedNetworkImage(
                    imageUrl: exercise.thumbnailUrl!,
                    fit: BoxFit.cover,
                    color: context.tokens.imageOverlayTop,
                    colorBlendMode: BlendMode.darken,
                    errorWidget: (_, __, ___) => Container(
                      color: context.tokens.surface,
                      child: Icon(Icons.fitness_center_rounded,
                          size: 48, color: context.tokens.onSurfaceMuted),
                    ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      gradient: context.tokens.primaryGradient,
                    ),
                    child: Icon(Icons.fitness_center_rounded,
                        size: 48, color: Colors.white),
                  ),
          ),
        ),

        // ── Content ─────────────────────────────────────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title + muscle group badge
                Text(
                  exercise.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: AppTheme.spacingSm),
                Row(
                  children: [
                    _Badge(
                      label: exercise.muscleGroupDisplay,
                      color: context.tokens.primary,
                    ),
                    if (exercise.reps != null) ...[
                      const SizedBox(width: AppTheme.spacingSm),
                      _Badge(
                        label: exercise.reps!,
                        color: context.tokens.success,
                      ),
                    ],
                  ],
                ),

                // ── YouTube Player ──────────────────────────────────
                if (_ytController != null &&
                    FeatureFlags.isVideoPlayerEnabled) ...[
                  const SizedBox(height: AppTheme.spacingLg),
                  const _SectionTitle(title: 'Video Demonstration'),
                  const SizedBox(height: AppTheme.spacingSm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    child: YoutubePlayer(
                      controller: _ytController!,
                      showVideoProgressIndicator: true,
                      progressIndicatorColor: context.tokens.primary,
                      progressColors: ProgressBarColors(
                        playedColor: context.tokens.primary,
                        handleColor: context.tokens.primary,
                      ),
                    ),
                  ),
                ],

                // ── Step-by-step Images ─────────────────────────────
                if (exercise.hasImages) ...[
                  const SizedBox(height: AppTheme.spacingLg),
                  _SectionTitle(
                    title: 'Step-by-Step Guide',
                    subtitle: '${exercise.images.length} steps',
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  _ImageCarousel(images: exercise.images),
                ],

                // ── Description ─────────────────────────────────────
                if (exercise.description != null) ...[
                  const SizedBox(height: AppTheme.spacingLg),
                  const _SectionTitle(title: 'Description'),
                  const SizedBox(height: AppTheme.spacingSm),
                  _ContentCard(content: exercise.description!),
                ],

                // ── Tips ────────────────────────────────────────────
                if (exercise.tips != null) ...[
                  const SizedBox(height: AppTheme.spacingLg),
                  const _SectionTitle(
                    title: 'Pro Tips',
                    icon: Icons.lightbulb_outline_rounded,
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  _ContentCard(
                    content: exercise.tips!,
                    accentColor: context.tokens.success,
                  ),
                ],

                // ── Common Mistakes ─────────────────────────────────
                if (exercise.mistakes != null) ...[
                  const SizedBox(height: AppTheme.spacingLg),
                  const _SectionTitle(
                    title: 'Common Mistakes',
                    icon: Icons.warning_amber_rounded,
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  _ContentCard(
                    content: exercise.mistakes!,
                    accentColor: context.tokens.error,
                  ),
                ],

                // Bottom spacing
                const SizedBox(height: AppTheme.spacingXl * 2),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════
// PRIVATE WIDGETS
// ═════════════════════════════════════════════════════════════════════════

/// Section title with optional icon and subtitle.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.subtitle,
    this.icon,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: context.tokens.onSurfaceMuted),
          const SizedBox(width: AppTheme.spacingSm),
        ],
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        if (subtitle != null) ...[
          const SizedBox(width: AppTheme.spacingSm),
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.tokens.onSurfaceMuted,
                ),
          ),
        ],
      ],
    );
  }
}

/// Colored badge for muscle group / reps.
class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

/// A styled card for text content sections.
class _ContentCard extends StatelessWidget {
  const _ContentCard({
    required this.content,
    this.accentColor,
  });

  final String content;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: context.tokens.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: accentColor != null
            ? Border(
                left: BorderSide(color: accentColor!, width: 3),
              )
            : null,
      ),
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              height: 1.6,
              color: context.tokens.onSurface.withOpacity(0.85),
            ),
      ),
    );
  }
}

/// Horizontal scrollable carousel of step-by-step images.
class _ImageCarousel extends StatelessWidget {
  const _ImageCarousel({required this.images});

  final List<ExerciseImage> images;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: images.length,
        itemBuilder: (context, index) {
          final image = images[index];
          return Padding(
            padding: EdgeInsets.only(
              right: index < images.length - 1 ? AppTheme.spacingSm : 0,
            ),
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  child: CachedNetworkImage(
                    imageUrl: image.imageUrl,
                    width: 280,
                    height: 200,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      width: 280,
                      height: 200,
                      color: context.tokens.surfaceVariant,
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.tokens.primary,
                        ),
                      ),
                    ),
                    errorWidget: (_, __, ___) => Container(
                      width: 280,
                      height: 200,
                      color: context.tokens.surfaceVariant,
                      child: Icon(
                        Icons.broken_image_rounded,
                        color: context.tokens.onSurfaceMuted,
                      ),
                    ),
                  ),
                ),
                // Step number badge
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.tokens.imageOverlayBottom,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: Text(
                      'Step ${image.stepNumber}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
