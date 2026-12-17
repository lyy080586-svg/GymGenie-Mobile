/// GymGenie — Trainer Before / After Progress Photo Comparison View
///
/// Renders Before and After photo cards stacked on phones (< 700px) and side by
/// side on tablets/wide screens (>= 700px), with shimmer loading, graceful error
/// fallback, Web-matching empty states, full-screen pinch-to-zoom + swipe viewer,
/// and an optional Before/After comparison slider when both photos are present.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class PhotoComparisonView extends StatelessWidget {
  const PhotoComparisonView({
    required this.photos,
    this.imageBuilder,
    super.key,
  });

  final TrainerProgressPhotoPair photos;

  /// Optional test hook for rendering deterministic images without network.
  final Widget Function(BuildContext context, TrainerProgressPhotoItem item)?
      imageBuilder;

  String? _formatDate(DateTime? dt, String locale) {
    if (dt == null) return null;
    return DateFormat.yMMMd(locale).format(dt.toLocal());
  }

  void _openFullScreen(BuildContext context, int initialIndex) {
    final items = <TrainerProgressPhotoItem>[
      if (photos.before != null && photos.before!.signedUrl != null)
        photos.before!,
      if (photos.after != null && photos.after!.signedUrl != null)
        photos.after!,
    ];
    if (items.isEmpty) return;
    final clampedIndex = initialIndex.clamp(0, items.length - 1);
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullScreenPhotoViewer(
          items: items,
          initialIndex: clampedIndex,
          imageBuilder: imageBuilder,
        ),
      ),
    );
  }

  void _openSliderComparison(BuildContext context) {
    if (!photos.hasBoth ||
        photos.before?.signedUrl == null ||
        photos.after?.signedUrl == null) {
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _BeforeAfterSliderViewer(
          before: photos.before!,
          after: photos.after!,
          imageBuilder: imageBuilder,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final locale = Localizations.localeOf(context).toLanguageTag();

    final beforeDate = _formatDate(photos.before?.takenAt, locale);
    final afterDate = _formatDate(photos.after?.takenAt, locale);

    final canCompareSlider = photos.hasBoth &&
        photos.before?.signedUrl != null &&
        photos.after?.signedUrl != null;

    final beforeCard = _PhotoSlotCard(
      key: const ValueKey('trainer-progress-photo-before'),
      slotLabel: l10n.text('Before'),
      dotColor: tokens.primary,
      dateText: beforeDate,
      item: photos.before,
      emptyTitle: l10n.text('No Before photo yet'),
      emptyDescription: l10n.text(
        'The trainee can upload their progress photos through the GymGenie Mobile app.',
      ),
      imageBuilder: imageBuilder,
      onTapImage: photos.before?.signedUrl == null
          ? null
          : () => _openFullScreen(context, 0),
    );

    final afterCard = _PhotoSlotCard(
      key: const ValueKey('trainer-progress-photo-after'),
      slotLabel: l10n.text('After'),
      dotColor: tokens.success,
      dateText: afterDate,
      item: photos.after,
      emptyTitle: l10n.text('No After photo yet'),
      emptyDescription: l10n.text(
        'The trainee can upload their next progress photo through the GymGenie Mobile app.',
      ),
      imageBuilder: imageBuilder,
      onTapImage: photos.after?.signedUrl == null
          ? null
          : () => _openFullScreen(
                context,
                photos.before?.signedUrl != null ? 1 : 0,
              ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canCompareSlider) ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton.icon(
              key: const ValueKey('trainer-photo-slider-button'),
              onPressed: () => _openSliderComparison(context),
              icon: const Icon(Icons.compare_rounded, size: 18),
              label: Text(l10n.text('Compare side-by-side slider')),
            ),
          ),
          SizedBox(height: tokens.spacingSmMd),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 700;
            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: beforeCard),
                  SizedBox(width: tokens.spacingMd),
                  Expanded(child: afterCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                beforeCard,
                SizedBox(height: tokens.spacingMd),
                afterCard,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PhotoSlotCard extends StatelessWidget {
  const _PhotoSlotCard({
    required this.slotLabel,
    required this.dotColor,
    required this.dateText,
    required this.item,
    required this.emptyTitle,
    required this.emptyDescription,
    this.imageBuilder,
    this.onTapImage,
    super.key,
  });

  final String slotLabel;
  final Color dotColor;
  final String? dateText;
  final TrainerProgressPhotoItem? item;
  final String emptyTitle;
  final String emptyDescription;
  final Widget Function(BuildContext context, TrainerProgressPhotoItem item)?
      imageBuilder;
  final VoidCallback? onTapImage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final hasPhoto = item != null && (item!.signedUrl?.isNotEmpty ?? false);

    return GgCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingMd,
              vertical: tokens.spacingSmMd,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceVariant.withValues(alpha: 0.55),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(tokens.radiusMd),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                SizedBox(width: tokens.spacingSm),
                Expanded(
                  child: Text(
                    slotLabel,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                if (dateText != null)
                  Text(
                    dateText!,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: tokens.onSurfaceMuted,
                        ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: hasPhoto
                ? Semantics(
                    button: true,
                    image: true,
                    label: '$slotLabel ${dateText ?? ''}. ${l10n.text('Tap to enlarge')}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(tokens.radiusMd),
                      onTap: onTapImage,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                        child: AspectRatio(
                          aspectRatio: 3 / 4,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _SignedPhotoImage(
                                item: item!,
                                fit: BoxFit.cover,
                                imageBuilder: imageBuilder,
                              ),
                              PositionedDirectional(
                                bottom: tokens.spacingSm,
                                end: tokens.spacingSm,
                                child: Container(
                                  padding: EdgeInsetsDirectional.symmetric(
                                    horizontal: tokens.spacingSmMd,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.scrim.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusFull,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.zoom_in_rounded,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: tokens.spacingXs),
                                      Text(
                                        l10n.text('Enlarge'),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : SizedBox(
                    height: 240,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: tokens.surfaceVariant,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: 28,
                              color: tokens.onSurfaceMuted,
                            ),
                          ),
                          SizedBox(height: tokens.spacingSmMd),
                          Text(
                            emptyTitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: tokens.onSurface,
                                ),
                          ),
                          SizedBox(height: tokens.spacingXs),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              emptyDescription,
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: tokens.onSurfaceMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SignedPhotoImage extends ConsumerWidget {
  const _SignedPhotoImage({
    required this.item,
    required this.fit,
    this.imageBuilder,
  });

  final TrainerProgressPhotoItem item;
  final BoxFit fit;
  final Widget Function(BuildContext context, TrainerProgressPhotoItem item)?
      imageBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (imageBuilder != null) {
      return imageBuilder!(context, item);
    }
    final tokens = context.tokens;
    final l10n = context.l10n;
    final url = item.signedUrl;
    if (url == null || url.isEmpty) {
      return _PhotoLoadFallback(message: l10n.text('Photo unavailable'));
    }

    final viewerId = watchSessionUserIdFromWidget(ref) ?? 'anonymous';
    final cacheManager = ref.watch(progressPhotosCacheManagerProvider);

    return CachedNetworkImage(
      imageUrl: url,
      cacheKey: trainerProgressPhotoCacheKey(
        viewerId: viewerId,
        photoId: item.id,
        storagePath: item.storagePath,
      ),
      cacheManager: cacheManager,
      fit: fit,
      memCacheWidth: 1080,
      placeholder: (_, __) => Shimmer.fromColors(
        baseColor: tokens.surfaceVariant,
        highlightColor: tokens.surface,
        child: Container(color: tokens.surfaceVariant),
      ),
      errorWidget: (_, __, ___) =>
          _PhotoLoadFallback(message: l10n.text('Photo unavailable')),
    );
  }
}

class _PhotoLoadFallback extends StatelessWidget {
  const _PhotoLoadFallback({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      color: tokens.surfaceVariant,
      alignment: Alignment.center,
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.broken_image_outlined,
            size: 32,
            color: tokens.onSurfaceMuted,
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenPhotoViewer extends StatefulWidget {
  const _FullScreenPhotoViewer({
    required this.items,
    required this.initialIndex,
    this.imageBuilder,
  });

  final List<TrainerProgressPhotoItem> items;
  final int initialIndex;
  final Widget Function(BuildContext context, TrainerProgressPhotoItem item)?
      imageBuilder;

  @override
  State<_FullScreenPhotoViewer> createState() => _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState extends State<_FullScreenPhotoViewer> {
  late final PageController _pageController =
      PageController(initialPage: widget.initialIndex);
  late int _currentIndex = widget.initialIndex;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final current = widget.items[_currentIndex];
    final slotTitle = l10n.text(current.slot == 'after' ? 'After' : 'Before');
    final dateText = current.takenAt != null
        ? DateFormat.yMMMd(locale).format(current.takenAt!.toLocal())
        : null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(slotTitle, style: const TextStyle(color: Colors.white)),
            if (dateText != null)
              Text(
                dateText,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
          ],
        ),
        actions: [
          if (widget.items.length > 1)
            Center(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Text(
                  '${_currentIndex + 1} / ${widget.items.length}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.items.length,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        itemBuilder: (context, index) {
          final item = widget.items[index];
          return InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: Center(
              child: _SignedPhotoImage(
                item: item,
                fit: BoxFit.contain,
                imageBuilder: widget.imageBuilder,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BeforeAfterSliderViewer extends StatefulWidget {
  const _BeforeAfterSliderViewer({
    required this.before,
    required this.after,
    this.imageBuilder,
  });

  final TrainerProgressPhotoItem before;
  final TrainerProgressPhotoItem after;
  final Widget Function(BuildContext context, TrainerProgressPhotoItem item)?
      imageBuilder;

  @override
  State<_BeforeAfterSliderViewer> createState() =>
      _BeforeAfterSliderViewerState();
}

class _BeforeAfterSliderViewerState extends State<_BeforeAfterSliderViewer> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          l10n.text('Compare Before & After'),
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    onHorizontalDragUpdate: (details) {
                      if (width <= 0) return;
                      setState(() {
                        _split =
                            (details.localPosition.dx / width).clamp(0.05, 0.95);
                      });
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _SignedPhotoImage(
                          item: widget.after,
                          fit: BoxFit.contain,
                          imageBuilder: widget.imageBuilder,
                        ),
                        ClipRect(
                          clipper: _HorizontalSplitClipper(_split),
                          child: _SignedPhotoImage(
                            item: widget.before,
                            fit: BoxFit.contain,
                            imageBuilder: widget.imageBuilder,
                          ),
                        ),
                        Positioned(
                          left: width * _split - 1.5,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            width: 3,
                            color: Colors.white,
                          ),
                        ),
                        Positioned(
                          top: 16,
                          left: 16,
                          child: _OverlayPill(
                            label: l10n.text('Before'),
                            color: tokens.primary,
                          ),
                        ),
                        Positioned(
                          top: 16,
                          right: 16,
                          child: _OverlayPill(
                            label: l10n.text('After'),
                            color: tokens.success,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              child: Slider(
                value: _split,
                min: 0.05,
                max: 0.95,
                onChanged: (v) => setState(() => _split = v),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HorizontalSplitClipper extends CustomClipper<Rect> {
  const _HorizontalSplitClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_HorizontalSplitClipper oldClipper) =>
      oldClipper.fraction != fraction;
}

class _OverlayPill extends StatelessWidget {
  const _OverlayPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.68),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
