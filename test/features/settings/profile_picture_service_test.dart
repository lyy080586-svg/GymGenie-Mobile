import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/settings/data/profile_picture_service.dart';

void main() {
  const userId = 'user-123';
  const oldUrl =
      'https://example.supabase.co/storage/v1/object/public/avatars/user-123-old.jpg';

  group('Profile picture image validation', () {
    test('accepts the four formats supported by the avatars bucket', () {
      final jpeg = ProfilePictureService.validateImage(
        Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]),
      );
      expect(jpeg.extension, 'jpg');
      expect(jpeg.mimeType, 'image/jpeg');

      final png = ProfilePictureService.validateImage(
        Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      );
      expect(png.extension, 'png');
      expect(png.mimeType, 'image/png');

      final gif = ProfilePictureService.validateImage(
        Uint8List.fromList('GIF89a'.codeUnits),
      );
      expect(gif.extension, 'gif');
      expect(gif.mimeType, 'image/gif');

      final webp = ProfilePictureService.validateImage(
        Uint8List.fromList([
          ...'RIFF'.codeUnits,
          0,
          0,
          0,
          0,
          ...'WEBP'.codeUnits,
        ]),
      );
      expect(webp.extension, 'webp');
      expect(webp.mimeType, 'image/webp');
    });

    test('rejects empty and unsupported image bytes', () {
      expect(
        () => ProfilePictureService.validateImage(Uint8List(0)),
        throwsA(
          isA<ProfileImageValidationException>().having(
            (error) => error.issue,
            'issue',
            ProfileImageValidationIssue.empty,
          ),
        ),
      );
      expect(
        () => ProfilePictureService.validateImage(
            Uint8List.fromList('not an image'.codeUnits)),
        throwsA(
          isA<ProfileImageValidationException>().having(
            (error) => error.issue,
            'issue',
            ProfileImageValidationIssue.unsupportedFormat,
          ),
        ),
      );
    });

    test('enforces the 5 MB bucket limit before upload', () {
      final bytes = Uint8List(ProfilePictureService.maxFileSizeBytes + 1)
        ..[0] = 0xff
        ..[1] = 0xd8
        ..[2] = 0xff;
      expect(
        () => ProfilePictureService.validateImage(bytes),
        throwsA(
          isA<ProfileImageValidationException>().having(
            (error) => error.issue,
            'issue',
            ProfileImageValidationIssue.tooLarge,
          ),
        ),
      );
    });
  });

  group('Profile picture upload workflow', () {
    test('uploads, updates profile, then removes the previous owned image',
        () async {
      final backend = _FakeProfilePictureBackend()
        ..avatarAfterUpdate = 'new-url';
      final service = ProfilePictureService(backend);

      final result = await service.uploadAndUpdate(
        userId: userId,
        bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]),
        previousAvatarUrl: oldUrl,
      );

      expect(result, 'new-url');
      expect(backend.events, hasLength(3));
      expect(backend.events[0], startsWith('upload:$userId-'));
      expect(backend.events[1], 'update:$userId:new-url');
      expect(backend.events[2], 'remove:$userId-old.jpg');
    });

    test('keeps the previous image when the profile update fails', () async {
      final backend = _FakeProfilePictureBackend()
        ..updateError = StateError('network')
        ..avatarAfterUpdate = oldUrl;
      final service = ProfilePictureService(backend);

      await expectLater(
        service.uploadAndUpdate(
          userId: userId,
          bytes: Uint8List.fromList([0xff, 0xd8, 0xff, 0x00]),
          previousAvatarUrl: oldUrl,
        ),
        throwsA(isA<ProfilePictureUpdateException>()),
      );

      expect(backend.events[0], startsWith('upload:$userId-'));
      expect(backend.events[1], 'update:$userId:new-url');
      expect(backend.events[2], 'read:$userId');
      expect(backend.events[3], startsWith('remove:$userId-'));
      expect(backend.events, isNot(contains('remove:$userId-old.jpg')));
    });

    test('clears avatar_url before removing the owned storage object',
        () async {
      final backend = _FakeProfilePictureBackend();
      final service = ProfilePictureService(backend);

      await service.removeCurrentPhoto(
        userId: userId,
        previousAvatarUrl: oldUrl,
      );

      expect(backend.events, [
        'clear:$userId',
        'remove:$userId-old.jpg',
      ]);
    });
  });
}

class _FakeProfilePictureBackend implements ProfilePictureBackend {
  final events = <String>[];
  Object? updateError;
  String? avatarAfterUpdate;

  @override
  String? get authenticatedUserId => 'user-123';

  @override
  Future<void> uploadAvatar(
      String path, Uint8List bytes, String mimeType) async {
    events.add('upload:$path');
  }

  @override
  String publicAvatarUrl(String path) => 'new-url';

  @override
  Future<String?> updateAvatarUrl(String userId, String url) async {
    events.add('update:$userId:$url');
    if (updateError case final error?) throw error;
    avatarAfterUpdate = url;
    return url;
  }

  @override
  Future<void> clearAvatarUrl(String userId) async {
    events.add('clear:$userId');
    if (updateError case final error?) throw error;
    avatarAfterUpdate = null;
  }

  @override
  Future<String?> readAvatarUrl(String userId) async {
    events.add('read:$userId');
    return avatarAfterUpdate;
  }

  @override
  Future<void> removeAvatar(String path) async {
    events.add('remove:$path');
  }
}
