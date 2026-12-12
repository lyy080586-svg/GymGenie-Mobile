/// GymGenie — Reset Password Page
///
/// Allows user arriving from recovery deep link to set a new password.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key, this.isMandatory = false});

  final bool isMandatory;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleUpdate() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text('New passwords do not match.')),
          backgroundColor: context.tokens.error,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    final result = await ref
        .read(authNotifierProvider.notifier)
        .updatePassword(newPassword: newPassword);

    if (!mounted) return;
    setState(() => _isLoading = false);

    switch (result) {
      case ApiSuccess():
        final authState = ref.read(authNotifierProvider);
        if (widget.isMandatory && authState.mustChangePassword) {
          ScaffoldMessenger.of(context).showSnackBar(
            AppTheme.feedbackSnackBar(
              context,
              message: context.l10n.text(
                'Failed to complete mandatory password change. Please try again.',
              ),
              isError: true,
            ),
          );
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.text(
              'Password updated successfully! Welcome to GymGenie.',
            ),
          ),
        );
        final currentSession = authState.session;
        if (mounted) {
          if (currentSession != null) {
            context.navReplace(AppRoutes.home);
          } else {
            context.navReplace(AppRoutes.login);
          }
        }
      case ApiFailure(:final exception):
        ScaffoldMessenger.of(context).showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.error(exception.message),
            isError: true,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.isMandatory,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.text(widget.isMandatory ? 'Password Change Required' : 'Create New Password')),
          automaticallyImplyLeading: !widget.isMandatory,
          actions: [
            if (widget.isMandatory)
              TextButton(
                onPressed: () async {
                  await ref.read(authNotifierProvider.notifier).signOut();
                  if (context.mounted) {
                    context.navReplace(AppRoutes.login);
                  }
                },
                child: Text(context.l10n.text('Sign Out')),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.spacingLg),
              child: Align(
                alignment: AlignmentDirectional.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        gradient: context.tokens.primaryGradient,
                        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      ),
                      child: const Icon(
                        Icons.lock_outline,
                        size: 36,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacingLg),
                    Text(
                      context.l10n.text(widget.isMandatory ? 'Password Change Required' : 'Set New Password'),
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: AppTheme.spacingSm),
                    Text(
                      context.l10n.text(widget.isMandatory
                          ? 'Your password was reset by an administrator. You must set a new password before accessing your account.'
                          : 'Enter and confirm your new account password below.'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: context.tokens.onSurfaceMuted,
                          ),
                    ),
                    if (widget.isMandatory) ...[
                      const SizedBox(height: AppTheme.spacingMd),
                      Container(
                        key: const ValueKey('mandatory-password-banner'),
                        padding: const EdgeInsets.all(AppTheme.spacingMd),
                        decoration: BoxDecoration(
                          color: context.tokens.warningContainer,
                          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                          border: Border.all(
                            color: context.tokens.warning.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: context.tokens.onWarningContainer,
                              size: 20,
                            ),
                            const SizedBox(width: AppTheme.spacingSm),
                            Expanded(
                              child: Text(
                                context.l10n.text('Please create a strong new password to secure your account.'),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: context.tokens.onWarningContainer,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  const SizedBox(height: AppTheme.spacingXl),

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
                        return context.l10n.text('Please enter a new password');
                      }
                      if (value.length < 6) {
                        return context.l10n.text('Password must be at least 6 characters');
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
                    onFieldSubmitted: (_) => _handleUpdate(),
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
                          setState(() => _obscureConfirm = !_obscureConfirm);
                        },
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return context.l10n.text('Please confirm your new password');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppTheme.spacingLg),

                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleUpdate,
                      child: _isLoading
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.tokens.onSurfaceMuted,
                              ),
                            )
                          : Text(context.l10n.text('Save New Password')),
                    ),
                  ),
                ],
              ),
            ),
            ),
            ),
          ),
        ),
      ),
    ),
  );
}
}

