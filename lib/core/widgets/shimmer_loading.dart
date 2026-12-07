/// GymGenie — Shimmer Loading Card
///
/// Placeholder shimmer animation shown while exercises are loading.
/// Provides a premium loading experience.
library;

import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

/// Displays a list of shimmer placeholder cards.
class ShimmerLoadingList extends StatelessWidget {
  const ShimmerLoadingList({super.key, this.itemCount = 6});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: context.tokens.surface,
      highlightColor: context.tokens.surfaceVariant,
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: itemCount,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
        itemBuilder: (_, __) => const _ShimmerCard(),
      ),
    );
  }
}

class _ShimmerCard extends StatelessWidget {
  const _ShimmerCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTheme.spacingMd),
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          color: context.tokens.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
      ),
    );
  }
}
