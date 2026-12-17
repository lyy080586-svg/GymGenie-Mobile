import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/trainee/domain/progress_photo_models.dart';

/// Abstraction over image picking + client-side resizing/compression so widget
/// tests can inject deterministic bytes without platform channels.
abstract interface class ProgressPhotoPicker {
  Future<PickedProgressImage?> pick(ImageSource source);
}

/// Default picker backed by `image_picker`, downscaling to max 1280px on the
/// long side and JPEG quality 80 before upload.
class ImagePickerProgressPhotoPicker implements ProgressPhotoPicker {
  ImagePickerProgressPhotoPicker({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  static const double maxDimension = 1280;
  static const int jpegQuality = 80;

  @override
  Future<PickedProgressImage?> pick(ImageSource source) async {
    final xfile = await _picker.pickImage(
      source: source,
      maxWidth: maxDimension,
      maxHeight: maxDimension,
      imageQuality: jpegQuality,
    );
    if (xfile == null) return null;
    final bytes = await xfile.readAsBytes();
    return PickedProgressImage.fromValidatedBytes(bytes);
  }
}

/// Repository contract for the trainee's rolling 2-slot progress photos.
abstract interface class TraineeProgressPhotosRepository {
  /// False when Supabase is not initialized (e.g. isolated widget/golden tests
  /// without an injected override).
  bool get isConfigured;

  /// Loads up to 2 stored progress photos (`before` and `after`) along with
  /// short-lived signed URLs.
  Future<TraineeProgressPhotosSnapshot> loadPhotos();

  /// Safe upload + rotation flow:
  ///   1. Upload new file to `progress-photos` (`{trainee_id}/{uuid}.{ext}`).
  ///   2. Call `register_progress_photo(p_storage_path)`.
  ///      - If step 2 fails, delete the just-uploaded file so no orphan remains.
  ///   3. Only after step 2 succeeds, delete any old `before` path returned in
  ///      `deleted_storage_paths`.
  ///   4. Reload and return the updated snapshot with fresh signed URLs.
  Future<TraineeProgressPhotosSnapshot> uploadPhoto(PickedProgressImage image);
}

/// Inert repository returned when `Supabase.instance` is not initialized in
/// isolated widget/golden tests. Resolves immediately with zero network traffic.
class UninitializedTraineeProgressPhotosRepository
    implements TraineeProgressPhotosRepository {
  const UninitializedTraineeProgressPhotosRepository();

  @override
  bool get isConfigured => false;

  @override
  Future<TraineeProgressPhotosSnapshot> loadPhotos() async =>
      TraineeProgressPhotosSnapshot.empty;

  @override
  Future<TraineeProgressPhotosSnapshot> uploadPhoto(
    PickedProgressImage image,
  ) async {
    throw StateError('Progress photos backend is not configured.');
  }
}

/// Live Supabase implementation enforcing strict safe upload/rotation ordering
/// and short-lived (5-minute) signed URLs.
class SupabaseTraineeProgressPhotosRepository
    implements TraineeProgressPhotosRepository {
  SupabaseTraineeProgressPhotosRepository(
    this._client, {
    String? expectedUserId,
    String Function()? generateUuid,
  })  : _expectedUserId = expectedUserId?.trim(),
        _generateUuid = generateUuid ?? _defaultUuidV4;

  static const int signedUrlTtlSeconds = 300; // 5 minutes
  static const Uuid _uuid = Uuid();
  static String _defaultUuidV4() => _uuid.v4();

  final SupabaseClient _client;
  final String? _expectedUserId;
  final String Function() _generateUuid;

  @override
  bool get isConfigured => true;

  String _requireUserId() {
    final uid = _client.auth.currentUser?.id.trim();
    if (uid == null || uid.isEmpty) {
      throw const AuthException('Sign in to manage your progress photos.');
    }
    if (_expectedUserId != null &&
        _expectedUserId.isNotEmpty &&
        uid != _expectedUserId) {
      throw const AuthException('Session changed. Please reload.');
    }
    return uid;
  }

  @override
  Future<TraineeProgressPhotosSnapshot> loadPhotos() async {
    final uid = _requireUserId();
    List<Map<String, dynamic>> rows;

    try {
      final raw = await _client
          .from(AppConstants.progressPhotosTable)
          .select('*')
          .eq('trainee_id', uid)
          .order('taken_at', ascending: true);
      rows = List<Map<String, dynamic>>.from(raw as List);
    } on PostgrestException catch (error) {
      // Compatibility fallback if 00028 (`taken_at` column) is not applied yet.
      if (error.code == '42703') {
        final raw = await _client
            .from(AppConstants.progressPhotosTable)
            .select('*')
            .eq('trainee_id', uid)
            .order('uploaded_at', ascending: true);
        rows = List<Map<String, dynamic>>.from(raw as List);
      } else {
        rethrow;
      }
    }

    if (rows.isEmpty) return TraineeProgressPhotosSnapshot.empty;

    final signedUrls = <String, String>{};
    await Future.wait(
      rows.map((row) async {
        final path = '${row['storage_path'] ?? ''}'.trim();
        if (path.isEmpty ||
            !path.startsWith('$uid/') ||
            path.contains('..') ||
            path.contains('//')) {
          return;
        }
        try {
          final url = await _client.storage
              .from(AppConstants.progressPhotosBucket)
              .createSignedUrl(path, signedUrlTtlSeconds);
          if (url.isNotEmpty) {
            signedUrls[path] = url;
          }
        } catch (error) {
          AppLogger.w('Failed to create signed URL for progress photo: $error');
        }
      }),
    );

    return TraineeProgressPhotosSnapshot.fromRows(rows, signedUrls);
  }

  @override
  Future<TraineeProgressPhotosSnapshot> uploadPhoto(
    PickedProgressImage image,
  ) async {
    final uid = _requireUserId();
    // Re-validate defensively before uploading.
    final validated = PickedProgressImage.fromValidatedBytes(image.bytes);
    final storagePath = '$uid/${_generateUuid()}.${validated.extension}';

    // Step 1: Upload new file to private Storage bucket first.
    await _client.storage.from(AppConstants.progressPhotosBucket).uploadBinary(
          storagePath,
          validated.bytes,
          fileOptions: FileOptions(
            contentType: validated.mimeType,
            upsert: false,
          ),
        );

    // Step 2: Register photo & rotate slots atomically in PostgreSQL.
    dynamic rpcResponse;
    try {
      rpcResponse = await _client.rpc(
        'register_progress_photo',
        params: {'p_storage_path': storagePath},
      );
    } catch (rpcError) {
      // Rollback: remove the newly uploaded file so no orphan remains and
      // existing photos are untouched.
      try {
        await _client.storage
            .from(AppConstants.progressPhotosBucket)
            .remove([storagePath]);
      } catch (cleanupError) {
        AppLogger.w(
          'Rollback cleanup failed after register_progress_photo error: '
          '$cleanupError',
        );
      }
      rethrow;
    }

    // Step 3: Only after RPC succeeded, delete any displaced old 'before' file
    // returned by the RPC.
    final deletedPaths = _extractDeletedPaths(rpcResponse, uid, storagePath);
    if (deletedPaths.isNotEmpty) {
      try {
        await _client.storage
            .from(AppConstants.progressPhotosBucket)
            .remove(deletedPaths);
        // Best-effort acknowledgment if 00021's cleanup ledger RPC exists.
        try {
          await _client.rpc(
            'acknowledge_progress_photo_cleanup',
            params: {'p_storage_paths': deletedPaths},
          );
        } catch (_) {
          // Optional ledger acknowledgment; ignore if absent.
        }
      } catch (storageDeleteError) {
        // Non-fatal: DB rotation succeeded and the displaced path is tracked
        // for scheduled orphan cleanup.
        AppLogger.w(
          'Old progress photo removal deferred to orphan cleanup: '
          '$storageDeleteError',
        );
      }
    }

    // Step 4: Reload fresh snapshot with short-lived signed URLs.
    return loadPhotos();
  }

  static List<String> _extractDeletedPaths(
    dynamic rpcResponse,
    String uid,
    String currentStoragePath,
  ) {
    if (rpcResponse is! Map) return const [];
    final raw = rpcResponse['deleted_storage_paths'];
    if (raw is! List) return const [];
    final paths = <String>[];
    for (final entry in raw) {
      final path = '$entry'.trim();
      if (path.isNotEmpty &&
          path != currentStoragePath &&
          path.startsWith('$uid/') &&
          !path.contains('..') &&
          !path.contains('//')) {
        paths.add(path);
      }
    }
    return paths;
  }
}

final progressPhotoPickerProvider = Provider<ProgressPhotoPicker>(
  (_) => ImagePickerProgressPhotoPicker(),
);

final traineeProgressPhotosRepositoryProvider =
    Provider<TraineeProgressPhotosRepository>((ref) {
  final authUserId = watchSessionUserId(ref);
  final authStatus = watchSessionAuthStatus(ref);
  if (authStatus == AuthStatus.unauthenticated) {
    return const UninitializedTraineeProgressPhotosRepository();
  }
  try {
    final client = ref.watch(supabaseClientProvider);
    final uid = (authUserId ?? client.auth.currentUser?.id)?.trim();
    if (uid == null || uid.isEmpty) {
      return const UninitializedTraineeProgressPhotosRepository();
    }
    return SupabaseTraineeProgressPhotosRepository(
      client,
      expectedUserId: uid,
    );
  } catch (_) {
    return const UninitializedTraineeProgressPhotosRepository();
  }
});
