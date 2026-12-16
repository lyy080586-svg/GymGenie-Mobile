/// GymGenie — Reset Password Page
///
/// Allows a user arriving from a recovery deep link or mandatory password
/// reset to set a new password.
library;

import 'dart:async' as async;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/auth/presentation/widgets/auth_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({
    super.key,
    this.isMandatory = false,
    this.requestTimeout = const Duration(seconds: 20),
  });

  final bool isMandatory;
  final Duration requestTimeout;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

enum _PasswordStrength { empty, weak, fair, strong }

_PasswordStrength _evaluatePasswordStrength(String value) {
  if (value.isEmpty) return _PasswordStrength.empty;
  if (value.length < AppConstants.passwordMinLength) {
    return _PasswordStrength.weak;
  }
  final hasLetters = RegExp(r'[A-Za-z]').hasMatch(value);
  final hasDigits = RegExp(r'\d').hasMatch(value);
  final hasUpperAndLower =
      RegExp(r'[A-Z]').hasMatch(value) && RegExp(r'[a-z]').hasMatch(value);
  final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(value);

  if (value.length >= 10 && hasLetters && hasDigits && (hasUpperAndLower || hasSymbol)) {
    return _PasswordStrength.strong;
  }
  if (hasLetters && hasDigits) {
    return _PasswordStrength.fair;
  }
  return _PasswordStrength.weak;
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _passwordSavedPendingFlagClear = false;
  String? _savedUserEmail;
  String? _savedNewPassword;
  String? _errorMessage;
  _PasswordStrength _passwordStrength = _PasswordStrength.empty;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleUpdate() async {
    if (_isLoading) return;
    if (_passwordSavedPendingFlagClear) {
      await _handleRetryFlagClear();
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword != confirmPassword) {
      setState(() {
        _errorMessage = context.l10n.text('New passwords do not match.');
      });
      return;
    }

    final currentEmail = ref.read(authNotifierProvider).user?.email;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await ref
          .read(authNotifierProvider.notifier)
          .updatePassword(newPassword: newPassword)
          .timeout(widget.requestTimeout);

      if (!mounted) return;
      _handleResult(
        result,
        email: currentEmail,
        newPassword: newPassword,
      );
    } on async.TimeoutException catch (e, st) {
      AppLogger.e(
        'ResetPasswordPage updatePassword timed out',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = context.l10n.text(
          'The request timed out. Please try again.',
        );
      });
    } catch (e, st) {
      AppLogger.e(
        'ResetPasswordPage unexpected error while updating password',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = context.l10n.error(e);
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleRetryFlagClear() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await ref
          .read(authNotifierProvider.notifier)
          .completeMandatoryFlagClear(
            email: _savedUserEmail,
            newPassword: _savedNewPassword,
          )
          .timeout(widget.requestTimeout);

      if (!mounted) return;
      _handleResult(
        result,
        email: _savedUserEmail,
        newPassword: _savedNewPassword,
      );
    } on async.TimeoutException catch (e, st) {
      AppLogger.e(
        'ResetPasswordPage retry flag-clear timed out',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = context.l10n.text(
          'Your new password was saved, but finishing your account setup failed. Tap retry to finish without changing your password again.',
        );
      });
    } catch (e, st) {
      AppLogger.e(
        'ResetPasswordPage unexpected error while retrying flag clear',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = context.l10n.text(
          'Your new password was saved, but finishing your account setup failed. Tap retry to finish without changing your password again.',
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _handleResult(
    ApiResponse<void> result, {
    required String? email,
    required String? newPassword,
  }) {
    switch (result) {
      case ApiSuccess():
        final authState = ref.read(authNotifierProvider);
        if (widget.isMandatory && authState.mustChangePassword) {
          AppLogger.w(
            'ResetPasswordPage: mustChangePassword remained true after updatePassword success.',
          );
          setState(() {
            _passwordSavedPendingFlagClear = true;
            _savedUserEmail = email;
            _savedNewPassword = newPassword;
            _errorMessage = context.l10n.text(
              'Your new password was saved, but finishing your account setup failed. Tap retry to finish without changing your password again.',
            );
          });
          return;
        }
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            AppTheme.feedbackSnackBar(
              context,
              message: context.l10n.text(
                'Password updated successfully! Welcome to GymGenie.',
              ),
            ),
          );
        final currentSession = authState.session;
        if (!mounted) return;
        if (currentSession != null) {
          final role =
              ref.read(currentProfileProvider).valueOrNull?['role'] as String?;
          context.navReplace(AppRoutes.homeForRole(role));
        } else {
          context.navReplace(AppRoutes.login);
        }
      case ApiFailure(:final exception):
        if (exception is PasswordFlagClearException) {
          AppLogger.e(
            'ResetPasswordPage Step 2 (flag clear) failed (code=${exception.errorCode ?? 'none'}): $exception',
            error: exception.originalError ?? exception,
          );
          setState(() {
            _passwordSavedPendingFlagClear = true;
            _savedUserEmail = email;
            _savedNewPassword = newPassword;
            _errorMessage = context.l10n.error(exception);
          });
          return;
        }
        AppLogger.e(
          'ResetPasswordPage Step 1 (password update) failed: $exception',
          error: exception.originalError ?? exception,
        );
        final localizedMessage = context.l10n.error(exception);
        if (exception is SessionExpiredException) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              AppTheme.feedbackSnackBar(
                context,
                message: localizedMessage,
                isError: true,
              ),
            );
          context.navReplace(AppRoutes.login);
          return;
        }
        setState(() => _errorMessage = localizedMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    // Pre-warm profile resolution so successful password reset can route
    // directly to the user's role home without blocking submission.
    ref.watch(currentProfileProvider);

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
                                AuthInlineBanner(
                                  key: const ValueKey(
                                    'reset-password-error-banner',
                                  ),
                                  tone: _passwordSavedPendingFlagClear
                                      ? GgStatusTone.warning
                                      : GgStatusTone.danger,
                                  icon: _passwordSavedPendingFlagClear
                                      ? Icons.warning_amber_rounded
                                      : Icons.error_outline_rounded,
                                  message: _errorMessage!,
                                ),
                                SizedBox(height: tokens.spacingMd),
                              ],
                              GgPasswordField(
                                controller: _newPasswordController,
                                label: l10n.text('New Password'),
                                helperText: l10n.text(
                                  'Use at least 8 characters with letters and numbers.',
                                ),
                                textInputAction: TextInputAction.next,
                                enabled: !_isLoading &&
                                    !_passwordSavedPendingFlagClear,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                onChanged: (value) {
                                  final next = _evaluatePasswordStrength(value);
                                  if (next != _passwordStrength) {
                                    setState(() => _passwordStrength = next);
                                  }
                                },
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
                              if (_passwordStrength !=
                                  _PasswordStrength.empty) ...[
                                SizedBox(height: tokens.spacingXs),
                                _PasswordStrengthHint(
                                  strength: _passwordStrength,
                                ),
                              ],
                              SizedBox(height: tokens.spacingMd),
                              GgPasswordField(
                                controller: _confirmPasswordController,
                                label: l10n.text('Confirm New Password'),
                                textInputAction: TextInputAction.done,
                                enabled: !_isLoading &&
                                    !_passwordSavedPendingFlagClear,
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
                                key: const ValueKey(
                                  'reset-password-submit-button',
                                ),
                                label: l10n.text(
                                  _passwordSavedPendingFlagClear
                                      ? 'Retry finishing setup'
                                      : 'Save New Password',
                                ),
                                isLoading: _isLoading,
                                expand: true,
                                onPressed: _handleUpdate,
                              ),
                              if (_passwordSavedPendingFlagClear) ...[
                                SizedBox(height: tokens.spacingSm),
                                GgButton(
                                  key: const ValueKey(
                                    'reset-password-relogin-button',
                                  ),
                                  label: l10n.text('Sign in with new password'),
                                  variant: GgButtonVariant.ghost,
                                  expand: true,
                                  onPressed: _isLoading
                                      ? null
                                      : () async {
                                          await ref
                                              .read(
                                                authNotifierProvider.notifier,
                                              )
                                              .signOut();
                                          if (context.mounted) {
                                            context.navReplace(AppRoutes.login);
                                          }
                                        },
                                ),
                              ],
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

class _PasswordStrengthHint extends StatelessWidget {
  const _PasswordStrengthHint({required this.strength});

  final _PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    final (label, color, fillFraction) = switch (strength) {
      _PasswordStrength.weak => (
          l10n.text('Password strength: Weak'),
          tokens.error,
          0.33,
        ),
      _PasswordStrength.fair => (
          l10n.text('Password strength: Fair'),
          tokens.warning,
          0.66,
        ),
      _PasswordStrength.strong => (
          l10n.text('Password strength: Strong'),
          tokens.success,
          1.0,
        ),
      _PasswordStrength.empty => ('', tokens.onSurfaceMuted, 0.0),
    };

    return Semantics(
      liveRegion: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusFull),
            child: LinearProgressIndicator(
              value: fillFraction,
              minHeight: 5,
              backgroundColor: tokens.surfaceVariant,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
