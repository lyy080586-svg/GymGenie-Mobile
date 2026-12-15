import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_video_panel.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

export 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
export 'package:gym_genie/features/trainee/presentation/widgets/exercise_video_panel.dart';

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
