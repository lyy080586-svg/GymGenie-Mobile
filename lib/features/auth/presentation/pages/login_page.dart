/// GymGenie — Login Page
///
/// Handles email/password sign-in for gym owners, trainers, and trainees.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/auth/presentation/widgets/auth_widgets.dart';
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
  bool _submitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_submitting) return;
    final authStatus = ref.read(authNotifierProvider).status;
    if (authStatus == AuthStatus.loading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);
    try {
      await ref.read(authNotifierProvider.notifier).signIn(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final authState = ref.watch(authNotifierProvider);
    final isLoading = _submitting || authState.status == AuthStatus.loading;

    ref.listen<AppAuthState>(authNotifierProvider, (prev, next) {
      if (next.status == AuthStatus.authenticated) {
        if (next.mustChangePassword) {
          context.navReplace(
            '${AppRoutes.resetPassword}?mandatory=true',
            extra: const {'isMandatory': true},
          );
        } else if (next.isPasswordRecovery) {
          context.navReplace(AppRoutes.resetPassword);
        } else {
          context.navReplace(AppRoutes.home);
        }
      }
    });

    return GgScaffold(
      showAppBar: false,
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuthHeader(
                      icon: Icons.fitness_center_rounded,
                      title: l10n.text('Welcome Back'),
                      subtitle: l10n.text(
                        'Sign in with the account provided by your gym',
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
                            if (authState.errorMessage != null) ...[
                              AuthInlineBanner.fromError(
                                context,
                                authState.errorMessage!,
                                key: const ValueKey('login-error-banner'),
                              ),
                              SizedBox(height: tokens.spacingMd),
                            ],
                            GgTextField(
                              controller: _emailController,
                              label: l10n.text('Email'),
                              hint: l10n.text('Email example'),
                              prefixIcon: Icons.email_outlined,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              forceLtr: true,
                              enabled: !isLoading,
                              autofillHints: const [AutofillHints.email],
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return l10n.text('Please enter your email');
                                }
                                if (!isValidAuthEmail(value)) {
                                  return l10n.text(
                                    'Please enter a valid email',
                                  );
                                }
                                return null;
                              },
                            ),
                            SizedBox(height: tokens.spacingMd),
                            GgPasswordField(
                              controller: _passwordController,
                              label: l10n.text('Password'),
                              textInputAction: TextInputAction.done,
                              enabled: !isLoading,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _handleLogin(),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return l10n.text(
                                    'Please enter your password',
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
                            SizedBox(height: tokens.spacingXs),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: GgButton(
                                label: l10n.text('Forgot Password?'),
                                variant: GgButtonVariant.ghost,
                                onPressed: isLoading
                                    ? null
                                    : () => context.navPush(
                                          AppRoutes.forgotPassword,
                                        ),
                              ),
                            ),
                            SizedBox(height: tokens.spacingSm),
                            GgButton(
                              label: l10n.text('Sign In'),
                              isLoading: isLoading,
                              expand: true,
                              onPressed: _handleLogin,
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: tokens.spacingMd),
                    Text(
                      l10n.text(
                        'Gym Owner accounts are created by your gym. Ask your owner if you need access.',
                      ),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
