import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

final RegExp _authEmailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Returns true when [value] looks like a syntactically valid email address.
bool isValidAuthEmail(String value) => _authEmailRegex.hasMatch(value.trim());

/// Clean, low-overhead brand header shared across authentication screens.
class AuthHeader extends StatelessWidget {
  const AuthHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    super.key,
    this.tone = GgStatusTone.info,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final GgStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (Color bg, Color fg) = switch (tone) {
      GgStatusTone.info => (tokens.primary, tokens.onPrimary),
      _ => ggStatusColors(tokens, tone),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.radiusLg),
          ),
          child: Icon(icon, size: 32, color: fg),
        ),
        SizedBox(height: tokens.spacingMd),
        Text(
          title,
          textAlign: TextAlign.center,
          style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
        ),
        SizedBox(height: tokens.spacingXs),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(color: tokens.onSurfaceMuted),
        ),
      ],
    );
  }
}

/// Accessible inline banner for authentication errors, offline warnings,
/// or mandatory notices. Uses semantic container/on-container pairs.
class AuthInlineBanner extends StatelessWidget {
  const AuthInlineBanner({
    required this.message,
    required this.tone,
    required this.icon,
    super.key,
  });

  factory AuthInlineBanner.fromError(
    BuildContext context,
    String rawError, {
    Key? key,
  }) {
    final l10n = context.l10n;
    final offline = isLikelyOfflineError(rawError);
    return AuthInlineBanner(
      key: key,
      message: offline
          ? l10n.text('Check your internet connection and try again.')
          : l10n.error(rawError),
      tone: offline ? GgStatusTone.warning : GgStatusTone.danger,
      icon: offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
    );
  }

  final String message;
  final GgStatusTone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (Color bg, Color fg) = ggStatusColors(tokens, tone);
    final borderColor = switch (tone) {
      GgStatusTone.danger => tokens.error.withValues(alpha: 0.35),
      GgStatusTone.warning => tokens.warning.withValues(alpha: 0.35),
      GgStatusTone.success => tokens.success.withValues(alpha: 0.35),
      GgStatusTone.info => tokens.info.withValues(alpha: 0.35),
      GgStatusTone.energy => tokens.energy.withValues(alpha: 0.35),
      GgStatusTone.neutral => tokens.outline,
    };

    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: fg, size: 20),
            SizedBox(width: tokens.spacingSm),
            Expanded(
              child: Text(
                message,
                style: textTheme.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
