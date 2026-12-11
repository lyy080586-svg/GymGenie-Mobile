import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/gg_card.dart';
import 'package:gym_genie/core/theme/app_theme.dart';

/// Calm, non-blocking skeleton placeholder box built on surface tokens.
class GgSkeletonBox extends StatelessWidget {
  const GgSkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.borderRadius,
  });

  final double? width;
  final double height;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: tokens.surfaceVariant,
        borderRadius: borderRadius ?? BorderRadius.circular(tokens.radiusSm),
      ),
    );
  }
}

/// Skeleton representation of a content card.
class GgSkeletonCard extends StatelessWidget {
  const GgSkeletonCard({
    super.key,
    this.lines = 2,
    this.showLeading = true,
  });

  final int lines;
  final bool showLeading;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GgCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showLeading) ...[
            GgSkeletonBox(
              width: 40,
              height: 40,
              borderRadius: BorderRadius.circular(tokens.radiusFull),
            ),
            SizedBox(width: tokens.spacingSmMd),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const GgSkeletonBox(width: 160, height: 14),
                for (var i = 0; i < lines; i++) ...[
                  SizedBox(height: tokens.spacingSm),
                  GgSkeletonBox(
                    width: i.isEven ? double.infinity : 120,
                    height: 12,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton list state with optional compact progress indicator.
class GgSkeletonList extends StatelessWidget {
  const GgSkeletonList({
    super.key,
    this.itemCount = 3,
    this.showSpinner = false,
    this.padding,
  });

  final int itemCount;
  final bool showSpinner;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: padding ?? EdgeInsetsDirectional.all(tokens.spacingMd),
      children: [
        if (showSpinner) ...[
          const Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
          SizedBox(height: tokens.spacingMd),
        ],
        for (var i = 0; i < itemCount; i++) ...[
          const GgSkeletonCard(),
          if (i < itemCount - 1) SizedBox(height: tokens.spacingSmMd),
        ],
      ],
    );
  }
}
