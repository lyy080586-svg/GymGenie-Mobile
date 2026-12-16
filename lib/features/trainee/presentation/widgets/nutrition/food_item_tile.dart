import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_image_logger.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_stage.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/macro_chip.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/web_no_referrer_image.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Cached, memory-bounded food thumbnail with shimmer loading skeleton,
/// Google Drive / Web no-referrer support, and clean fork-and-knife placeholder.
class FoodThumbnail extends ConsumerStatefulWidget {
  const FoodThumbnail({
    required this.imageUrl,
    super.key,
    this.width = 56,
    this.height = 56,
    this.semanticLabel,
    this.isLarge = false,
    this.borderRadius,
  });

  final String? imageUrl;
  final double width;
  final double height;
  final String? semanticLabel;
  final bool isLarge;
  final BorderRadius? borderRadius;

  @override
  ConsumerState<FoodThumbnail> createState() => _FoodThumbnailState();
}

class _FoodThumbnailState extends ConsumerState<FoodThumbnail> {
  bool _useFallback = false;
  bool _failed = false;
  final Set<String> _loggedUrls = <String>{};

  @override
  void didUpdateWidget(covariant FoodThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _useFallback = false;
      _failed = false;
      _loggedUrls.clear();
    }
  }

  void _handleError({
    required String url,
    required ExerciseImageUrls resolved,
    required Object error,
    StackTrace? stackTrace,
  }) {
    final fallbackUrl = widget.isLarge
        ? resolved.detailFallbackUrl
        : resolved.thumbnailFallbackUrl;
    final canFallback = !_useFallback && fallbackUrl != null;

    if (_loggedUrls.add(url)) {
      logExerciseImageErrorInDebug(
        surface: widget.isLarge ? 'FoodDetailImage' : 'FoodThumbnail',
        url: url,
        error: error,
        stackTrace: stackTrace,
        willRetryFallback: canFallback,
      );
    }

    if (canFallback) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_useFallback) {
          setState(() => _useFallback = true);
        }
      });
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_failed) {
        setState(() => _failed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = widget.borderRadius ?? BorderRadius.circular(tokens.radiusMd);
    final resolved = ExerciseImageUrls.resolve(widget.imageUrl);
    final imageOverride = ref.watch(exerciseImageProviderOverrideProvider);

    Widget placeholder() => Container(
          key: ValueKey(
            widget.isLarge
                ? 'food-detail-image-placeholder'
                : 'food-thumbnail-placeholder',
          ),
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: tokens.successContainer.withValues(alpha: 0.55),
            borderRadius: radius,
            border: Border.all(color: tokens.outline),
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.restaurant_rounded,
            size: widget.isLarge ? 44 : (widget.width * 0.44).clamp(20, 32),
            color: tokens.onSuccessContainer,
          ),
        );

    Widget shimmerBox() => Shimmer.fromColors(
          baseColor: tokens.surfaceVariant,
          highlightColor: tokens.surface,
          child: Container(
            width: widget.width,
            height: widget.height,
            color: tokens.surfaceVariant,
          ),
        );

    if (resolved == null || _failed) {
      return Semantics(
        label: widget.semanticLabel,
        image: true,
        child: placeholder(),
      );
    }

    final primaryUrl =
        widget.isLarge ? resolved.detailPrimaryUrl : resolved.thumbnailUrl;
    final fallbackUrl = widget.isLarge
        ? resolved.detailFallbackUrl
        : resolved.thumbnailFallbackUrl;
    final url = _useFallback && fallbackUrl != null ? fallbackUrl : primaryUrl;

    final overriddenProvider =
        imageOverride?.call(url, isThumbnail: !widget.isLarge);
    final useWebHtmlImg =
        kIsWeb && kSupportsWebNoReferrerImage && overriddenProvider == null;

    final Widget imageWidget;
    if (useWebHtmlImg) {
      imageWidget = buildWebNoReferrerImage(
        key: ValueKey('food-web-image:$url'),
        url: url,
        fit: BoxFit.cover,
        semanticLabel: widget.semanticLabel ?? '',
        loadingPlaceholder: shimmerBox(),
        onLoaded: () {},
        onError: (error) => _handleError(
          url: url,
          resolved: resolved,
          error: error,
        ),
      );
    } else if (overriddenProvider != null) {
      final cacheWidth = widget.isLarge ? 720 : 168;
      final provider = ResizeImage(
        overriddenProvider,
        width: cacheWidth,
      );
      imageWidget = Image(
        key: ValueKey('food-image:$url'),
        image: provider,
        width: widget.width,
        height: widget.height,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) return child;
          return shimmerBox();
        },
        errorBuilder: (_, error, stackTrace) {
          _handleError(
            url: url,
            resolved: resolved,
            error: error,
            stackTrace: stackTrace,
          );
          return placeholder();
        },
      );
    } else {
      final cacheWidth = widget.isLarge ? 720 : (widget.width * 3).round().clamp(112, 240);
      imageWidget = CachedNetworkImage(
        key: ValueKey('food-cached-image:$url'),
        imageUrl: url,
        width: widget.width,
        height: widget.height,
        fit: BoxFit.cover,
        memCacheWidth: cacheWidth,
        placeholder: (_, __) => shimmerBox(),
        errorWidget: (_, __, error) {
          _handleError(
            url: url,
            resolved: resolved,
            error: error,
          );
          if (!_useFallback && fallbackUrl != null) {
            return shimmerBox();
          }
          return placeholder();
        },
      );
    }

    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: tokens.surfaceVariant,
            borderRadius: radius,
            border: Border.all(color: tokens.outline),
          ),
          child: imageWidget,
        ),
      ),
    );
  }
}

