/// GymGenie — Progress Photo Service
///
/// Network & Storage abstraction layer for Trainee Progress Photos.
/// Wraps all Supabase Storage and Database operations behind a secure interface.
///
/// Security Guarantees:
/// - Always resolves identity from the authenticated Supabase session (`auth.currentUser`).
/// - Never accepts `trainee_id` as an input parameter from widgets or callers.
/// - Validates file size, existence, and image MIME types (JPEG, PNG, WebP).
/// - Enforces storage path schema: `<user_id>/<year>/<month>/<unique_filename>`.
/// - Never generates public URLs (uses time-limited signed URLs only).
/// - Atomic rollback: Removes uploaded storage objects if the database insert fails.
/// - Prevents unauthorized deletions by verifying folder path and record ownership.
library;

import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/errors/exception_mapper.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/progress_photos/data/models/progress_photo_dto.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';

/// Contract for progress photo storage and database operations.
abstract class ProgressPhotoService {
  /// Uploads a progress photo to the private bucket and creates a database record.
  ///
  /// - [imageFile]: Local image file to upload (JPEG, PNG, or WebP).
  /// - [photoType]: Classification (`before` or `after`).
  /// - [month]: Calendar month (1 - 12). Defaults to current month.
  /// - [year]: Calendar year (e.g. 2026). Defaults to current year.
  Future<ApiResponse<ProgressPhotoDto>> uploadProgressPhoto({
    required File imageFile,
    required PhotoType photoType,
    int? month,
    int? year,
  });

  /// Retrieves all progress photos for the authenticated trainee for a given month and year.
  ///
  /// Trainee identity is strictly resolved from the authenticated session.
  Future<ApiResponse<List<ProgressPhotoDto>>> getMonthlyProgressPhotos({
    required int month,
    required int year,
  });

  /// Generates a temporary signed URL for viewing a confidential progress photo.
  ///
  /// [storagePath]: The object's path within the `progress-photos` bucket.
  /// [expiresInSeconds]: URL validity duration. Defaults to 3600 (1 hour).
  Future<ApiResponse<String>> getPhotoSignedUrl({
    required String storagePath,
    int expiresInSeconds = 3600,
  });

  /// Deletes a progress photo record and removes its object from storage.
  ///
  /// Validates that the record and the storage path belong to the authenticated trainee.
  Future<ApiResponse<void>> deleteProgressPhoto({
    required String photoId,
  });
}

/// Concrete implementation of [ProgressPhotoService] backed by [SupabaseClient].
class ProgressPhotoServiceImpl implements ProgressPhotoService {
  const ProgressPhotoServiceImpl(this._client);

  final SupabaseClient _client;

  /// Maximum allowed file size for progress photos (10 MB).
  static const int maxFileSizeBytes = 10 * 1024 * 1024;

  /// Default expiration period for signed URLs (1 hour).
  static const int defaultSignedUrlExpirySeconds = 3600;

  // ── 1. Upload Operation ──────────────────────────────────────────────

