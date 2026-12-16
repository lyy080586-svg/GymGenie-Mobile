/// GymGenie — Forgot Password Page
///
/// Allows the user to request a password reset email via Supabase.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/widgets/auth_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  bool _isLoading = false;
  bool _isSubmitted = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final result = await ref
        .read(authNotifierProvider.notifier)
        .resetPasswordForEmail(
          email: email,
          redirectTo: 'io.supabase.gymgenie://reset-password',
        );

    if (!mounted) return;
    setState(() => _isLoading = false);

    switch (result) {
      case ApiSuccess():
        setState(() => _isSubmitted = true);
      case ApiFailure(:final exception):
        setState(() => _errorMessage = exception.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return GgScaffold(
      title: l10n.text('Forgot Password'),
      constrainBody: false,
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
                child: _isSubmitted
                    ? _buildSuccessView(context)
                    : _buildFormView(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessView(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return GgCard(
      padding: EdgeInsetsDirectional.all(tokens.spacingLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthHeader(
            icon: Icons.mark_email_read_outlined,
            tone: GgStatusTone.success,
            title: l10n.text('Check Your Email'),
            subtitle: l10n.text(
              'If an account exists for {email}, we have sent instructions to reset your password.',
              values: {'email': _emailController.text.trim()},
            ),
          ),
          SizedBox(height: tokens.spacingLg),
          GgButton(
            label: l10n.text('Back to Sign In'),
            expand: true,
            onPressed: () => context.navReplace(AppRoutes.login),
          ),
        ],
      ),
    );
  }

  Widget _buildFormView(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthHeader(
          icon: Icons.lock_reset_rounded,
          title: l10n.text('Reset Password'),
          subtitle: l10n.text(
            'Enter your registered email address and we will send you a link to reset your password.',
          ),
        ),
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
                    key: const ValueKey('forgot-password-error-banner'),
                  ),
                  SizedBox(height: tokens.spacingMd),
                ],
                GgTextField(
                  controller: _emailController,
                  label: l10n.text('Email Address'),
                  hint: l10n.text('Email example'),
                  prefixIcon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  forceLtr: true,
                  enabled: !_isLoading,
                  autofillHints: const [AutofillHints.email],
                  onFieldSubmitted: (_) => _handleReset(),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.text('Please enter your email');
                    }
                    if (!isValidAuthEmail(value)) {
                      return l10n.text('Please enter a valid email address');
                    }
                    return null;
                  },
                ),
                SizedBox(height: tokens.spacingLg),
                GgButton(
                  label: l10n.text('Send Reset Link'),
                  isLoading: _isLoading,
                  expand: true,
                  onPressed: _handleReset,
                ),
                SizedBox(height: tokens.spacingSm),
                GgButton(
                  label: l10n.text('Back to Sign In'),
                  variant: GgButtonVariant.ghost,
                  expand: true,
                  onPressed: _isLoading
                      ? null
                      : () {
                          if (Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          } else {
                            context.navReplace(AppRoutes.login);
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
