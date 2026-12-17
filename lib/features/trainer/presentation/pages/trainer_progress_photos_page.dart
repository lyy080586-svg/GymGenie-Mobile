/// GymGenie — Trainer Progress Photos Page (`/trainer/progress-photos`)
///
/// Mirrors GymGenie-Web's `ProgressPhotosPage.tsx` adapted for mobile and
/// tablets: shared trainee selector, confidential notice (trainer-only, no gym
/// owner access), comparison dates card with rolling 2-photo limit badge, and
/// responsive Before / After photo comparison loaded via ephemeral 5-minute
/// signed URLs from the private `progress-photos` bucket.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/trainer/data/trainer_monitoring_repository.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/photo_comparison_view.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/trainee_selector.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TrainerProgressPhotosPage extends ConsumerStatefulWidget {
  const TrainerProgressPhotosPage({
    super.key,
    this.showModeSwitcher = true,
    this.imageBuilder,
  });

  final bool showModeSwitcher;
  final Widget Function(BuildContext context, TrainerProgressPhotoItem item)?
      imageBuilder;

  @override
  ConsumerState<TrainerProgressPhotosPage> createState() =>
      _TrainerProgressPhotosPageState();
}

class _TrainerProgressPhotosPageState
    extends ConsumerState<TrainerProgressPhotosPage> {
  String? _activeViewerId;
  String? _loadedTraineeId;
  int _photoRequestSeq = 0;
  bool _isLoadingPhotos = false;
  Object? _photosError;
  TrainerProgressPhotoPair _photos = TrainerProgressPhotoPair.empty;

  void _resetForViewerChange(String? nextViewerId) {
    if (_activeViewerId == nextViewerId) return;
    _activeViewerId = nextViewerId;
    _photoRequestSeq++;
    _loadedTraineeId = null;
    _isLoadingPhotos = false;
    _photosError = null;
    _photos = TrainerProgressPhotoPair.empty;
  }

  void _syncSelectedTrainee(List<AssignedTraineeSummary> trainees) {
    if (trainees.isEmpty) {
      if (_loadedTraineeId != null || _photos.hasAny || _photosError != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _photoRequestSeq++;
            _loadedTraineeId = null;
            _isLoadingPhotos = false;
            _photosError = null;
            _photos = TrainerProgressPhotoPair.empty;
          });
        });
      }
      return;
    }
    final current = ref.read(selectedTrainerTraineeIdProvider);
    final validCurrent =
        current != null && trainees.any((t) => t.id == current);
    final resolvedId = validCurrent ? current : trainees.first.id;
    if (!validCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(selectedTrainerTraineeIdProvider.notifier).state = resolvedId;
      });
    }
    if (_loadedTraineeId != resolvedId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadPhotos(resolvedId);
      });
    }
  }

  Future<void> _loadPhotos(String traineeId) async {
    final requestSeq = ++_photoRequestSeq;
    setState(() {
      _loadedTraineeId = traineeId;
      _photos = TrainerProgressPhotoPair.empty;
      _isLoadingPhotos = true;
      _photosError = null;
    });

    try {
      final pair = await ref
          .read(trainerMonitoringRepositoryProvider)
          .fetchProgressPhotos(traineeId);
      if (!mounted ||
          _photoRequestSeq != requestSeq ||
          _loadedTraineeId != traineeId) {
        return;
      }
      setState(() {
        _photos = pair;
        _isLoadingPhotos = false;
      });
    } catch (e, st) {
      AppLogger.e(
        'TrainerProgressPhotosPage failed to load progress photos',
        error: e,
        stackTrace: st,
      );
      if (!mounted ||
          _photoRequestSeq != requestSeq ||
          _loadedTraineeId != traineeId) {
        return;
      }
      setState(() {
        _photos = TrainerProgressPhotoPair.empty;
        _photosError = e;
        _isLoadingPhotos = false;
      });
    }
  }

  Future<void> _handleRefresh() async {
    ref.invalidate(trainerAssignedTraineesProvider);
    final trainees = await ref.read(trainerAssignedTraineesProvider.future);
    if (!mounted || trainees.isEmpty) return;
    final current = ref.read(selectedTrainerTraineeIdProvider);
    final targetId = (current != null && trainees.any((t) => t.id == current))
        ? current
        : trainees.first.id;
    ref.read(selectedTrainerTraineeIdProvider.notifier).state = targetId;
    await _loadPhotos(targetId);
  }

  String _comparisonDatesLabel(
    AppLocalizations l10n,
    String locale,
    TrainerProgressPhotoPair pair,
  ) {
    final fmt = DateFormat.yMMMd(locale);
    final beforeDate = pair.before?.takenAt != null
        ? fmt.format(pair.before!.takenAt!.toLocal())
        : null;
    final afterDate = pair.after?.takenAt != null
        ? fmt.format(pair.after!.takenAt!.toLocal())
        : null;

    if (beforeDate != null && afterDate != null) {
      return '$beforeDate → $afterDate';
    }
    return beforeDate ?? afterDate ?? l10n.text('No progress photos uploaded yet');
  }

  @override
  Widget build(BuildContext context) {
    _resetForViewerChange(watchSessionUserIdFromWidget(ref));
    final l10n = context.l10n;
    final tokens = context.tokens;
    final traineesAsync = ref.watch(trainerAssignedTraineesProvider);
    final selectedTraineeId = ref.watch(selectedTrainerTraineeIdProvider);

    return traineesAsync.when(
      loading: () => const GgSkeletonList(showSpinner: true, itemCount: 3),
      error: (error, _) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: isLikelyOfflineError(error)
              ? GgOfflineState(
                  title: l10n.text('Could not load progress photos.'),
                  onRetry: () => ref.invalidate(trainerAssignedTraineesProvider),
                )
              : GgErrorState(
                  title: l10n.text('Could not load progress photos.'),
                  message: l10n.error(error),
                  actionLabel: l10n.text('Retry'),
                  onRetry: () => ref.invalidate(trainerAssignedTraineesProvider),
                ),
        ),
      ),
      data: (trainees) {
        _syncSelectedTrainee(trainees);

        final effectiveTraineeId = trainees.isEmpty
            ? null
            : (selectedTraineeId != null &&
                    trainees.any((t) => t.id == selectedTraineeId))
                ? selectedTraineeId
                : trainees.first.id;

        return RefreshIndicator(
          onRefresh: _handleRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.showModeSwitcher) ...[
                      TrainerMonitoringSwitcher(
                        activeMode: 'photos',
                        onSelectPerformance: () => context.navGo(
                          AppRoutes.trainerReports,
                        ),
                        onSelectProgressPhotos: () {},
                      ),
                      SizedBox(height: tokens.spacingMd),
                    ],
                    Text(
                      l10n.text('Progress Photos'),
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      l10n.text(
                        'Review private Before and After progress photos for your assigned trainees.',
                      ),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                    ),
                    SizedBox(height: tokens.spacingMd),

                    // Confidential privacy notice
                    Container(
                      key: const ValueKey('trainer-photos-confidential-banner'),
                      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                      decoration: BoxDecoration(
                        color: tokens.infoContainer,
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                        border: Border.all(
                          color: tokens.info.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 20,
                            color: tokens.onInfoContainer,
                          ),
                          SizedBox(width: tokens.spacingSmMd),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.text('Confidential trainee photos'),
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: tokens.onInfoContainer,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                SizedBox(height: tokens.spacingXs),
                                Text(
                                  l10n.text(
                                    'Only the assigned trainer can view these photos. The gym owner has no access, and only the two most recent photos are kept.',
                                  ),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: tokens.onInfoContainer,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: tokens.spacingMd),

                    if (trainees.isEmpty)
                      GgEmptyState(
                        icon: Icons.photo_library_outlined,
                        title: l10n.text('No assigned trainees yet'),
                        message: l10n.text(
                          'Once trainees are assigned to you, their progress photos will appear here.',
                        ),
                      )
                    else ...[
                      TraineeSelector(
                        trainees: trainees,
                        selectedTraineeId: effectiveTraineeId,
                        isLoading: _isLoadingPhotos,
                        onChanged: (nextId) {
                          ref
                              .read(selectedTrainerTraineeIdProvider.notifier)
                              .state = nextId;
                          _loadPhotos(nextId);
                        },
                      ),
                      SizedBox(height: tokens.spacingMd),
                      _buildPhotosBody(
                        context,
                        l10n,
                        tokens,
                        effectiveTraineeId!,
                      ),
                    ],
                    SizedBox(height: tokens.spacingLg),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPhotosBody(
    BuildContext context,
    AppLocalizations l10n,
    GymGenieTokens tokens,
    String traineeId,
  ) {
    if (_isLoadingPhotos && !_photos.hasAny) {
      return Column(
        children: [
          const GgSkeletonBox(height: 72),
          SizedBox(height: tokens.spacingMd),
          const GgSkeletonBox(height: 280),
          SizedBox(height: tokens.spacingMd),
          const GgSkeletonBox(height: 280),
        ],
      );
    }

    if (_photosError != null) {
      return isLikelyOfflineError(_photosError!)
          ? GgOfflineState(
              title: l10n.text('Could not load progress photos.'),
              onRetry: () => _loadPhotos(traineeId),
            )
          : GgErrorState(
              title: l10n.text('Could not load progress photos.'),
              message: l10n.error(_photosError!),
              actionLabel: l10n.text('Retry'),
              onRetry: () => _loadPhotos(traineeId),
            );
    }

    final locale = Localizations.localeOf(context).toLanguageTag();
    final datesSummary = _comparisonDatesLabel(l10n, locale, _photos);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isLoadingPhotos) ...[
          const LinearProgressIndicator(),
          SizedBox(height: tokens.spacingSm),
        ],

        // Comparison dates card + Rolling 2-photo limit badge
        GgCard(
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spacingSmMd,
            runSpacing: tokens.spacingSm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tokens.energyContainer,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                    child: Icon(
                      Icons.calendar_today_outlined,
                      size: 20,
                      color: tokens.onEnergyContainer,
                    ),
                  ),
                  SizedBox(width: tokens.spacingSmMd),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.text('Comparison dates'),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: tokens.onSurfaceMuted),
                        ),
                        Text(
                          datesSummary,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              GgStatusChip(
                label: l10n.text('Rolling 2-photo limit'),
                tone: GgStatusTone.warning,
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.spacingMd),

        PhotoComparisonView(
          photos: _photos,
          imageBuilder: widget.imageBuilder,
        ),
      ],
    );
  }
}
