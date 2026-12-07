/// GymGenie — Progress Photo Entity
///
/// Pure domain entity representing a trainee's confidential monthly progress photo.
/// Matches the `public.progress_photos` database table structure.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';

/// Represents a single progress photo in the business domain.
class ProgressPhoto extends Equatable {
  const ProgressPhoto({
    required this.id,
    required this.traineeId,
    required this.photoType,
    required this.storagePath,
    required this.month,
    required this.year,
    required this.uploadedAt,
    this.signedUrl,
  });

  /// Primary key UUID of the progress photo record.
  final String id;

  /// The UUID of the trainee who owns this photo.
  final String traineeId;

  /// Classification: `before` or `after`.
  final PhotoType photoType;

  /// Relative path within the private `progress-photos` storage bucket.
  /// Format: `<trainee_id>/<year>/<month>/<unique_filename>`
  final String storagePath;

  /// Calendar month of the photo (1 - 12).
  final int month;

  /// Calendar year of the photo (e.g., 2026).
  final int year;

  /// Timestamp when the photo was recorded in the database.
  final DateTime uploadedAt;

  /// Temporary signed URL for viewing the private image, if resolved.
  final String? signedUrl;

  /// Returns a copy of this entity with the given fields replaced.
  ProgressPhoto copyWith({
    String? id,
    String? traineeId,
    PhotoType? photoType,
    String? storagePath,
    int? month,
    int? year,
    DateTime? uploadedAt,
    String? signedUrl,
  }) {
    return ProgressPhoto(
      id: id ?? this.id,
      traineeId: traineeId ?? this.traineeId,
      photoType: photoType ?? this.photoType,
      storagePath: storagePath ?? this.storagePath,
      month: month ?? this.month,
      year: year ?? this.year,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      signedUrl: signedUrl ?? this.signedUrl,
    );
  }

  @override
  List<Object?> get props => [
        id,
        traineeId,
        photoType,
        storagePath,
        month,
        year,
        uploadedAt,
        signedUrl,
      ];
}