/// Interactive food item row showing a rounded leading image, food name,
/// planned quantity in grams, and calculated macros (`value * quantity / 100`).
class FoodItemTile extends StatelessWidget {
  const FoodItemTile({
    required this.item,
    super.key,
    this.onTap,
    this.showDivider = false,
  });

  final NutritionFoodItem item;
  final VoidCallback? onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final name =
        item.name.isNotEmpty ? item.name : l10n.text('Food unavailable');
    final quantityLabel = item.quantityGrams != null
        ? '${NutritionPlanCalculator.formatQuantity(item.quantityGrams!)} ${l10n.text('g')}'
        : null;
    final calc = item.calculated;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('nutrition-food-tile-${item.id.isNotEmpty ? item.id : item.foodId}'),
            onTap: onTap ?? () => FoodDetailBottomSheet.show(context, item),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 68),
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: tokens.spacingXs,
                  vertical: tokens.spacingSm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FoodThumbnail(
                      imageUrl: item.imageUrl,
                      width: 56,
                      height: 56,
                      semanticLabel: name,
                    ),
                    SizedBox(width: tokens.spacingSmMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: textTheme.titleSmall?.copyWith(
                                    color: tokens.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (quantityLabel != null) ...[
                                SizedBox(width: tokens.spacingXs),
                                GgStatusChip(
                                  label: quantityLabel,
                                  tone: GgStatusTone.neutral,
                                ),
                              ],
                            ],
                          ),
                          if (calc != null) ...[
                            SizedBox(height: tokens.spacingXs),
                            Wrap(
                              spacing: tokens.spacingXs,
                              runSpacing: tokens.spacingXs,
                              children: [
                                MacroChip(
                                  kind: MacroChipKind.calories,
                                  compact: true,
                                  label:
                                      '${NutritionPlanCalculator.formatMacro(calc.calories)} ${l10n.text('kcal')}',
                                ),
                                MacroChip(
                                  kind: MacroChipKind.protein,
                                  compact: true,
                                  label:
                                      '${l10n.text('Protein')}: ${NutritionPlanCalculator.formatMacro(calc.protein)}${l10n.text('g')}',
                                ),
                                MacroChip(
                                  kind: MacroChipKind.carbs,
                                  compact: true,
                                  label:
                                      '${l10n.text('Carbs')}: ${NutritionPlanCalculator.formatMacro(calc.carbs)}${l10n.text('g')}',
                                ),
                                if (calc.hasFat)
                                  MacroChip(
                                    kind: MacroChipKind.fat,
                                    compact: true,
                                    label:
                                        '${l10n.text('Fat')}: ${NutritionPlanCalculator.formatMacro(calc.fat!)}${l10n.text('g')}',
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (showDivider) Divider(height: 1, color: tokens.outline),
      ],
    );
  }
}

