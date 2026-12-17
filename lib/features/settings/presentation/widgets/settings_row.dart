import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/presentation/widgets/settings_section.dart';

/// Standard settings row (56–64 dp min height) with a tinted circular icon,
/// title + optional subtitle, optional interactive pill value, and an
/// RTL-mirrored trailing chevron.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    required this.icon,
    required this.title,
    required this.accent,
    this.subtitle,
    this.value,
    this.valueAsPill = false,
    this.showChevron = true,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final SettingsSectionAccent accent;
  final String? subtitle;
  final String? value;
  final bool valueAsPill;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final palette = SettingsSectionPalette.of(context, accent);
    final textTheme = Theme.of(context).textTheme;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final chevron =
        isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded;

    final Widget? valueWidget = value == null
        ? null
        : valueAsPill
            ? Container(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: tokens.spacingSmMd,
                  vertical: tokens.spacingXs + 1,
                ),
                decoration: BoxDecoration(
                  color: palette.pillBackground,
                  borderRadius: BorderRadius.circular(tokens.radiusFull),
                  border: Border.all(color: palette.pillBorder),
                ),
                child: Text(
                  value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: palette.onIconContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            : Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.onSurfaceMuted,
                  fontWeight: FontWeight.w500,
                ),
              );

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tokens.spacingMd,
          vertical: tokens.spacingSmMd,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: palette.iconContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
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
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: tokens.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (valueWidget != null) ...[
              SizedBox(width: tokens.spacingSm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: valueWidget,
              ),
            ],
            if (showChevron && onTap != null) ...[
              SizedBox(width: tokens.spacingXs),
              Icon(
                chevron,
                size: 20,
                textDirection: TextDirection.ltr,
                color: tokens.onSurfaceMuted,
              ),
            ],
          ],
        ),
      ),
    );

    final semanticLabel = value != null ? '$title, $value' : title;

    if (onTap == null) {
      return Semantics(
        label: semanticLabel,
        child: rowContent,
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        splashColor: palette.accent.withValues(alpha: 0.08),
        highlightColor: palette.accent.withValues(alpha: 0.04),
        child: rowContent,
      ),
    );
  }
}
