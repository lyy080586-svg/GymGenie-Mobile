/// GymGenie — Exercise Card Widget
///
/// A premium card displaying exercise name, muscle group, reps,
/// and a thumbnail image. Used in the exercise list screen.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';

/// A horizontally-oriented card for an exercise list item.
class ExerciseCard extends StatelessWidget {
  const ExerciseCard({super.key, required this.exercise});

  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pushNamed(
        AppRoutes.exerciseDetail,
        arguments: exercise.id,
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: AppTheme.spacingMd),
        decoration: BoxDecoration(
          color: context.tokens.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: context.tokens.surfaceVariant, width: 0.5),
        ),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(AppTheme.radiusMd),
              ),
              child: SizedBox(
                width: 100,
                height: 100,
                child: exercise.thumbnailUrl != null
                    ? CachedNetworkImage(
                        imageUrl: exercise.thumbnailUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          color: context.tokens.surfaceVariant,
                          child: Icon(
                            Icons.fitness_center_rounded,
                            color: context.tokens.onSurfaceMuted,
                          ),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: context.tokens.surfaceVariant,
                          child: Icon(
                            Icons.broken_image_rounded,
                            color: context.tokens.onSurfaceMuted,
                          ),
                        ),
                      )
                    : Container(
                        color: context.tokens.surfaceVariant,
                        child: Icon(
                          Icons.fitness_center_rounded,
                          color: context.tokens.onSurfaceMuted,
                          size: 32,
                        ),
                      ),
              ),
            ),

            // Content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      exercise.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppTheme.spacingXs),
                    // Muscle group badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.tokens.primary.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      ),
                      child: Text(
                        exercise.muscleGroupDisplay,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: context.tokens.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    if (exercise.reps != null) ...[
                      const SizedBox(height: AppTheme.spacingXs),
                      Text(
                        exercise.reps!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.tokens.onSurfaceMuted,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Arrow
            Padding(
              padding: EdgeInsets.only(right: AppTheme.spacingMd),
              child: Icon(
                Icons.chevron_right_rounded,
                color: context.tokens.onSurfaceMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
