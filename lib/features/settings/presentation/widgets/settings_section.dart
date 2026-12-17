import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

/// Semantic visual identity for each Settings section, resolved purely from
/// the active [GymGenieTokens] and [ColorScheme] (zero hardcoded hex values).
enum SettingsSectionAccent {
  /// Primary brand blue for Account & Profile actions.
  account,

  /// Theme-derived violet/tertiary tint for Preferences (Language & Theme).
  preferences,

  /// Green/success tint for Support & About.
  support,
}

@immutable
class SettingsSectionPalette {
  const SettingsSectionPalette({
    required this.accent,
    required this.iconContainer,
    required this.onIconContainer,
    required this.pillBackground,
    required this.pillBorder,
  });

  final Color accent;
  final Color iconContainer;
  final Color onIconContainer;
  final Color pillBackground;
  final Color pillBorder;

  /// Resolves high-contrast, theme-derived colors for [kind] in both light and
  /// dark themes.
  static SettingsSectionPalette of(
    BuildContext context,
    SettingsSectionAccent kind,
  ) {
    final tokens = context.tokens;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    switch (kind) {
      case SettingsSectionAccent.account:
        return SettingsSectionPalette(
          accent: scheme.primary,
          iconContainer: tokens.primaryContainer,
          onIconContainer: tokens.onPrimaryContainer,
          pillBackground: tokens.primaryContainer,
          pillBorder: scheme.primary.withValues(alpha: isDark ? 0.45 : 0.25),
        );

      case SettingsSectionAccent.preferences:
        // Derive a harmonious purple/violet tint directly from ColorScheme.primary
        // so light & dark themes adapt automatically with zero hardcoded hex.
        final baseHsl = HSLColor.fromColor(scheme.primary);
        final accent = baseHsl
            .withHue(265)
            .withSaturation((baseHsl.saturation * 0.85).clamp(0.45, 0.78))
            .withLightness(isDark ? 0.74 : 0.48)
            .toColor();
        final container = Color.alphaBlend(
          accent.withValues(alpha: isDark ? 0.22 : 0.12),
          tokens.surface,
        );
        final onContainer = baseHsl
            .withHue(265)
            .withSaturation((baseHsl.saturation * 0.85).clamp(0.45, 0.78))
            .withLightness(isDark ? 0.86 : 0.34)
            .toColor();
        return SettingsSectionPalette(
          accent: accent,
          iconContainer: container,
          onIconContainer: onContainer,
          pillBackground: container,
          pillBorder: accent.withValues(alpha: isDark ? 0.42 : 0.26),
        );

      case SettingsSectionAccent.support:
        return SettingsSectionPalette(
          accent: tokens.success,
          iconContainer: tokens.successContainer,
          onIconContainer: tokens.onSuccessContainer,
          pillBackground: tokens.successContainer,
          pillBorder: tokens.success.withValues(alpha: isDark ? 0.45 : 0.25),
        );
    }
  }
}

/// Section wrapper with an accented section title and a rounded surface card
/// separating rows with inset dividers.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    required this.title,
    required this.accent,
    required this.children,
    super.key,
  });

  final String title;
  final SettingsSectionAccent accent;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final palette = SettingsSectionPalette.of(context, accent);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: tokens.spacingXs,
            bottom: tokens.spacingSm,
          ),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: palette.accent,
                  borderRadius: BorderRadius.circular(tokens.radiusFull),
                ),
              ),
              SizedBox(width: tokens.spacingSm),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: tokens.onSurface,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            boxShadow: tokens.softShadow,
          ),
          child: Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              side: BorderSide(color: tokens.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: tokens.spacingMd + 40 + tokens.spacingMd,
                      color: tokens.outline,
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
