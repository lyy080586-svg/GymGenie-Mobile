/// GymGenie — Reset Password Page
///
/// Allows a user arriving from a recovery deep link or mandatory password
/// reset to set a new password.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/widgets/auth_widgets.dart';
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

  bool _isLoading = false;
  String? _errorMessage;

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
      setState(() {
        _errorMessage = context.l10n.text('New passwords do not match.');
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await ref
        .read(authNotifierProvider.notifier)
        .updatePassword(newPassword: newPassword);

    if (!mounted) return;
    setState(() => _isLoading = false);

    switch (result) {
      case ApiSuccess():
        final authState = ref.read(authNotifierProvider);
        if (widget.isMandatory && authState.mustChangePassword) {
          setState(() {
            _errorMessage = context.l10n.text(
              'Failed to complete mandatory password change. Please try again.',
            );
          });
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
        setState(() => _errorMessage = exception.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return PopScope(
      canPop: !widget.isMandatory,
      child: GgScaffold(
        title: l10n.text(
          widget.isMandatory
              ? 'Password Change Required'
              : 'Create New Password',
        ),
        automaticallyImplyLeading: !widget.isMandatory,
        constrainBody: false,
        actions: widget.isMandatory
            ? [
                GgButton(
                  label: l10n.text('Sign Out'),
                  variant: GgButtonVariant.ghost,
                  onPressed: _isLoading
                      ? null
                      : () async {
                          await ref
                              .read(authNotifierProvider.notifier)
                              .signOut();
                          if (context.mounted) {
                            context.navReplace(AppRoutes.login);
                          }
                        },
                ),
              ]
            : null,
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: GgConstrainedContent(
                  maxWidth: 460,
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: tokens.spacingMd,
                    vertical: tokens.spacingLg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AuthHeader(
                        icon: Icons.lock_outline_rounded,
                        title: l10n.text(
                          widget.isMandatory
                              ? 'Password Change Required'
                              : 'Set New Password',
                        ),
                        subtitle: l10n.text(
                          widget.isMandatory
                              ? 'Your password was reset by an administrator. You must set a new password before accessing your account.'
                              : 'Enter and confirm your new account password below.',
                        ),
                      ),
                      if (widget.isMandatory) ...[
                        SizedBox(height: tokens.spacingMd),
                        AuthInlineBanner(
                          key: const ValueKey('mandatory-password-banner'),
                          tone: GgStatusTone.warning,
                          icon: Icons.info_outline_rounded,
                          message: l10n.text(
                            'Please create a strong new password to secure your account.',
                          ),
                        ),
                      ],
                      SizedBox(height: tokens.spacingLg),
                      GgCard(
                        padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_errorMessage != null) ...[
                                AuthInlineBanner.fromError(
                                  context,
                                  _errorMessage!,
                                  key: const ValueKey(
                                    'reset-password-error-banner',
                                  ),
                                ),
                                SizedBox(height: tokens.spacingMd),
                              ],
                              GgPasswordField(
                                controller: _newPasswordController,
                                label: l10n.text('New Password'),
                                textInputAction: TextInputAction.next,
                                enabled: !_isLoading,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return l10n.text(
                                      'Please enter a new password',
                                    );
                                  }
                                  if (value.length <
                                      AppConstants.passwordMinLength) {
                                    return l10n.text(
                                      'Password must be at least 8 characters.',
                                    );
                                  }
                                  return null;
                                },
                              ),
                              SizedBox(height: tokens.spacingMd),
                              GgPasswordField(
                                controller: _confirmPasswordController,
                                label: l10n.text('Confirm New Password'),
                                textInputAction: TextInputAction.done,
                                enabled: !_isLoading,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                onFieldSubmitted: (_) => _handleUpdate(),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return l10n.text(
                                      'Please confirm your new password',
                                    );
                                  }
                                  if (value != _newPasswordController.text) {
                                    return l10n.text(
                                      'New passwords do not match.',
                                    );
                                  }
                                  return null;
                                },
                              ),
                              SizedBox(height: tokens.spacingLg),
                              GgButton(
                                label: l10n.text('Save New Password'),
                                isLoading: _isLoading,
                                expand: true,
                                onPressed: _handleUpdate,
                              ),
                            ],
                          ),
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
    );
  }
}
