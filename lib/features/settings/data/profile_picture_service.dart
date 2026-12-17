import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum ProfileImageValidationIssue { empty, tooLarge, unsupportedFormat }

class ProfileImageValidationException implements Exception {
  const ProfileImageValidationException(this.issue);
  final ProfileImageValidationIssue issue;
}

class ProfileImageFormat {
  const ProfileImageFormat({required this.extension, required this.mimeType});

  final String extension;
  final String mimeType;
}

abstract interface class ProfilePictureBackend {
  String? get authenticatedUserId;
  Future<void> uploadAvatar(String path, Uint8List bytes, String mimeType);
  String publicAvatarUrl(String path);
  Future<String?> updateAvatarUrl(String userId, String url);
  Future<void> clearAvatarUrl(String userId);
  Future<String?> readAvatarUrl(String userId);
  Future<void> removeAvatar(String path);
}

class SupabaseProfilePictureBackend implements ProfilePictureBackend {
  const SupabaseProfilePictureBackend(this._client);
  final SupabaseClient _client;

  @override
  String? get authenticatedUserId => _client.auth.currentUser?.id;

  @override
  Future<void> uploadAvatar(
      String path, Uint8List bytes, String mimeType) async {
    await _client.storage.from(AppConstants.avatarsBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
  }

  @override
  String publicAvatarUrl(String path) =>
      _client.storage.from(AppConstants.avatarsBucket).getPublicUrl(path);

  @override
  Future<String?> updateAvatarUrl(String userId, String url) async {
    final row = await _client
        .from('profiles')
        .update({'avatar_url': url})
        .eq('id', userId)
        .select('avatar_url')
        .single();
    return row['avatar_url'] as String?;
  }

  @override
  Future<void> clearAvatarUrl(String userId) async {
    await _client
        .from('profiles')
        .update({'avatar_url': null})
        .eq('id', userId)
        .select('avatar_url')
        .single();
  }

  @override
  Future<String?> readAvatarUrl(String userId) async {
    final row = await _client
        .from('profiles')
        .select('avatar_url')
        .eq('id', userId)
        .single();
    return row['avatar_url'] as String?;
  }

  @override
  Future<void> removeAvatar(String path) async {
    await _client.storage.from(AppConstants.avatarsBucket).remove([path]);
  }
}

class ProfilePictureService {
  const ProfilePictureService(this._backend);

  static const maxFileSizeBytes = 5 * 1024 * 1024;

  final ProfilePictureBackend _backend;

  static ProfileImageFormat validateImage(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const ProfileImageValidationException(
        ProfileImageValidationIssue.empty,
      );
    }
    if (bytes.length > maxFileSizeBytes) {
      throw const ProfileImageValidationException(
        ProfileImageValidationIssue.tooLarge,
      );
    }

    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return const ProfileImageFormat(extension: 'jpg', mimeType: 'image/jpeg');
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return const ProfileImageFormat(extension: 'png', mimeType: 'image/png');
    }
    final gifSignature =
        bytes.length >= 6 ? String.fromCharCodes(bytes.take(6)) : null;
    if (gifSignature == 'GIF87a' || gifSignature == 'GIF89a') {
      return const ProfileImageFormat(extension: 'gif', mimeType: 'image/gif');
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return const ProfileImageFormat(
        extension: 'webp',
        mimeType: 'image/webp',
      );
    }

    throw const ProfileImageValidationException(
      ProfileImageValidationIssue.unsupportedFormat,
    );
  }

  Future<String> uploadAndUpdate({
    required String userId,
    required Uint8List bytes,
    required String? previousAvatarUrl,
  }) async {
    if (_backend.authenticatedUserId != userId) {
      throw const AuthException('Sign in to update your profile photo.');
    }

    final format = validateImage(bytes);
    final fileName =
        '$userId-${DateTime.now().microsecondsSinceEpoch}.${format.extension}';
    try {
      await _backend.uploadAvatar(fileName, bytes, format.mimeType);
    } catch (_) {
      await _removeBestEffort(fileName);
      rethrow;
    }

    final newAvatarUrl = _backend.publicAvatarUrl(fileName);
    var profileUpdated = false;
    try {
      final updatedUrl = await _backend.updateAvatarUrl(userId, newAvatarUrl);
      profileUpdated = updatedUrl == newAvatarUrl;
    } catch (updateError) {
      // A timed-out response can arrive after the update committed. Check the
      // database before rolling back the new object so we never delete an
      // image that the profile row already references.
      String? confirmedUrl;
      try {
        confirmedUrl = await _backend.readAvatarUrl(userId);
      } catch (_) {
        // Keep the uploaded object if the final database state is unknown.
      }

      if (confirmedUrl == newAvatarUrl) {
        profileUpdated = true;
      } else {
        if (confirmedUrl != null || previousAvatarUrl == null) {
          await _removeBestEffort(fileName);
        }
        throw ProfilePictureUpdateException(updateError);
      }
    }

    if (!profileUpdated) {
      await _removeBestEffort(fileName);
      throw const ProfilePictureUpdateException();
    }

    final oldPath = _ownedAvatarPath(previousAvatarUrl, userId);
    if (oldPath != null && oldPath != fileName) {
      await _removeBestEffort(oldPath);
    }
    return newAvatarUrl;
  }

  /// Clears `profiles.avatar_url` first so the UI never points to a deleted
  /// object, then removes the user's owned avatar object best-effort.
  Future<void> removeCurrentPhoto({
    required String userId,
    required String? previousAvatarUrl,
  }) async {
    if (_backend.authenticatedUserId != userId) {
      throw const AuthException('Sign in to update your profile photo.');
    }

    try {
      await _backend.clearAvatarUrl(userId);
    } catch (error) {
      throw ProfilePictureUpdateException(error);
    }

    final oldPath = _ownedAvatarPath(previousAvatarUrl, userId);
    if (oldPath != null) {
      await _removeBestEffort(oldPath);
    }
  }

  static String? _ownedAvatarPath(String? avatarUrl, String userId) {
    if (avatarUrl == null || avatarUrl.isEmpty) return null;
    final uri = Uri.tryParse(avatarUrl);
    if (uri == null) return null;
    final segments = uri.pathSegments;
    final bucketIndex = segments.lastIndexOf(AppConstants.avatarsBucket);
    if (bucketIndex < 0 || bucketIndex == segments.length - 1) return null;
    final path = segments.skip(bucketIndex + 1).join('/');
    if (!path.startsWith('$userId-') && !path.startsWith('$userId/')) {
      return null;
    }
    return path;
  }

  Future<void> _removeBestEffort(String path) async {
    try {
      await _backend.removeAvatar(path);
    } catch (error) {
      AppLogger.w('Avatar cleanup failed for an owned object: $error');
    }
  }
}

class ProfilePictureUpdateException implements Exception {
  const ProfilePictureUpdateException([this.cause]);
  final Object? cause;
}

final profilePictureServiceProvider = Provider<ProfilePictureService>((ref) {
  watchSessionUserId(ref);
  return ProfilePictureService(
    SupabaseProfilePictureBackend(ref.watch(supabaseClientProvider)),
  );
});
