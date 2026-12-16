import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

/// Accessible list row with directional padding, 48dp+ touch height, and
/// RTL-aware navigation chevron.
class GgListRow extends StatelessWidget {
  const GgListRow({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showChevron = false,
    this.showDivider = false,
    this.padding,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final bool showDivider;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;

    final rowContent = ConstrainedBox(
      constraints: BoxConstraints(minHeight: tokens.tapTarget + tokens.spacingSm),
      child: Padding(
        padding: padding ??
            EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingXs,
              vertical: tokens.spacingSm,
            ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              SizedBox(width: tokens.spacingSmMd),
            ],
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
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    SizedBox(height: tokens.spacingXs / 2),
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
            if (trailing != null) ...[
              SizedBox(width: tokens.spacingSm),
              trailing!,
            ],
            if (showChevron) ...[
              SizedBox(width: tokens.spacingXs),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: tokens.onSurfaceMuted,
                textDirection: Directionality.of(context),
              ),
            ],
          ],
        ),
      ),
    );

    final interactive = onTap == null
        ? rowContent
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: rowContent,
          );

    if (!showDivider) return interactive;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        interactive,
        const Divider(),
      ],
    );
  }
}
