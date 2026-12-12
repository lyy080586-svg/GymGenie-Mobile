/// GymGenie — Login Page
///
/// Handles email/password sign-in and guest mode.
/// Provides navigation to the registration page.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    await ref.read(authNotifierProvider.notifier).signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);

    // Navigate on successful auth.
    ref.listen<AppAuthState>(authNotifierProvider, (prev, next) {
      if (next.status == AuthStatus.authenticated) {
        if (next.mustChangePassword) {
          context.navReplace(
            '${AppRoutes.resetPassword}?mandatory=true',
            extra: const {'isMandatory': true},
          );
        } else {
          context.navReplace(AppRoutes.home);
        }
      }
      if (next.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.error(next.errorMessage!),
            isError: true,
          ),
        );
      }
    });

    final isLoading = authState.status == AuthStatus.loading;

    return Scaffold(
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
                  // Logo
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: context.tokens.primaryGradient,
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      boxShadow: [
                        BoxShadow(
                          color: context.tokens.primary.withValues(alpha: 0.3),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.fitness_center_rounded,
                      size: 40,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingLg),
                  Text(
                    context.l10n.text('Welcome Back'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  Text(
                    context.l10n.text('Sign in with the account provided by your gym'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.tokens.onSurfaceMuted,
                        ),
                  ),
                  const SizedBox(height: AppTheme.spacingXl),

                  // Email field
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: context.l10n.text('Email'),
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return context.l10n.text('Please enter your email');
                      }
                      if (!value.contains('@')) {
                        return context.l10n.text('Please enter a valid email');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppTheme.spacingMd),

                  // Password field
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _handleLogin(),
                    decoration: InputDecoration(
                      hintText: context.l10n.text('Password'),
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () {
                          setState(() => _obscurePassword = !_obscurePassword);
                        },
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return context.l10n.text('Please enter your password');
                      }
                      if (value.length < 6) {
                        return context.l10n.text('Password must be at least 6 characters');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppTheme.spacingXs),

                  // Forgot Password link
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => context.navPush(
                        AppRoutes.forgotPassword,
                      ),
                      child: Text(
                        context.l10n.text('Forgot Password?'),
                        style: TextStyle(
                          color: context.tokens.primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingSm),

                  // Sign In button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : _handleLogin,
                      child: isLoading
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.tokens.onSurfaceMuted,
                              ),
                            )
                          : Text(context.l10n.text('Sign In')),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingMd),

                  const SizedBox(height: AppTheme.spacingMd),
                  Text(
                    context.l10n.text('Gym Owner accounts are created by your gym. Ask your owner if you need access.'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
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