/// Detail bottom sheet shown when tapping a food item: large image, description,
/// calculated macros for the planned quantity, and per-100g reference values.
abstract final class FoodDetailBottomSheet {
  static Future<void> show(BuildContext context, NutritionFoodItem item) {
    final l10n = context.l10n;
    final name =
        item.name.isNotEmpty ? item.name : l10n.text('Food unavailable');
    final quantityText = item.quantityGrams != null
        ? '${NutritionPlanCalculator.formatQuantity(item.quantityGrams!)} ${l10n.text('g')}'
        : null;

    return GgBottomSheet.show<void>(
      context: context,
      title: name,
      subtitle: quantityText != null
          ? '${l10n.text('Planned quantity')}: $quantityText'
          : null,
      child: _FoodDetailBody(item: item, name: name),
    );
  }
}

class _FoodDetailBody extends StatelessWidget {
  const _FoodDetailBody({
    required this.item,
    required this.name,
  });

  final NutritionFoodItem item;
  final String name;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final calc = item.calculated;
    final per100g = item.per100g;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FoodThumbnail(
          imageUrl: item.imageUrl,
          width: double.infinity,
          height: 200,
          isLarge: true,
          semanticLabel: name,
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
        if (item.description != null) ...[
          SizedBox(height: tokens.spacingMd),
          Text(
            item.description!,
            style: textTheme.bodyMedium?.copyWith(
              color: tokens.onSurfaceMuted,
            ),
          ),
        ],
        if (calc != null && item.quantityGrams != null) ...[
          SizedBox(height: tokens.spacingMd),
          Text(
            l10n.text(
              'For {grams} g',
              values: {
                'grams':
                    NutritionPlanCalculator.formatQuantity(item.quantityGrams!),
              },
            ),
            style: textTheme.titleSmall?.copyWith(
              color: tokens.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: tokens.spacingSm),
          _MacroBreakdownGrid(macros: calc),
        ],
        if (per100g != null) ...[
          SizedBox(height: tokens.spacingMd),
          Text(
            l10n.text('Per 100g'),
            style: textTheme.titleSmall?.copyWith(
              color: tokens.onSurfaceMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: tokens.spacingSm),
          _MacroBreakdownGrid(macros: per100g),
        ],
      ],
    );
  }
}

class _MacroBreakdownGrid extends StatelessWidget {
  const _MacroBreakdownGrid({required this.macros});

  final NutritionMacros macros;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return Wrap(
      spacing: tokens.spacingSm,
      runSpacing: tokens.spacingSm,
      children: [
        MacroChip(
          kind: MacroChipKind.calories,
          icon: Icons.local_fire_department_rounded,
          label:
              '${NutritionPlanCalculator.formatMacro(macros.calories)} ${l10n.text('kcal')}',
        ),
        MacroChip(
          kind: MacroChipKind.protein,
          label:
              '${l10n.text('Protein')}: ${NutritionPlanCalculator.formatMacro(macros.protein)} ${l10n.text('g')}',
        ),
        MacroChip(
          kind: MacroChipKind.carbs,
          label:
              '${l10n.text('Carbs')}: ${NutritionPlanCalculator.formatMacro(macros.carbs)} ${l10n.text('g')}',
        ),
        if (macros.hasFat)
          MacroChip(
            kind: MacroChipKind.fat,
            label:
                '${l10n.text('Fat')}: ${NutritionPlanCalculator.formatMacro(macros.fat!)} ${l10n.text('g')}',
          ),
      ],
    );
  }
}
