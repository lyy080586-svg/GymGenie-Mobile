import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_progress_photos_repository.dart';
import 'package:gym_genie/features/trainee/domain/progress_photo_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/trainee_progress_photos_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Trainee Progress Photos screen (`/trainee/progress`) implementing the
/// rolling 2-photo Before / After comparison, camera/gallery picker with
/// client-side compression, replacement confirmation, upload progress, and
/// retryable error states.
class TraineeProgressPage extends ConsumerStatefulWidget {
  const TraineeProgressPage({super.key, this.nowOverride});

  final DateTime? nowOverride;

  @override
  ConsumerState<TraineeProgressPage> createState() =>
      _TraineeProgressPageState();
}

class _TraineeProgressPageState extends ConsumerState<TraineeProgressPage> {
  String? _validationErrorKey;

  Future<void> _onUploadPressed() async {
    final l10n = context.l10n;
    setState(() => _validationErrorKey = null);

    final source = await GgBottomSheet.show<ImageSource>(
      context: context,
      title: l10n.text('Choose photo source'),
      subtitle: l10n.text('Photos are resized automatically to save space.'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GgListRow(
            key: const ValueKey('progress-source-camera'),
            leading: const _SourceIcon(icon: Icons.photo_camera_outlined),
            title: l10n.text('Take a photo'),
            subtitle: l10n.text('Use your camera'),
            onTap: () => Navigator.of(context).pop(ImageSource.camera),
            showDivider: true,
          ),
          GgListRow(
            key: const ValueKey('progress-source-gallery'),
            leading: const _SourceIcon(icon: Icons.photo_library_outlined),
            title: l10n.text('Choose from gallery'),
            subtitle: l10n.text('Select an existing photo'),
            onTap: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
        ],
      ),
    );

    if (source == null || !mounted) return;

    PickedProgressImage? picked;
    try {
      picked = await ref.read(progressPhotoPickerProvider).pick(source);
    } on ProgressPhotoValidationException catch (validationError) {
      if (!mounted) return;
      setState(() => _validationErrorKey = validationError.messageKey);
      return;
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _validationErrorKey = 'Could not read the selected image.',
      );
      return;
    }

    if (picked == null || !mounted) return;

    final currentState = ref.read(traineeProgressPhotosControllerProvider);
    if (currentState.snapshot.willReplaceOldest) {
      final confirmed = await GgConfirmDialog.show(
        context: context,
        icon: Icons.swap_horiz_rounded,
        title: l10n.text('Replace oldest photo?'),
        message: l10n.text('This will replace your oldest photo'),
        confirmLabel: l10n.text('Replace & upload'),
        cancelLabel: l10n.text('Cancel'),
      );
      if (!confirmed || !mounted) return;
    }

