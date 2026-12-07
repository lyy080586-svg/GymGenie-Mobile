/// GymGenie — ExerciseImage Entity
///
/// Pure domain entity representing a single step-by-step image
/// associated with an exercise. No external dependencies.
library;

import 'package:equatable/equatable.dart';

/// A single instructional image for an exercise, ordered by [stepNumber].
///
/// Images are fetched via the `exercise_images` table using a foreign key
/// join on `exercise_id`. Each image has a step number indicating its
/// position in the instruction sequence.
class ExerciseImage extends Equatable {
  const ExerciseImage({
    required this.id,
    required this.exerciseId,
    required this.imageUrl,
    required this.stepNumber,
  });

  /// Unique identifier for this image record.
  final String id;

  /// The exercise this image belongs to.
  final String exerciseId;

  /// URL of the image (hosted in Supabase Storage or externally).
  final String imageUrl;

  /// The step number in the instruction sequence (1-based).
  /// Used for ordering images in the UI carousel.
  final int stepNumber;

  @override
  List<Object?> get props => [id, exerciseId, imageUrl, stepNumber];

  @override
  String toString() =>
      'ExerciseImage(id: $id, exerciseId: $exerciseId, step: $stepNumber)';
}