  @override
  Future<ApiResponse<ProgressPhotoDto>> uploadProgressPhoto({
    required File imageFile,
    required PhotoType photoType,
    int? month,
    int? year,
  }) async {
    try {
      // 1. Verify user authentication
      final user = _client.auth.currentUser;
      if (user == null) {
        AppLogger.w('uploadProgressPhoto rejected: User is not authenticated');
        return const ApiFailure(
          app.AuthException(
            message: 'You must be signed in to upload progress photos.',
          ),
        );
      }
      final traineeId = user.id;

      // 2. Validate calendar date
      final now = DateTime.now();
      final targetMonth = month ?? now.month;
      final targetYear = year ?? now.year;

      if (targetMonth < 1 || targetMonth > 12) {
        return ApiFailure(
          app.ValidationException(
            message:
                'Invalid month ($targetMonth). Month must be between 1 and 12.',
          ),
        );
      }
      if (targetYear < 2000 || targetYear > 2100) {
        return ApiFailure(
          app.ValidationException(
            message: 'Invalid year ($targetYear).',
          ),
        );
      }

      // 3. Validate image file existence and non-empty status
      if (!await imageFile.exists()) {
        return const ApiFailure(
          app.ValidationException(
            message: 'The selected image file does not exist.',
          ),
        );
      }

      final fileSize = await imageFile.length();
      if (fileSize == 0) {
        return const ApiFailure(
          app.ValidationException(
            message: 'The selected image file is empty.',
          ),
        );
      }

      if (fileSize > maxFileSizeBytes) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Image size exceeds the 10 MB limit.',
          ),
        );
      }

      // 4. Validate image extension and resolve MIME type
      final filePath = imageFile.path;
      final pathSegments = filePath.split('.');
      final extension =
          pathSegments.length > 1 ? pathSegments.last.toLowerCase().trim() : '';

      final String mimeType;
      final String normalizedExt;
      switch (extension) {
        case 'jpg':
        case 'jpeg':
          mimeType = 'image/jpeg';
          normalizedExt = 'jpg';
        case 'png':
          mimeType = 'image/png';
          normalizedExt = 'png';
        case 'webp':
          mimeType = 'image/webp';
          normalizedExt = 'webp';
        default:
          return ApiFailure(
            app.ValidationException(
              message:
                  'Unsupported image format: "$extension". Only JPEG, PNG, and WebP images are allowed.',
            ),
          );
      }

      // 5. Construct storage path: <authenticated_user_id>/<year>/<month>/<unique_filename>
      final paddedMonth = targetMonth.toString().padLeft(2, '0');
      final uniqueId = const Uuid().v4();
      final filename = '$uniqueId.$normalizedExt';
      final storagePath = '$traineeId/$targetYear/$paddedMonth/$filename';

      AppLogger.i(
        'Uploading progress photo for trainee: $traineeId '
        '($photoType, $targetYear/$paddedMonth) to $storagePath',
      );

      // 6. Upload file to private Supabase Storage bucket with upsert: false
      await _client.storage.from(AppConstants.progressPhotosBucket).upload(
            storagePath,
            imageFile,
            fileOptions: FileOptions(
              contentType: mimeType,
              upsert: false,
            ),
          );

      AppLogger.i('Storage upload succeeded: $storagePath');

      // 7. Insert metadata into public.progress_photos table
      try {
        final insertPayload = {
          'trainee_id': traineeId,
          'photo_type': photoType.toDbString(),
          'storage_path': storagePath,
          'month': targetMonth,
          'year': targetYear,
        };

        final response = await _client
            .from(AppConstants.progressPhotosTable)
            .insert(insertPayload)
            .select()
            .single();

        final dto = ProgressPhotoDto.fromJson(response);
        AppLogger.i('Database record inserted successfully: ${dto.id}');
        return ApiSuccess(dto);
      } catch (dbError, dbStackTrace) {
        // 8. Partial failure handling: Rollback uploaded storage object
        AppLogger.e(
          'Database insert failed after storage upload. Initiating rollback for: $storagePath',
          error: dbError,
          stackTrace: dbStackTrace,
        );

        try {
          await _client.storage
              .from(AppConstants.progressPhotosBucket)
              .remove([storagePath]);
          AppLogger.i('Storage rollback completed: $storagePath removed');
        } catch (rollbackError, rollbackStackTrace) {
          AppLogger.e(
            'CRITICAL: Failed to clean up storage object during rollback: $storagePath',
            error: rollbackError,
            stackTrace: rollbackStackTrace,
          );
        }

        // Return the original database error mapped to AppException
        return ApiFailure(ExceptionMapper.map(dbError, dbStackTrace));
      }
    } catch (e, st) {
      AppLogger.e('uploadProgressPhoto failed', error: e, stackTrace: st);
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  // ── 2. Retrieval Operation ──────────────────────────────────────────

  @override
  Future<ApiResponse<List<ProgressPhotoDto>>> getMonthlyProgressPhotos({
    required int month,
    required int year,
  }) async {
    try {
      // 1. Verify user authentication
      final user = _client.auth.currentUser;
      if (user == null) {
        AppLogger.w(
            'getMonthlyProgressPhotos rejected: User is not authenticated');
        return const ApiFailure(
          app.AuthException(
            message: 'You must be signed in to view your progress photos.',
          ),
        );
      }
      final traineeId = user.id;

      // 2. Validate month
      if (month < 1 || month > 12) {
        return ApiFailure(
          app.ValidationException(
            message: 'Invalid month ($month). Month must be between 1 and 12.',
          ),
        );
      }

      AppLogger.d(
        'Fetching progress photos for trainee: $traineeId ($year/$month)',
      );

      // 3. Query records strictly for the authenticated user
      final response = await _client
          .from(AppConstants.progressPhotosTable)
          .select('*')
          .eq('trainee_id', traineeId)
          .eq('month', month)
          .eq('year', year)
          .order('uploaded_at', ascending: true);

      final photos = (response as List)
          .map(
              (item) => ProgressPhotoDto.fromJson(item as Map<String, dynamic>))
          .toList();

      AppLogger.d('Fetched ${photos.length} progress photos for $year/$month');
      return ApiSuccess(photos);
    } catch (e, st) {
      AppLogger.e('getMonthlyProgressPhotos failed', error: e, stackTrace: st);
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  // ── 3. Signed URL Operation ─────────────────────────────────────────

  @override
  Future<ApiResponse<String>> getPhotoSignedUrl({
    required String storagePath,
    int expiresInSeconds = defaultSignedUrlExpirySeconds,
  }) async {
    try {
      // 1. Verify user authentication
      final user = _client.auth.currentUser;
      if (user == null) {
        return const ApiFailure(
          app.AuthException(
            message: 'You must be signed in to access progress photos.',
          ),
        );
      }
      final traineeId = user.id;

      // 2. Validate path input
      final cleanPath = storagePath.trim();
      if (cleanPath.isEmpty) {
        return const ApiFailure(
          app.ValidationException(
            message: 'Storage path cannot be empty.',
          ),
        );
      }

      // 3. Ownership validation: strictly verify path begins with exact user ID followed by '/'
      if (!cleanPath.startsWith('$traineeId/')) {
        AppLogger.w(
          'Unauthorized signed URL attempt: User $traineeId requested path $cleanPath',
        );
        return const ApiFailure(
          app.ValidationException(
            message:
                'Access denied: You can only access progress photos from your own folder.',
          ),
        );
      }

      AppLogger.d(
        'Generating signed URL for: $cleanPath (expires in: ${expiresInSeconds}s)',
      );

      // 4. Request time-limited signed URL from private bucket
      final signedUrl = await _client.storage
          .from(AppConstants.progressPhotosBucket)
          .createSignedUrl(cleanPath, expiresInSeconds);

      return ApiSuccess(signedUrl);
    } catch (e, st) {
      AppLogger.e('getPhotoSignedUrl failed for: $storagePath',
          error: e, stackTrace: st);
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }

  // ── 4. Delete Operation ─────────────────────────────────────────────

  @override
  Future<ApiResponse<void>> deleteProgressPhoto({
    required String photoId,
  }) async {
    try {
      // 1. Verify user authentication
      final user = _client.auth.currentUser;
      if (user == null) {
        AppLogger.w('deleteProgressPhoto rejected: User is not authenticated');
        return const ApiFailure(
          app.AuthException(
            message: 'You must be signed in to delete progress photos.',
          ),
        );
      }
      final traineeId = user.id;

      final cleanPhotoId = photoId.trim();
      if (cleanPhotoId.isEmpty) {
        return const ApiFailure(
          app.ValidationException(message: 'Photo ID cannot be empty.'),
        );
      }

      AppLogger.i(
          'Attempting deletion of photo: $cleanPhotoId by user: $traineeId');

      // 2. Fetch record verifying it belongs to the authenticated user
      final record = await _client
          .from(AppConstants.progressPhotosTable)
          .select('*')
          .eq('id', cleanPhotoId)
          .eq('trainee_id', traineeId)
          .maybeSingle();

      if (record == null) {
        AppLogger.w(
          'Photo record $cleanPhotoId not found or does not belong to trainee $traineeId',
        );
        return const ApiFailure(
          app.NotFoundException(
            message:
                'Progress photo not found or you do not have permission to delete it.',
          ),
        );
      }

      final storagePath = record['storage_path'] as String?;
      if (storagePath == null || storagePath.isEmpty) {
        return const ApiFailure(
          app.ServerException(
            message: 'Corrupted photo record: missing storage_path.',
          ),
        );
      }

      // 3. Verify that the storage path is strictly within the user's isolated folder
      if (!storagePath.startsWith('$traineeId/')) {
        AppLogger.e(
          'SECURITY VIOLATION: storage_path "$storagePath" does not match trainee folder "$traineeId/"',
        );
        return const ApiFailure(
          app.ValidationException(
            message:
                'Security violation: Storage path does not match authenticated user identity.',
          ),
        );
      }

      // 4. Delete the Storage object FIRST
      // Supabase Storage `remove([path])` is inherently idempotent:
      // - If the object exists: removed and returned in list.
      // - If already missing (e.g., retry after DB delete failure): returns [] with HTTP 200.
      // - Any exception thrown here indicates a REAL failure (bucket missing, RLS forbidden, network/DNS dropped, etc.).
      try {
        final removedObjects = await _client.storage
            .from(AppConstants.progressPhotosBucket)
            .remove([storagePath]);
        AppLogger.i(
          'Storage removal completed for: $storagePath '
          '(removed count: ${removedObjects.length})',
        );
      } catch (storageError, storageStackTrace) {
        AppLogger.e(
          'Storage deletion failed for $storagePath. Preserving database record for retry.',
          error: storageError,
          stackTrace: storageStackTrace,
        );
        return ApiFailure(ExceptionMapper.map(storageError, storageStackTrace));
      }

      // 5. Delete database record only after Storage deletion completes successfully
      try {
        await _client
            .from(AppConstants.progressPhotosTable)
            .delete()
            .eq('id', cleanPhotoId)
            .eq('trainee_id', traineeId);

        AppLogger.i('Database record $cleanPhotoId deleted successfully');
        return const ApiSuccess(null);
      } catch (dbError, dbStackTrace) {
        AppLogger.e(
          'Database deletion failed for record $cleanPhotoId after storage object was deleted. '
          'Database record remains intact for retry.',
          error: dbError,
          stackTrace: dbStackTrace,
        );
        return ApiFailure(ExceptionMapper.map(dbError, dbStackTrace));
      }
    } catch (e, st) {
      AppLogger.e('deleteProgressPhoto failed for $photoId',
          error: e, stackTrace: st);
      return ApiFailure(ExceptionMapper.map(e, st));
    }
  }
}
