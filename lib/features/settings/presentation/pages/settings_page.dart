/// GymGenie — Settings Page
///
/// Provides profile overview and security settings (Settings -> Security -> Change Password)
/// for all authenticated roles (Owner, Trainer, Trainee).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/settings/data/profile_picture_service.dart';
import 'package:gym_genie/features/settings/data/profile_information_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;
  bool _isChoosingPhoto = false;
  bool _isUploadingPhoto = false;
  bool _isEditingProfile = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleChangePassword() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final currentPassword = _currentPasswordController.text;
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword == currentPassword) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.text(
              'New password cannot be the same as your current password.',
            ),
            isError: true,
          ),
        );
      return;
    }

    if (newPassword != confirmPassword) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.text('New passwords do not match.'),
            isError: true,
          ),
        );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final result = await ref
          .read(authNotifierProvider.notifier)
          .changePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
          );

      if (!mounted) return;

      switch (result) {
        case ApiSuccess():
          _currentPasswordController.clear();
          _newPasswordController.clear();
          _confirmPasswordController.clear();
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              AppTheme.feedbackSnackBar(
                context,
                message: context.l10n.text('Password updated successfully.'),
              ),
            );
        case ApiFailure(:final exception):
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              AppTheme.feedbackSnackBar(
                context,
                message: context.l10n.error(exception),
                isError: true,
              ),
            );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.error(error),
            isError: true,
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _chooseProfilePhoto(Map<String, dynamic>? profile) async {
    if (_isChoosingPhoto || _isUploadingPhoto || profile == null) return;
    setState(() => _isChoosingPhoto = true);
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(context.l10n.text('Choose a profile photo')),
                titleTextStyle: Theme.of(context).textTheme.titleMedium,
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(context.l10n.text('Choose from gallery')),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: Text(context.l10n.text('Take a photo')),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              const SizedBox(height: AppTheme.spacingSm),
            ],
          ),
        ),
      );
      if (source == null || !mounted) return;

      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      final service = ref.read(profilePictureServiceProvider);
      try {
        ProfilePictureService.validateImage(bytes);
      } on ProfileImageValidationException catch (error) {
        _showPhotoMessage(_validationMessage(error.issue), isError: true);
        return;
      }
      if (!mounted) return;

      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(dialogContext.l10n.text('Preview profile photo')),
          content: SizedBox(
            width: MediaQuery.sizeOf(dialogContext).width * .65,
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
      if (accepted != true || !mounted) return;

      final userId = profile['id'] as String?;
      if (userId == null || userId.isEmpty) {
        _showPhotoMessage('Profile photo could not be updated.', isError: true);
        return;
      }
      setState(() => _isUploadingPhoto = true);
      try {
        await service.uploadAndUpdate(
          userId: userId,
          bytes: bytes,
          previousAvatarUrl: profile['avatar_url'] as String?,
        );
        if (!mounted) return;
        ref.invalidate(currentProfileProvider);
        _showPhotoMessage('Profile photo updated.');
      } on ProfilePictureUpdateException {
        if (mounted) {
          _showPhotoMessage(
            'The profile photo update could not be confirmed. Refresh your profile before trying again.',
            isError: true,
          );
        }
      } catch (_) {
        if (mounted) {
          _showPhotoMessage(
            'Could not upload the profile photo. Check your connection and try again.',
            isError: true,
          );
        }
      } finally {
        if (mounted) setState(() => _isUploadingPhoto = false);
      }
    } on ProfileImageValidationException catch (error) {
      if (mounted) {
        _showPhotoMessage(_validationMessage(error.issue), isError: true);
      }
    } catch (_) {
      if (mounted) {
        _showPhotoMessage(
          'Could not select a photo. Check permissions and try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isChoosingPhoto = false);
    }
  }

  String _validationMessage(ProfileImageValidationIssue issue) =>
      switch (issue) {
        ProfileImageValidationIssue.empty =>
          'The selected image is empty. Choose another photo.',
        ProfileImageValidationIssue.tooLarge =>
          'Image must be 5 MB or smaller.',
        ProfileImageValidationIssue.unsupportedFormat =>
          'Use a JPEG, PNG, WebP, or GIF image.',
      };

  void _showPhotoMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      AppTheme.feedbackSnackBar(
        context,
        message: context.l10n.text(message),
        isError: isError,
      ),
    );
  }

  Future<void> _editProfile(Map<String, dynamic> profile) async {
    if (_isEditingProfile) return;
    final nameController = TextEditingController(
      text: profile['full_name'] as String? ?? '',
    );
    final phoneController = TextEditingController(
      text: profile['phone'] as String? ?? '',
    );
    final formKey = GlobalKey<FormState>();
    var saving = false;
    String? errorMessage;
    setState(() => _isEditingProfile = true);

    try {
      final updated = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(context.l10n.text('Edit profile information')),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('Full name'),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                              ? context.l10n.text('Enter your full name.')
                              : value.trim().length > 120
                                  ? context.l10n.text('Name is too long.')
                                  : null,
                    ),
                    const SizedBox(height: AppTheme.spacingSm),
                    TextFormField(
                      controller: phoneController,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('Phone (optional)'),
                      ),
                      validator: (value) {
                        final phoneError =
                            ProfileInformationService.validatePhone(
                          value ?? '',
                        );
                        return phoneError == null
                            ? null
                            : context.l10n.text(phoneError);
                      },
                    ),
                    if (errorMessage != null) ...[
                      const SizedBox(height: AppTheme.spacingSm),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          context.l10n.error(errorMessage!),
                          style: TextStyle(color: context.tokens.error),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(dialogContext, false),
                child: Text(context.l10n.text('Cancel')),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() {
                          saving = true;
                          errorMessage = null;
                        });
                        try {
                          await ProfileInformationService(
                            ref.read(supabaseClientProvider),
                          ).updateCurrentUser(
                            originalFullName:
                                profile['full_name'] as String? ?? '',
                            originalPhone: profile['phone'] as String? ?? '',
                            fullName: nameController.text,
                            phone: phoneController.text,
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext, true);
                          }
                        } catch (error) {
                          setDialogState(() {
                            saving = false;
                            errorMessage = error is ProfileInformationException
                                ? error.message
                                : 'Profile information could not be saved.';
                          });
                        }
                      },
                child: saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.l10n.text('Save')),
              ),
            ],
          ),
        ),
      );
      if (updated == true && mounted) {
        ref.invalidate(currentProfileProvider);
        _showPhotoMessage('Profile information updated.');
      }
    } finally {
      nameController.dispose();
      phoneController.dispose();
      if (mounted) setState(() => _isEditingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authNotifierProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final preferences = ref.watch(appPreferencesProvider);
    final preferenceController = ref.read(appPreferencesProvider.notifier);
    final email = profile?['email'] as String? ?? 'No email';
    final fullName = profile?['full_name'] as String? ?? email;
    final role = profile?['role'] as String?;

    final roleLabel = switch (role) {
      'owner' => context.l10n.text('Gym Owner'),
      'trainer' => context.l10n.text('Certified Trainer'),
      'trainee' => context.l10n.text('Trainee'),
      _ => context.l10n.text('GymGenie member'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.text('Settings'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              // ── Profile Card ─────────────────────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                decoration: BoxDecoration(
                  color: context.tokens.surface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
                child: Row(
                  children: [
                    Stack(
                      alignment: AlignmentDirectional.bottomEnd,
                      children: [
                        UserAvatar(
                          name: fullName,
                          imageUrl: profile?['avatar_url'] as String?,
                          radius: 34,
                          backgroundColor: context.tokens.primary,
                          foregroundColor: Colors.white,
                        ),
                        if (_isUploadingPhoto)
                          const Positioned.fill(
                            child: CircleAvatar(
                              backgroundColor: Colors.black54,
                              child: SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        IconButton.filledTonal(
                          tooltip: context.l10n.text('Change profile photo'),
                          visualDensity: VisualDensity.compact,
                          style: IconButton.styleFrom(
                            minimumSize: const Size(36, 36),
                            padding: const EdgeInsets.all(8),
                          ),
                          onPressed: _isChoosingPhoto || _isUploadingPhoto
                              ? null
                              : () => _chooseProfilePhoto(profile),
                          icon: const Icon(Icons.camera_alt_outlined, size: 17),
                        ),
                      ],
                    ),
                    const SizedBox(width: AppTheme.spacingMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fullName,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AppTheme.spacingXs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.tokens.primaryContainer,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusSm),
                            ),
                            child: Text(
                              roleLabel,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.tokens.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.spacingLg),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  onPressed: profile == null || _isEditingProfile
                      ? null
                      : () => _editProfile(profile),
                  icon: _isEditingProfile
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.edit_outlined),
                  label: Text(context.l10n.text('Edit profile information')),
                ),
              ),
              if (role == 'trainee') ...[
                const SizedBox(height: AppTheme.spacingMd),
                Material(
                  color: context.tokens.surface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  child: InkWell(
                    key: const ValueKey('settings-edit-personal-data-tile'),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    onTap: () => context.navPush(AppRoutes.editPersonalData),
                    child: Padding(
                      padding: const EdgeInsets.all(AppTheme.spacingMd),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: context.tokens.primaryContainer,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusSm),
                            ),
                            child: Icon(
                              Icons.monitor_weight_outlined,
                              color: context.tokens.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: AppTheme.spacingMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.l10n.text('Edit personal data'),
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  context.l10n.text(
                                    'Height, weight, date of birth, goal & notes',
                                  ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: context.tokens.onSurfaceMuted,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: context.tokens.onSurfaceMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppTheme.spacingLg),

              Text(
                context.l10n.text('Appearance & language'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: AppTheme.spacingMd),
              Container(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                decoration: BoxDecoration(
                  color: context.tokens.surface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: preferences.language,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('Language'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'en',
                          child: Text(context.l10n.text('English')),
                        ),
                        DropdownMenuItem(
                          value: 'ar',
                          child: Text(context.l10n.text('Arabic')),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          preferenceController.setLanguage(value);
                        }
                      },
                    ),
                    const SizedBox(height: AppTheme.spacingMd),
                    DropdownButtonFormField<ThemeMode>(
                      initialValue: preferences.themeMode,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('Theme'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text(context.l10n.text('System')),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text(context.l10n.text('Light')),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text(context.l10n.text('Dark')),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) preferenceController.setTheme(value);
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppTheme.spacingLg),

              // ── Security Section: Change Password ───────────────────
              Text(
                context.l10n.text('Security'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: AppTheme.spacingXs),
              Text(
                context.l10n.text('Settings → Security → Change Password'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.tokens.onSurfaceMuted,
                    ),
              ),
              const SizedBox(height: AppTheme.spacingMd),

              Container(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                decoration: BoxDecoration(
                  color: context.tokens.surface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.lock_reset_rounded,
                            color: context.tokens.primary,
                            size: 22,
                          ),
                          const SizedBox(width: AppTheme.spacingSm),
                          Text(
                            context.l10n.text('Change Password'),
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spacingXs),
                      Text(
                        context.l10n.text(
                            'Update your password securely. You must provide your current password for verification.'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: context.tokens.onSurfaceMuted,
                            ),
                      ),
                      const SizedBox(height: AppTheme.spacingMd),

                      // Current Password
                      TextFormField(
                        controller: _currentPasswordController,
                        obscureText: _obscureCurrent,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: context.l10n.text('Current Password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureCurrent
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                            onPressed: () {
                              setState(
                                  () => _obscureCurrent = !_obscureCurrent);
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return context.l10n
                                .text('Please enter your current password');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppTheme.spacingMd),

                      // New Password
                      TextFormField(
                        controller: _newPasswordController,
                        obscureText: _obscureNew,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: context.l10n.text('New Password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureNew
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                            onPressed: () {
                              setState(() => _obscureNew = !_obscureNew);
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return context.l10n
                                .text('Please enter a new password');
                          }
                          if (value.length < AppConstants.passwordMinLength) {
                            return context.l10n.text(
                              'Password must be at least 8 characters.',
                            );
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppTheme.spacingMd),

                      // Confirm New Password
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirm,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleChangePassword(),
                        decoration: InputDecoration(
                          labelText: context.l10n.text('Confirm New Password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureConfirm
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                            onPressed: () {
                              setState(
                                  () => _obscureConfirm = !_obscureConfirm);
                            },
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return context.l10n
                                .text('Please confirm your new password');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppTheme.spacingLg),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed:
                              _isSubmitting ? null : _handleChangePassword,
                          child: _isSubmitting
                              ? SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: context.tokens.onSurfaceMuted,
                                  ),
                                )
                              : Text(context.l10n.text('Update Password')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spacingLg),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await ref.read(authNotifierProvider.notifier).signOut();
                    if (!context.mounted) return;
                    context.navGo(AppRoutes.login);
                  },
                  icon: const Icon(Icons.logout),
                  label: Text(context.l10n.text('Sign out')),
                ),
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}
