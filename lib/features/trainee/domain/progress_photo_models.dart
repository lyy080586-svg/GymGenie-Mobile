import 'package:flutter/foundation.dart';

/// Rolling 2-photo slot for trainee progress tracking.
enum ProgressPhotoSlot {
  before,
  after;

  String get dbValue => switch (this) {
        ProgressPhotoSlot.before => 'before',
        ProgressPhotoSlot.after => 'after',
      };

  static ProgressPhotoSlot? tryParse(Object? value) {
    final normalized = value?.toString().trim().toLowerCase();
    return switch (normalized) {
      'before' => ProgressPhotoSlot.before,
      'after' => ProgressPhotoSlot.after,
      _ => null,
    };
  }
}

/// Validation failure reasons for a picked progress photo before upload.
enum ProgressPhotoValidationIssue {
  empty,
  tooLarge,
  unsupportedFormat,
}

/// Thrown when a selected progress image fails client-side validation.
class ProgressPhotoValidationException implements Exception {
  const ProgressPhotoValidationException(this.issue);

  final ProgressPhotoValidationIssue issue;

  String get messageKey => switch (issue) {
        ProgressPhotoValidationIssue.empty =>
          'The selected image file is empty.',
        ProgressPhotoValidationIssue.tooLarge =>
          'Image is too large. Please choose a photo under 5 MB.',
        ProgressPhotoValidationIssue.unsupportedFormat =>
          'Unsupported image format. Please use JPEG, PNG, or WebP.',
      };

  @override
  String toString() => messageKey;
}

/// Validated image payload ready to upload to the private `progress-photos` bucket.
@immutable
class PickedProgressImage {
  const PickedProgressImage({
    required this.bytes,
    required this.mimeType,
    required this.extension,
  });

  /// Maximum allowed upload size matching the `progress-photos` bucket (5 MB).
  static const int maxFileSizeBytes = 5 * 1024 * 1024;

  final Uint8List bytes;
  final String mimeType;
  final String extension;

  /// Validates magic bytes and file size for JPEG, PNG, or WebP images.
  static PickedProgressImage fromValidatedBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const ProgressPhotoValidationException(
        ProgressPhotoValidationIssue.empty,
      );
    }
    if (bytes.length > maxFileSizeBytes) {
      throw const ProgressPhotoValidationException(
        ProgressPhotoValidationIssue.tooLarge,
      );
    }

    // JPEG magic bytes: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return PickedProgressImage(
        bytes: bytes,
        mimeType: 'image/jpeg',
        extension: 'jpg',
      );
    }

    // PNG magic bytes: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return PickedProgressImage(
        bytes: bytes,
        mimeType: 'image/png',
        extension: 'png',
      );
    }

    // WebP magic bytes: RIFF....WEBP
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return PickedProgressImage(
        bytes: bytes,
        mimeType: 'image/webp',
        extension: 'webp',
      );
    }

    throw const ProgressPhotoValidationException(
      ProgressPhotoValidationIssue.unsupportedFormat,
    );
  }
}

/// Single progress photo record with an optional short-lived signed URL.
@immutable
class TraineeProgressPhoto {
  const TraineeProgressPhoto({
    required this.id,
    required this.traineeId,
    required this.storagePath,
    required this.slot,
    required this.takenAt,
    required this.createdAt,
    this.signedUrl,
  });

  final String id;
  final String traineeId;
  final String storagePath;
  final ProgressPhotoSlot slot;
  final DateTime takenAt;
  final DateTime createdAt;
  final String? signedUrl;

  TraineeProgressPhoto copyWith({
    ProgressPhotoSlot? slot,
    String? signedUrl,
  }) {
    return TraineeProgressPhoto(
      id: id,
      traineeId: traineeId,
      storagePath: storagePath,
      slot: slot ?? this.slot,
      takenAt: takenAt,
      createdAt: createdAt,
      signedUrl: signedUrl ?? this.signedUrl,
    );
  }
}

/// Rolling Before / After progress photos snapshot for a trainee (at most 2).
@immutable
class TraineeProgressPhotosSnapshot {
  const TraineeProgressPhotosSnapshot({
    this.before,
    this.after,
  });

