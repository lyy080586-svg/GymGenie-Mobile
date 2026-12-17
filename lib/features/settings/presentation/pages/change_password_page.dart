/// GymGenie — Change Password Page
///
/// Reached from Settings -> Account -> Change Password.
/// Keeps the existing 8-character policy, current-password verification,
/// double-submit prevention, and localized error feedback intact.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;

    return GgScaffold(
      title: l10n.text('Change Password'),
      maxContentWidth: 600,
      body: SingleChildScrollView(
        padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingMd),
        child: GgCard(
          padding: EdgeInsetsDirectional.all(tokens.spacingLg),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lock_reset_rounded,
                      color: tokens.primary,
                      size: 22,
                    ),
                    SizedBox(width: tokens.spacingSm),
                    Expanded(
                      child: Text(
                        l10n.text('Change Password'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spacingXs),
                Text(
                  l10n.text(
                    'Update your password securely. You must provide your current password for verification.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                ),
                SizedBox(height: tokens.spacingLg),

                // Current Password
                TextFormField(
                  key: const ValueKey('change-password-current-field'),
                  controller: _currentPasswordController,
                  obscureText: _obscureCurrent,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.text('Current Password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: l10n.text(
                        _obscureCurrent ? 'Show password' : 'Hide password',
                      ),
                      icon: Icon(
                        _obscureCurrent
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () {
                        setState(() => _obscureCurrent = !_obscureCurrent);
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return l10n.text('Please enter your current password');
                    }
                    return null;
                  },
                ),
                SizedBox(height: tokens.spacingMd),

                // New Password
                TextFormField(
                  key: const ValueKey('change-password-new-field'),
                  controller: _newPasswordController,
                  obscureText: _obscureNew,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.text('New Password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: l10n.text(
                        _obscureNew ? 'Show password' : 'Hide password',
                      ),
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
                      return l10n.text('Please enter a new password');
                    }
                    if (value.length < AppConstants.passwordMinLength) {
                      return l10n.text('Password must be at least 8 characters.');
                    }
                    return null;
                  },
                ),
                SizedBox(height: tokens.spacingMd),

                // Confirm New Password
                TextFormField(
                  key: const ValueKey('change-password-confirm-field'),
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirm,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _handleChangePassword(),
                  decoration: InputDecoration(
                    labelText: l10n.text('Confirm New Password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: l10n.text(
                        _obscureConfirm ? 'Show password' : 'Hide password',
                      ),
                      icon: Icon(
                        _obscureConfirm
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () {
                        setState(() => _obscureConfirm = !_obscureConfirm);
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return l10n.text('Please confirm your new password');
                    }
                    return null;
                  },
                ),
                SizedBox(height: tokens.spacingLg),

                // Submit Button
                GgButton(
                  key: const ValueKey('change-password-submit-button'),
                  label: l10n.text('Update Password'),
                  minHeight: 52,
                  isLoading: _isSubmitting,
                  expand: true,
                  onPressed: _handleChangePassword,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
