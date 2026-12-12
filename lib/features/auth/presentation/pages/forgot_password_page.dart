/// GymGenie — Forgot Password Page
///
/// Allows the user to request a password reset email via Supabase.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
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

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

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
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.text('Forgot Password')),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppTheme.spacingLg),
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: context.tokens.successContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.mark_email_read_outlined,
            size: 36,
            color: context.tokens.onSuccessContainer,
          ),
        ),
        const SizedBox(height: AppTheme.spacingLg),
        Text(
          context.l10n.text('Check Your Email'),
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: AppTheme.spacingSm),
        Text(
          context.l10n.text(
            'If an account exists for {email}, we have sent instructions to reset your password.',
            values: {'email': _emailController.text.trim()},
          ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.tokens.onSurfaceMuted,
              ),
        ),
        const SizedBox(height: AppTheme.spacingXl),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => context.navReplace(
              AppRoutes.login,
            ),
            child: Text(context.l10n.text('Back to Sign In')),
          ),
        ),
      ],
    );
  }

  Widget _buildFormView(BuildContext context) {
    return Form(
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
              Icons.lock_reset_rounded,
              size: 36,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: AppTheme.spacingLg),
          Text(
            context.l10n.text('Reset Password'),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: AppTheme.spacingSm),
          Text(
            context.l10n.text('Enter your registered email address and we will send you a link to reset your password.'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.tokens.onSurfaceMuted,
                ),
          ),
          const SizedBox(height: AppTheme.spacingXl),

          // Email
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleReset(),
            decoration: InputDecoration(
              labelText: context.l10n.text('Email Address'),
              hintText: context.l10n.text('Email example'),
              prefixIcon: const Icon(Icons.email_outlined),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return context.l10n.text('Please enter your email');
              }
              if (!value.contains('@')) {
                return context.l10n.text('Please enter a valid email address');
              }
              return null;
            },
          ),
          const SizedBox(height: AppTheme.spacingLg),

          // Submit Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleReset,
              child: _isLoading
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.tokens.onSurfaceMuted,
                      ),
                    )
                  : Text(context.l10n.text('Send Reset Link')),
            ),
          ),
          const SizedBox(height: AppTheme.spacingMd),

          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.text('Back to Sign In')),
          ),
        ],
      ),
    );
  }
}

