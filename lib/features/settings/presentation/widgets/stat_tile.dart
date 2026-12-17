import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Compact body-stat tile displayed inside [SettingsHero] (Height, Weight, Goal).
///
/// Shows a colored circular icon, muted label, and bold value when present, or
/// a subtle interactive "Add" affordance when missing.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.containerColor,
    required this.onContainerColor,
    required this.onTap,
    this.value,
    this.addButtonKey,
    super.key,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Color accentColor;
  final Color containerColor;
  final Color onContainerColor;
  final VoidCallback onTap;
  final Key? addButtonKey;

  bool get _isMissing => value == null || value!.trim().isEmpty;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final tileFill = isDark
        ? tokens.surface.withValues(alpha: 0.72)
        : tokens.surface.withValues(alpha: 0.92);

    return Semantics(
      button: true,
      label: _isMissing ? '$label: ${l10n.text('Add')}' : '$label: $value',
      child: Material(
        color: tileFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          side: BorderSide(
            color: _isMissing
                ? accentColor.withValues(alpha: isDark ? 0.35 : 0.25)
                : tokens.outline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: accentColor.withValues(alpha: 0.1),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 82),
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: tokens.spacingSm,
                vertical: tokens.spacingSmMd,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: containerColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      size: 16,
                      color: onContainerColor,
                    ),
                  ),
                  SizedBox(height: tokens.spacingXs + 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                    ),
                  ),
                  SizedBox(height: tokens.spacingXs),
                  if (_isMissing)
                    Row(
                      key: addButtonKey,
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          size: 14,
                          color: accentColor,
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            l10n.text('Add'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelMedium?.copyWith(
                              color: accentColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.onSurface,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