  static const empty = TraineeProgressPhotosSnapshot();

  final TraineeProgressPhoto? before;
  final TraineeProgressPhoto? after;

  int get count => (before != null ? 1 : 0) + (after != null ? 1 : 0);

  bool get isEmpty => count == 0;

  /// True when 2 photos are already stored, so the next upload will delete the
  /// oldest (`before`) photo and promote `after` -> `before`.
  bool get willReplaceOldest => count >= 2;

  /// Returns whether either stored photo was taken during [now]'s local month.
  bool hasPhotoForMonth(DateTime now) {
    bool matches(TraineeProgressPhoto? photo) {
      if (photo == null) return false;
      final local = photo.takenAt.toLocal();
      return local.year == now.year && local.month == now.month;
    }

    return matches(before) || matches(after);
  }

  /// Maps raw `public.progress_photos` rows + resolved signed URLs into the
  /// rolling `before` / `after` pair. Supports both `00028` (`slot`, `taken_at`)
  /// and legacy `00021` (`photo_type`, `uploaded_at`, `year`, `month`) shapes.
  factory TraineeProgressPhotosSnapshot.fromRows(
    List<Map<String, dynamic>> rows,
    Map<String, String> signedUrls,
  ) {
    if (rows.isEmpty) return TraineeProgressPhotosSnapshot.empty;

    DateTime parseDate(Object? primary, Object? fallback) {
      return DateTime.tryParse('${primary ?? ''}') ??
          DateTime.tryParse('${fallback ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    final parsed = <TraineeProgressPhoto>[];
    var hasExplicitSlots = true;

    for (final row in rows) {
      final id = '${row['id'] ?? ''}'.trim();
      final traineeId = '${row['trainee_id'] ?? ''}'.trim();
      final storagePath = '${row['storage_path'] ?? ''}'.trim();
      if (id.isEmpty || storagePath.isEmpty) continue;

      final explicitSlot = ProgressPhotoSlot.tryParse(row['slot']);
      if (explicitSlot == null) hasExplicitSlots = false;

      final takenAt = parseDate(row['taken_at'], row['uploaded_at']);
      final createdAt = parseDate(row['created_at'], row['uploaded_at']);

      parsed.add(
        TraineeProgressPhoto(
          id: id,
          traineeId: traineeId,
          storagePath: storagePath,
          slot: explicitSlot ??
              ProgressPhotoSlot.tryParse(row['photo_type']) ??
              ProgressPhotoSlot.before,
          takenAt: takenAt,
          createdAt: createdAt,
          signedUrl: signedUrls[storagePath],
        ),
      );
    }

    if (parsed.isEmpty) return TraineeProgressPhotosSnapshot.empty;

    TraineeProgressPhoto? before;
    TraineeProgressPhoto? after;

    if (hasExplicitSlots) {
      for (final photo in parsed) {
        if (photo.slot == ProgressPhotoSlot.before && before == null) {
          before = photo;
        } else if (photo.slot == ProgressPhotoSlot.after && after == null) {
          after = photo;
        }
      }
      // Defensive normalization if a single row somehow carried `after`.
      if (before == null && after != null && parsed.length == 1) {
        before = after.copyWith(slot: ProgressPhotoSlot.before);
        after = null;
      }
      return TraineeProgressPhotosSnapshot(before: before, after: after);
    }

    // Legacy fallback: sort chronologically (oldest = before, newest = after).
    parsed.sort((a, b) {
      final byTaken = a.takenAt.compareTo(b.takenAt);
      if (byTaken != 0) return byTaken;
      return a.createdAt.compareTo(b.createdAt);
    });

    final capped =
        parsed.length > 2 ? parsed.sublist(parsed.length - 2) : parsed;
    before = capped.first.copyWith(slot: ProgressPhotoSlot.before);
    if (capped.length > 1) {
      after = capped.last.copyWith(slot: ProgressPhotoSlot.after);
    }
    return TraineeProgressPhotosSnapshot(before: before, after: after);
  }
}
