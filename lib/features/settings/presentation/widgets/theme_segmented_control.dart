import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/presentation/widgets/settings_section.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Inline three-way theme selector (Light / Dark / System) inside the
/// Preferences section that updates [ThemeMode] immediately.
class ThemeSegmentedControl extends StatelessWidget {
  const ThemeSegmentedControl({
    required this.selectedMode,
    required this.onChanged,
    super.key,
  });

  final ThemeMode selectedMode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final palette = SettingsSectionPalette.of(
      context,
      SettingsSectionAccent.preferences,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final options = <({
      ThemeMode mode,
      IconData icon,
      String label,
      Key key,
    })>[
      (
        mode: ThemeMode.light,
        icon: Icons.light_mode_outlined,
        label: l10n.text('Light'),
        key: const ValueKey('theme-segment-light'),
      ),
      (
        mode: ThemeMode.dark,
        icon: Icons.dark_mode_outlined,
        label: l10n.text('Dark'),
        key: const ValueKey('theme-segment-dark'),
      ),
      (
        mode: ThemeMode.system,
        icon: Icons.brightness_auto_outlined,
        label: l10n.text('System'),
        key: const ValueKey('theme-segment-system'),
      ),
    ];

    return Padding(
      key: const ValueKey('settings-theme-segmented-control'),
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.iconContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  switch (selectedMode) {
                    ThemeMode.light => Icons.light_mode_outlined,
                    ThemeMode.dark => Icons.dark_mode_outlined,
                    ThemeMode.system => Icons.brightness_auto_outlined,
                  },
                  size: 20,
                  color: palette.onIconContainer,
                ),
              ),
              SizedBox(width: tokens.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.text('Theme'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.text('App appearance'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(color: tokens.outline),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale =
                    MediaQuery.textScalerOf(context).scale(14) / 14;
                final stackIconAndLabel =
                    constraints.maxWidth < 340 || textScale > 1.25;

                return Row(
                  children: [
                    for (final option in options)
                      Expanded(
                        child: _SegmentItem(
                          key: option.key,
                          icon: option.icon,
                          label: option.label,
                          selected: option.mode == selectedMode,
                          accentColor: palette.accent,
                          activeFill: isDark
                              ? palette.iconContainer
                              : tokens.surface,
                          activeForeground: palette.onIconContainer,
                          mutedForeground: tokens.onSurfaceMuted,
                          reduceMotion: reduceMotion,
                          stackIconAndLabel: stackIconAndLabel,
                          onTap: () => onChanged(option.mode),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentItem extends StatelessWidget {
  const _SegmentItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.activeFill,
    required this.activeForeground,
    required this.mutedForeground,
    required this.reduceMotion,
    required this.stackIconAndLabel,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accentColor;
  final Color activeFill;
  final Color activeForeground;
  final Color mutedForeground;
  final bool reduceMotion;
  final bool stackIconAndLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final fg = selected ? activeForeground : mutedForeground;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(tokens.radiusSm + 2),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: accentColor.withValues(alpha: 0.12),
          child: AnimatedContainer(
            duration: reduceMotion ? Duration.zero : tokens.animationFast,
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingXs + 2,
              vertical: tokens.spacingSm,
            ),
            decoration: BoxDecoration(
              color: selected ? activeFill : Colors.transparent,
              borderRadius: BorderRadius.circular(tokens.radiusSm + 2),
              border: selected
                  ? Border.all(color: accentColor.withValues(alpha: 0.38))
                  : Border.all(color: Colors.transparent),
              boxShadow: selected ? tokens.softShadow : const [],
            ),
            child: stackIconAndLabel
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 17, color: fg),
                      const SizedBox(height: 3),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: textTheme.labelSmall?.copyWith(
                          color: fg,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 16, color: fg),
                      SizedBox(width: tokens.spacingXs),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelMedium?.copyWith(
                            color: fg,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
