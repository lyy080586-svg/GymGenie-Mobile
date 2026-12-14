/// GymGenie — Splash Page
///
/// Entry screen shown briefly while resolving the initial authentication state.
/// Never enforces an artificial branding timer; navigates as soon as auth state
/// settles.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveRoute(ref.read(authNotifierProvider));
    });
  }

  void _resolveRoute(AppAuthState authState) {
    if (!mounted || _hasNavigated) return;
    if (authState.status == AuthStatus.loading) return;
    _hasNavigated = true;

    if (authState.status == AuthStatus.authenticated) {
      if (authState.mustChangePassword) {
        context.navReplace(
          '${AppRoutes.resetPassword}?mandatory=true',
          extra: const {'isMandatory': true},
        );
        return;
      }
      if (authState.isPasswordRecovery) {
        context.navReplace(AppRoutes.resetPassword);
        return;
      }
      context.navReplace(AppRoutes.home);
      return;
    }

    context.navReplace(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;

    ref.listen<AppAuthState>(authNotifierProvider, (_, next) {
      _resolveRoute(next);
    });

    return GgScaffold(
      showAppBar: false,
      maxContentWidth: 420,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: tokens.primary,
                borderRadius: BorderRadius.circular(tokens.radiusLg),
              ),
              child: Icon(
                Icons.fitness_center_rounded,
                size: 36,
                color: tokens.onPrimary,
              ),
            ),
            SizedBox(height: tokens.spacingMd),
            Text(
              'GymGenie',
              style: textTheme.headlineMedium?.copyWith(
                color: tokens.onSurface,
              ),
            ),
            SizedBox(height: tokens.spacingXs),
            Text(
              context.l10n.text('Your Personal Workout Library'),
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
            ),
            SizedBox(height: tokens.spacingLg),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: tokens.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
