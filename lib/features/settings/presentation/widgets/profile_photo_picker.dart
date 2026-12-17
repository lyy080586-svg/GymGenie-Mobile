import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/data/profile_picture_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

enum _PhotoAction { camera, gallery, remove }

/// Shared profile photo picker / remover flow used by both Settings and
/// Profile screens so avatar management stays consistent everywhere.
abstract final class ProfilePhotoPicker {
  static Future<void> showAndHandle({
    required BuildContext context,
    required WidgetRef ref,
    required Map<String, dynamic> profile,
    required ValueChanged<bool> onUploadingChanged,
  }) async {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final currentAvatarUrl = (profile['avatar_url'] as String?)?.trim();
    final hasPhoto = currentAvatarUrl != null && currentAvatarUrl.isNotEmpty;

    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusXl),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsetsDirectional.only(bottom: tokens.spacingSm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  tokens.spacingMd,
                  tokens.spacingXs,
                  tokens.spacingMd,
                  tokens.spacingSm,
                ),
                child: Text(
                  l10n.text('Choose a profile photo'),
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              ListTile(
                key: const ValueKey('photo-sheet-camera'),
                minTileHeight: 52,
                leading: const Icon(Icons.camera_alt_outlined),
                title: Text(l10n.text('Take a photo')),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.camera),
              ),
              ListTile(
                key: const ValueKey('photo-sheet-gallery'),
                minTileHeight: 52,
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(l10n.text('Choose from gallery')),
                onTap: () => Navigator.pop(sheetContext, _PhotoAction.gallery),
              ),
              if (hasPhoto) ...[
                Divider(height: 1, color: tokens.outline),
                ListTile(
                  key: const ValueKey('photo-sheet-remove'),
                  minTileHeight: 52,
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: tokens.error,
                  ),
                  title: Text(
                    l10n.text('Remove photo'),
                    style: TextStyle(
                      color: tokens.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () => Navigator.pop(sheetContext, _PhotoAction.remove),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (action == null || !context.mounted) return;

    final userId = profile['id'] as String?;
    if (userId == null || userId.isEmpty) {
      _showMessage(
        context,
        'Profile photo could not be updated.',
        isError: true,
      );
      return;
    }

    if (action == _PhotoAction.remove) {
      final confirm = await GgConfirmDialog.show(
        context: context,
        title: l10n.text('Remove profile photo?'),
        message: l10n.text(
          'Your profile picture will be removed and replaced with your initials.',
        ),
        confirmLabel: l10n.text('Remove photo'),
        cancelLabel: l10n.text('Cancel'),
        isDestructive: true,
      );
      if (!confirm || !context.mounted) return;

      onUploadingChanged(true);
      try {
        await ref.read(profilePictureServiceProvider).removeCurrentPhoto(
              userId: userId,
              previousAvatarUrl: currentAvatarUrl,
            );
        if (!context.mounted) return;
        ref.invalidate(currentProfileProvider);
        _showMessage(context, 'Profile photo removed.');
      } catch (_) {
        if (context.mounted) {
          _showMessage(
            context,
            'Could not remove the profile photo. Try again.',
            isError: true,
          );
        }
      } finally {
        onUploadingChanged(false);
      }
      return;
    }

    final source = action == _PhotoAction.camera
        ? ImageSource.camera
        : ImageSource.gallery;

    try {
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (image == null || !context.mounted) return;

      final bytes = await image.readAsBytes();
      final service = ref.read(profilePictureServiceProvider);
      try {
        ProfilePictureService.validateImage(bytes);
      } on ProfileImageValidationException catch (error) {
        if (context.mounted) {
          _showMessage(context, _validationMessage(error.issue), isError: true);
        }
        return;
      }
      if (!context.mounted) return;

      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.l10n.text('Preview profile photo')),
          content: SizedBox(
            width: (MediaQuery.sizeOf(dialogContext).width * 0.65)
                .clamp(160.0, 280.0),
            child: AspectRatio(
              aspectRatio: 1,
              child: ClipOval(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(dialogContext.l10n.text('Cancel')),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.check),
              label: Text(dialogContext.l10n.text('Use photo')),
            ),
          ],
        ),
      );
      if (accepted != true || !context.mounted) return;

      onUploadingChanged(true);
      try {
        await service.uploadAndUpdate(
          userId: userId,
          bytes: bytes,
          previousAvatarUrl: currentAvatarUrl,
        );
        if (!context.mounted) return;
        ref.invalidate(currentProfileProvider);
        _showMessage(context, 'Profile photo updated.');
      } on ProfilePictureUpdateException {
        if (context.mounted) {
          _showMessage(
            context,
            'The profile photo update could not be confirmed. Refresh your profile before trying again.',
            isError: true,
          );
        }
      } catch (_) {
        if (context.mounted) {
          _showMessage(
            context,
            'Could not upload the profile photo. Check your connection and try again.',
            isError: true,
          );
        }
      } finally {
        onUploadingChanged(false);
      }
    } on ProfileImageValidationException catch (error) {
      if (context.mounted) {
        _showMessage(context, _validationMessage(error.issue), isError: true);
      }
    } catch (_) {
      if (context.mounted) {
        _showMessage(
          context,
          'Could not select a photo. Check permissions and try again.',
          isError: true,
        );
      }
    }
  }

  static String _validationMessage(ProfileImageValidationIssue issue) =>
      switch (issue) {
        ProfileImageValidationIssue.empty =>
          'The selected image is empty. Choose another photo.',
        ProfileImageValidationIssue.tooLarge =>
          'Image must be 5 MB or smaller.',
        ProfileImageValidationIssue.unsupportedFormat =>
          'Use a JPEG, PNG, WebP, or GIF image.',
      };

  static void _showMessage(
    BuildContext context,
    String key, {
    bool isError = false,
  }) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AppTheme.feedbackSnackBar(
          context,
          message: context.l10n.text(key),
          isError: isError,
        ),
      );
  }
}