    await ref
        .read(traineeProgressPhotosControllerProvider.notifier)
        .uploadPickedImage(picked);
  }

  void _openEnlargedPhoto(TraineeProgressPhoto photo) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final locale = Localizations.localeOf(context).languageCode;
    final dateText = DateFormat.yMMMd(locale).format(photo.takenAt.toLocal());
    final slotLabel = photo.slot == ProgressPhotoSlot.before
        ? l10n.text('Before')
        : l10n.text('After');
    final imageOverride = ref.read(progressPhotoImageProviderOverrideProvider);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: EdgeInsets.all(tokens.spacingMd),
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  tokens.spacingMd,
                  tokens.spacingSm,
                  tokens.spacingXs,
                  tokens.spacingSm,
                ),
                child: Row(
                  children: [
                    GgStatusChip(
                      label: slotLabel,
                      tone: photo.slot == ProgressPhotoSlot.before
                          ? GgStatusTone.info
                          : GgStatusTone.success,
                    ),
                    SizedBox(width: tokens.spacingSm),
                    Expanded(
                      child: Text(
                        dateText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(dialogContext)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: tokens.onSurfaceMuted),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.text('Close'),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: Padding(
                  padding: EdgeInsets.all(tokens.spacingMd),
                  child: InteractiveViewer(
                    minScale: 1,
                    maxScale: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(tokens.radiusMd),
                      child: _ProgressPhotoImage(
                        photo: photo,
                        imageOverride: imageOverride,
                        fit: BoxFit.contain,
                        memCacheWidth: 1280,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(traineeProgressPhotosControllerProvider);
    final imageOverride = ref.watch(progressPhotoImageProviderOverrideProvider);
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final now = widget.nowOverride ?? DateTime.now();

    if (state.isLoading && state.snapshot.isEmpty && state.loadError == null) {
      return const GgSkeletonList(showSpinner: false, itemCount: 3);
    }

    if (state.loadError != null && state.snapshot.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: isLikelyOfflineError(state.loadError!)
                ? GgOfflineState(
                    title: l10n.text('Progress photos could not be loaded.'),
                    actionLabel: l10n.text('Retry'),
                    onRetry: () => ref
                        .read(traineeProgressPhotosControllerProvider.notifier)
                        .load(),
                  )
                : GgErrorState(
                    title: l10n.text('Progress photos could not be loaded.'),
                    message: l10n.error(state.loadError!),
                    actionLabel: l10n.text('Retry'),
                    onRetry: () => ref
                        .read(traineeProgressPhotosControllerProvider.notifier)
                        .load(),
                  ),
          ),
        ),
      );
    }

    final hasPhotoThisMonth = state.snapshot.hasPhotoForMonth(now);

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(traineeProgressPhotosControllerProvider.notifier).load(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          tokens.spacingMd,
          0,
          tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: GgConstrainedContent(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Privacy & rolling 2-photo notice
              GgCard(
                padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tokens.primaryContainer,
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                      ),
                      child: Icon(
                        Icons.verified_user_outlined,
                        size: 20,
                        color: tokens.onPrimaryContainer,
                      ),
                    ),
                    SizedBox(width: tokens.spacingSmMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.text('Private progress photos'),
                            style: textTheme.titleSmall?.copyWith(
                              color: tokens.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: tokens.spacingXs / 2),
                          Text(
                            l10n.text(
                              'Only you and your assigned trainer can view these photos. Up to 2 photos (Before and After) are kept to save space.',
                            ),
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.onSurfaceMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: tokens.spacingMd),

              // Upload progress bar
              if (state.isUploading) ...[
                GgCard(
                  key: const ValueKey('progress-uploading-banner'),
                  padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.text('Uploading photo...'),
                        style: textTheme.labelLarge?.copyWith(
                          color: tokens.onSurface,
                        ),
                      ),
                      SizedBox(height: tokens.spacingSm),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(tokens.radiusFull),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          backgroundColor: tokens.surfaceVariant,
                          color: tokens.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spacingMd),
              ],

              // Success banner
              if (state.uploadSucceeded) ...[
                _FeedbackBanner(
                  key: const ValueKey('progress-upload-success-banner'),
                  icon: Icons.check_circle_outline_rounded,
                  background: tokens.successContainer,
                  foreground: tokens.onSuccessContainer,
                  border: tokens.success.withValues(alpha: 0.35),
                  message: l10n.text('Progress photo uploaded successfully.'),
                  onDismiss: () => ref
                      .read(traineeProgressPhotosControllerProvider.notifier)
                      .dismissFeedback(),
                ),
                SizedBox(height: tokens.spacingMd),
              ],

              // Validation error banner
              if (_validationErrorKey != null) ...[
                _FeedbackBanner(
                  key: const ValueKey('progress-validation-error-banner'),
                  icon: Icons.error_outline_rounded,
                  background: tokens.errorContainer,
                  foreground: tokens.onErrorContainer,
                  border: tokens.error.withValues(alpha: 0.35),
                  message: l10n.text(_validationErrorKey!),
                  onDismiss: () => setState(() => _validationErrorKey = null),
                ),
                SizedBox(height: tokens.spacingMd),
              ],

              // Upload error banner with Retry
              if (state.uploadError != null) ...[
                _FeedbackBanner(
                  key: const ValueKey('progress-upload-error-banner'),
                  icon: Icons.error_outline_rounded,
                  background: tokens.errorContainer,
                  foreground: tokens.onErrorContainer,
                  border: tokens.error.withValues(alpha: 0.35),
                  message: l10n.error(state.uploadError!),
                  actionLabel: state.pendingRetryImage != null
                      ? l10n.text('Retry')
                      : null,
                  onAction: state.pendingRetryImage != null
                      ? () => ref
                          .read(
                            traineeProgressPhotosControllerProvider.notifier,
                          )
                          .retryUpload()
                      : null,
                ),
                SizedBox(height: tokens.spacingMd),
              ],

              // Before & After comparison cards (responsive side-by-side)
              LayoutBuilder(
                builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(1.0);
                  final sideBySide =
                      constraints.maxWidth >= 340 && textScale < 1.35;

                  final beforeCard = _PhotoSlotCard(
                    key: const ValueKey('progress-slot-before'),
                    slot: ProgressPhotoSlot.before,
                    photo: state.snapshot.before,
                    imageOverride: imageOverride,
                    onTapPhoto: state.snapshot.before != null
                        ? () => _openEnlargedPhoto(state.snapshot.before!)
                        : null,
                  );

                  final afterCard = _PhotoSlotCard(
                    key: const ValueKey('progress-slot-after'),
                    slot: ProgressPhotoSlot.after,
                    photo: state.snapshot.after,
                    imageOverride: imageOverride,
                    onTapPhoto: state.snapshot.after != null
                        ? () => _openEnlargedPhoto(state.snapshot.after!)
                        : null,
                  );

                  if (sideBySide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: beforeCard),
                        SizedBox(width: tokens.spacingSmMd),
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

              SizedBox(height: tokens.spacingLg),

              // Primary upload CTA
              GgButton(
                key: const ValueKey('progress-upload-button'),
                label: l10n.text("Upload this month's photo"),
                icon: Icons.add_a_photo_outlined,
                expand: true,
                isLoading: state.isUploading,
                onPressed: state.isUploading ? null : _onUploadPressed,
              ),

              SizedBox(height: tokens.spacingSm),

              Text(
                hasPhotoThisMonth
                    ? l10n.text(
                        'You already uploaded a photo this month. Uploading another will shift your photos forward.',
                      )
                    : state.snapshot.willReplaceOldest
                        ? l10n.text(
                            'Uploading a new photo will keep your newest photo as Before and replace the oldest one.',
                          )
                        : l10n.text(
                            'Upload one photo each month to track your visual progress.',
                          ),
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoSlotCard extends StatelessWidget {
  const _PhotoSlotCard({
    required this.slot,
    required this.photo,
    required this.imageOverride,
    this.onTapPhoto,
    super.key,
  });

  final ProgressPhotoSlot slot;
  final TraineeProgressPhoto? photo;
  final ProgressPhotoImageProviderBuilder? imageOverride;
  final VoidCallback? onTapPhoto;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).languageCode;

    final isBefore = slot == ProgressPhotoSlot.before;
    final slotLabel = isBefore ? l10n.text('Before') : l10n.text('After');
    final emptyTitle = isBefore
        ? l10n.text("No 'Before' photo yet")
        : l10n.text("No 'After' photo yet");
    final emptyHint = isBefore
        ? l10n.text('Your first upload will appear here.')
        : l10n.text('Your next upload will appear here for comparison.');
    final dateText = photo == null
        ? null
        : DateFormat.yMMMd(locale).format(photo!.takenAt.toLocal());

    return GgCard(
      padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GgStatusChip(
                label: slotLabel,
                tone: isBefore ? GgStatusTone.info : GgStatusTone.success,
              ),
              if (dateText != null) ...[
                SizedBox(width: tokens.spacingXs),
                Expanded(
                  child: Text(
                    dateText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                    ),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          AspectRatio(
            aspectRatio: 3 / 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              child: photo == null
                  ? Semantics(
                      label: '$slotLabel: $emptyTitle',
                      child: Container(
                        color: tokens.surfaceVariant,
                        padding: EdgeInsets.all(tokens.spacingMd),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.photo_camera_outlined,
                              size: 32,
                              color: tokens.onSurfaceMuted,
                            ),
                            SizedBox(height: tokens.spacingSm),
                            Text(
                              emptyTitle,
                              textAlign: TextAlign.center,
                              style: textTheme.labelLarge?.copyWith(
                                color: tokens.onSurface,
                              ),
                            ),
                            SizedBox(height: tokens.spacingXs),
                            Text(
                              emptyHint,
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: tokens.onSurfaceMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Semantics(
                      button: true,
                      image: true,
                      label: '$slotLabel, $dateText',
                      child: InkWell(
                        onTap: onTapPhoto,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _ProgressPhotoImage(
                              photo: photo!,
                              imageOverride: imageOverride,
                              fit: BoxFit.cover,
                              memCacheWidth: 720,
                            ),
                            PositionedDirectional(
                              end: tokens.spacingXs,
                              bottom: tokens.spacingXs,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius:
                                      BorderRadius.circular(tokens.radiusFull),
                                ),
                                child: const Icon(
                                  Icons.zoom_in_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressPhotoImage extends ConsumerWidget {
  const _ProgressPhotoImage({
    required this.photo,
    required this.imageOverride,
    required this.fit,
    required this.memCacheWidth,
  });

  final TraineeProgressPhoto photo;
  final ProgressPhotoImageProviderBuilder? imageOverride;
  final BoxFit fit;
  final int memCacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final signedUrl = photo.signedUrl?.trim() ?? '';
    final viewerId = watchSessionUserIdFromWidget(ref) ?? photo.traineeId;
    final cacheKey = traineeProgressPhotoCacheKey(
      viewerId: viewerId,
      photoId: photo.id,
      storagePath: photo.storagePath,
    );

    Widget errorPlaceholder() => Container(
          color: tokens.surfaceVariant,
          padding: EdgeInsets.all(tokens.spacingSm),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_outlined,
                size: 28,
                color: tokens.onSurfaceMuted,
              ),
              SizedBox(height: tokens.spacingXs),
              Text(
                l10n.text('Photo unavailable'),
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: tokens.onSurfaceMuted),
              ),
            ],
          ),
        );

    if (signedUrl.isEmpty) {
      return errorPlaceholder();
    }

    if (imageOverride != null) {
      return Image(
        image: imageOverride!(signedUrl, cacheKey),
        fit: fit,
        errorBuilder: (_, __, ___) => errorPlaceholder(),
      );
    }

    final cacheManager = ref.watch(progressPhotosCacheManagerProvider);

    return CachedNetworkImage(
      imageUrl: signedUrl,
      cacheKey: cacheKey,
      cacheManager: cacheManager,
      memCacheWidth: memCacheWidth,
      fit: fit,
      placeholder: (_, __) => Shimmer.fromColors(
        baseColor: tokens.surfaceVariant,
        highlightColor: tokens.surface,
        child: Container(color: tokens.surfaceVariant),
      ),
      errorWidget: (_, __, ___) => errorPlaceholder(),
    );
  }
}

class _SourceIcon extends StatelessWidget {
  const _SourceIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: tokens.primaryContainer,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
      ),
      child: Icon(icon, size: 20, color: tokens.onPrimaryContainer),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.icon,
    required this.background,
    required this.foreground,
    required this.border,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    super.key,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final Color border;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: border),
      ),
      padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: foreground),
          SizedBox(width: tokens.spacingSm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: foreground),
              onPressed: onAction,
              child: Text(actionLabel!),
            )
          else if (onDismiss != null)
            IconButton(
              tooltip: context.l10n.text('Close'),
              iconSize: 18,
              color: foreground,
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }
}
