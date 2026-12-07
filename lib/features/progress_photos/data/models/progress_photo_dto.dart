/// GymGenie — Progress Photo DTO
///
/// Data Transfer Object for the `public.progress_photos` Supabase table.
/// Handles JSON serialization, database column mapping, and domain entity conversion.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/progress_photo.dart';

/// DTO for a single row in `public.progress_photos`.
class ProgressPhotoDto extends Equatable {
  const ProgressPhotoDto({
    required this.id,
    required this.traineeId,
    required this.photoType,
    required this.storagePath,
    required this.month,
    required this.year,
    required this.uploadedAt,
  });

  final String id;
  final String traineeId;
  final PhotoType photoType;
  final String storagePath;
  final int month;
  final int year;
  final DateTime uploadedAt;

  // ── JSON Deserialization ─────────────────────────────────────────────

  /// Creates a [ProgressPhotoDto] from a Supabase row map.
  factory ProgressPhotoDto.fromJson(Map<String, dynamic> json) {
    return ProgressPhotoDto(
      id: json['id'] as String,
      traineeId: json['trainee_id'] as String,
      photoType: PhotoType.fromString(json['photo_type'] as String),
      storagePath: json['storage_path'] as String,
      month: json['month'] as int,
      year: json['year'] as int,
      uploadedAt: DateTime.parse(json['uploaded_at'] as String),
    );
  }

  // ── JSON Serialization ───────────────────────────────────────────────

  /// Converts this DTO to a JSON map representing the complete table row.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'trainee_id': traineeId,
      'photo_type': photoType.toDbString(),
      'storage_path': storagePath,
      'month': month,
      'year': year,
      'uploaded_at': uploadedAt.toIso8601String(),
    };
  }

  /// Converts this DTO into an insert payload for Supabase.
  /// Omits `id` and `uploaded_at` so database defaults generate them.
  Map<String, dynamic> toInsertPayload() {
    return {
      'trainee_id': traineeId,
      'photo_type': photoType.toDbString(),
      'storage_path': storagePath,
      'month': month,
      'year': year,
    };
  }

  // ── Domain Conversion ────────────────────────────────────────────────

  /// Converts this DTO to the pure domain [ProgressPhoto] entity.
  ProgressPhoto toEntity({String? signedUrl}) {
    return ProgressPhoto(
      id: id,
      traineeId: traineeId,
      photoType: photoType,
      storagePath: storagePath,
      month: month,
      year: year,
      uploadedAt: uploadedAt,
      signedUrl: signedUrl,
    );
  }

  /// Creates a DTO from a domain entity.
  factory ProgressPhotoDto.fromEntity(ProgressPhoto entity) {
    return ProgressPhotoDto(
      id: entity.id,
      traineeId: entity.traineeId,
      photoType: entity.photoType,
      storagePath: entity.storagePath,
      month: entity.month,
      year: entity.year,
      uploadedAt: entity.uploadedAt,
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
      ];
}
