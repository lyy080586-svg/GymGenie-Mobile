import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/gg_card.dart';
import 'package:gym_genie/core/design_system/gg_status_chip.dart';
import 'package:gym_genie/core/theme/app_theme.dart';

/// Compact KPI tile designed for 2-column phone and 4-column tablet grids.
class GgStatTile extends StatelessWidget {
  const GgStatTile({
    required this.label,
    required this.value,
    required this.icon,
    super.key,
    this.tone = GgStatusTone.info,
    this.caption,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final GgStatusTone tone;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (Color badgeBg, Color badgeFg) = ggStatusColors(tokens, tone);

    return GgCard(
      onTap: onTap,
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
            child: Icon(icon, size: 20, color: badgeFg),
          ),
          SizedBox(height: tokens.spacingSmMd),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.headlineMedium?.copyWith(
              color: tokens.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: tokens.onSurfaceMuted,
            ),
          ),
          if (caption != null) ...[
            SizedBox(height: tokens.spacingXs),
            Text(
              caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(color: badgeFg),
            ),
          ],
        ],
      ),
    );
  }
}
