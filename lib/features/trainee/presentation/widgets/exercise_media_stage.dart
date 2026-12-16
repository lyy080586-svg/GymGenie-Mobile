import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/exercise_media_url.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_image_logger.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/web_no_referrer_image.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Optional test/golden override returning an [ImageProvider] for a resolved
/// URL without making network requests. Return `null` to use default behavior.
typedef ExerciseImageProviderOverride = ImageProvider? Function(
  String url, {
  required bool isThumbnail,
});

final exerciseImageProviderOverrideProvider =
    Provider<ExerciseImageProviderOverride?>((ref) => null);

/// Full-resolution exercise image/GIF stage with automatic Google Drive
/// primary (`lh3.googleusercontent.com/d/<id>`) to fallback (`thumbnail?sz=w1200`)
/// recovery and an accessible placeholder when media is absent or fails.
///
/// Intentionally avoids [ResizeImage] so animated GIF frames continue to play.
class ExerciseMediaStage extends ConsumerStatefulWidget {
  const ExerciseMediaStage({
    required this.imageUrl,
    required this.semanticLabel,
    super.key,
    this.height = 240,
  });

  final String? imageUrl;
  final String semanticLabel;
  final double height;

  @override
  ConsumerState<ExerciseMediaStage> createState() => _ExerciseMediaStageState();
}

class _ExerciseMediaStageState extends ConsumerState<ExerciseMediaStage> {
  bool _useFallbackImage = false;
  bool _imageFailed = false;
  final Set<String> _loggedErrorUrls = <String>{};

  @override
  void didUpdateWidget(covariant ExerciseMediaStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _useFallbackImage = false;
      _imageFailed = false;
      _loggedErrorUrls.clear();
    }
  }

  void _handleImageError({
    required String activeUrl,
    required ExerciseImageUrls imageUrls,
    required Object error,
    StackTrace? stackTrace,
  }) {
    final canFallback =
        !_useFallbackImage && imageUrls.detailFallbackUrl != null;
    if (_loggedErrorUrls.add(activeUrl)) {
      logExerciseImageErrorInDebug(
        surface: 'ExerciseMediaStage',
        url: activeUrl,
        error: error,
        stackTrace: stackTrace,
        willRetryFallback: canFallback,
      );
    }
    if (canFallback) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_useFallbackImage) {
          setState(() => _useFallbackImage = true);
        }
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_imageFailed) {
        setState(() => _imageFailed = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final imageUrls = ExerciseImageUrls.resolve(widget.imageUrl);
    final imageOverride = ref.watch(exerciseImageProviderOverrideProvider);

    Widget missingStage() => Container(
          key: const ValueKey('exercise-detail-image-placeholder'),
          height: widget.height.clamp(104, 180).toDouble(),
          decoration: BoxDecoration(
            color: tokens.surfaceVariant,
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            border: Border.all(color: tokens.outline),
          ),
          alignment: Alignment.center,
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.fitness_center_rounded,
                size: 36,
                color: tokens.onSurfaceMuted,
              ),
              SizedBox(height: tokens.spacingSm),
              Text(
                l10n.text('No exercise image available'),
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
              ),
            ],
          ),
        );

    if (imageUrls == null || _imageFailed) {
      return missingStage();
    }

    final activeUrl = _useFallbackImage && imageUrls.detailFallbackUrl != null
        ? imageUrls.detailFallbackUrl!
        : imageUrls.detailPrimaryUrl;

    final loadingIndicator = Center(
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: tokens.primary,
      ),
    );

    final useWebHtmlImg =
        kIsWeb && kSupportsWebNoReferrerImage && imageOverride == null;

    final Widget mediaWidget;
    if (useWebHtmlImg) {
      mediaWidget = buildWebNoReferrerImage(
        key: ValueKey('exercise-detail-web-image:$activeUrl'),
        url: activeUrl,
        fit: BoxFit.contain,
        semanticLabel: widget.semanticLabel,
        loadingPlaceholder: loadingIndicator,
        onLoaded: () {},
        onError: (error) => _handleImageError(
          activeUrl: activeUrl,
          imageUrls: imageUrls,
          error: error,
        ),
      );
    } else {
      final provider = imageOverride?.call(activeUrl, isThumbnail: false) ??
          NetworkImage(activeUrl);

      mediaWidget = Image(
        key: ValueKey('exercise-detail-image:$activeUrl'),
        image: provider,
        fit: BoxFit.contain,
        semanticLabel: widget.semanticLabel,
        gaplessPlayback: true,
        errorBuilder: (_, error, stackTrace) {
          _handleImageError(
            activeUrl: activeUrl,
            imageUrls: imageUrls,
            error: error,
            stackTrace: stackTrace,
          );
          if (!_useFallbackImage && imageUrls.detailFallbackUrl != null) {
            return loadingIndicator;
          }
          return missingStage();
        },
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusLg),
      child: Container(
        height: widget.height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: tokens.surfaceVariant,
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          border: Border.all(color: tokens.outline),
        ),
        child: mediaWidget,
      ),
    );
  }
}
