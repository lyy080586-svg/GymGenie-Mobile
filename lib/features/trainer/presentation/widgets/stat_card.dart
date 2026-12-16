/// GymGenie — Trainer Performance Metric Stat Card
library;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';

class StatCard extends StatelessWidget {
  const StatCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    this.tone = GgStatusTone.info,
    super.key,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final GgStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (badgeBg, badgeFg) = ggStatusColors(tokens, tone);

    return Semantics(
      label: '$title: $value. $subtitle',
      child: GgCard(
        padding: EdgeInsetsDirectional.all(tokens.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                  ),
                  child: Icon(icon, size: 18, color: badgeFg),
                ),
                SizedBox(width: tokens.spacingSm),
                Expanded(
                  child: Text(
                    title,
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.onSurfaceMuted,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            SizedBox(height: tokens.spacingSmMd),
            Text(
              value,
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: tone == GgStatusTone.success
                    ? tokens.success
                    : tone == GgStatusTone.warning
                        ? tokens.warning
                        : tokens.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: tokens.spacingXs),
            Text(
              subtitle,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
