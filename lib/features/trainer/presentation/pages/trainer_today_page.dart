import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Read-only data source for the trainer's Today screen.
abstract interface class TrainerTodayDataSource {
  Future<List<Map<String, dynamic>>> loadAssignedTrainees();
}

class SupabaseTrainerTodayDataSource implements TrainerTodayDataSource {
  const SupabaseTrainerTodayDataSource(this._service);

  final TrainerPlanService _service;

  @override
  Future<List<Map<String, dynamic>>> loadAssignedTrainees() =>
      _service.assignedTrainees();
}

final trainerTodayDataSourceProvider = Provider<TrainerTodayDataSource>((ref) {
  watchSessionUserId(ref);
  return SupabaseTrainerTodayDataSource(
    TrainerPlanService(ref.watch(supabaseClientProvider)),
  );
});

/// Trainer sample screen for Phase 2 (`Today` tab).
///
/// Uses only existing `trainer_assignments` + `profiles` queries via
/// [TrainerPlanService.assignedTrainees], with zero invented backend fields.
class TrainerTodayPage extends ConsumerStatefulWidget {
  const TrainerTodayPage({
    required this.displayName,
    super.key,
    this.onOpenTrainees,
    this.onOpenChat,
    this.nowOverride,
  });

  final String displayName;
  final VoidCallback? onOpenTrainees;
  final VoidCallback? onOpenChat;
  final DateTime? nowOverride;

  @override
  ConsumerState<TrainerTodayPage> createState() => _TrainerTodayPageState();
}

class _TrainerTodayPageState extends ConsumerState<TrainerTodayPage> {
  late Future<List<Map<String, dynamic>>> _traineesFuture;

  @override
  void initState() {
    super.initState();
    _traineesFuture = _load();
  }

  Future<List<Map<String, dynamic>>> _load() =>
      ref.read(trainerTodayDataSourceProvider).loadAssignedTrainees();

  Future<void> _reload() async {
    setState(() {
      _traineesFuture = _load();
    });
    await _traineesFuture;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = widget.nowOverride ?? DateTime.now();
    final formattedDate = DateFormat.yMMMMd(locale).format(now);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _traineesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const GgSkeletonList(showSpinner: true, itemCount: 3);
        }

        if (snapshot.hasError) {
          final error = snapshot.error!;
          return Center(
            child: SingleChildScrollView(
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              child: isLikelyOfflineError(error)
                  ? GgOfflineState(
                      title: l10n.text('Could not load your trainees.'),
                      onRetry: _reload,
                    )
                  : GgErrorState(
                      title: l10n.text('Could not load your trainees.'),
                      message: l10n.error(error),
                      onRetry: _reload,
                    ),
            ),
          );
        }

        final trainees = snapshot.data ?? const <Map<String, dynamic>>[];
        final activeCount =
            trainees.where((row) => row['is_active'] != false).length;
        final previewTrainees = trainees.take(5).toList();

        return RefreshIndicator(
          onRefresh: _reload,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  // Header card with single primary CTA
                  GgCard(
                    variant: GgCardVariant.highlighted,
                    padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GgStatusChip(
                          label: l10n.text('Your coaching day'),
                          tone: GgStatusTone.info,
                          icon: Icons.today_outlined,
                        ),
                        SizedBox(height: tokens.spacingSmMd),
                        Text(
                          l10n.text(
                            'Welcome back, {name}',
                            values: {'name': widget.displayName},
                          ),
                          style: textTheme.headlineSmall?.copyWith(
                            color: tokens.onSurface,
                          ),
                        ),
                        SizedBox(height: tokens.spacingXs),
                        Text(
                          formattedDate,
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                        ),
                        SizedBox(height: tokens.spacingMd),
                        GgButton(
                          label: l10n.text('Build or update plan'),
                          icon: Icons.assignment_outlined,
                          expand: true,
                          onPressed: widget.onOpenTrainees,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.spacingMd),

                  // 2-up KPI summary from real assignedTrainees() rows
                  Text(
                    l10n.text('Coaching overview'),
                    style: textTheme.titleLarge,
                  ),
                  SizedBox(height: tokens.spacingSm),
                  Row(
                    children: [
                      Expanded(
                        child: GgStatTile(
                          label: l10n.text('Assigned trainees'),
                          value: NumberFormat.decimalPattern(locale)
                              .format(trainees.length),
                          icon: Icons.groups_outlined,
                          tone: GgStatusTone.info,
                          onTap: widget.onOpenTrainees,
                        ),
                      ),
                      SizedBox(width: tokens.spacingSmMd),
                      Expanded(
                        child: GgStatTile(
                          label: l10n.text('Active trainees'),
                          value: NumberFormat.decimalPattern(locale)
                              .format(activeCount),
                          icon: Icons.verified_user_outlined,
                          tone: GgStatusTone.success,
                          onTap: widget.onOpenTrainees,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spacingMd),

                  // Assigned trainees list or honest empty state
                  if (trainees.isEmpty)
                    GgEmptyState(
                      icon: Icons.groups_outlined,
                      title: l10n.text('My trainees'),
                      message: l10n.text('No trainees are assigned to you yet.'),
                      actionLabel: widget.onOpenChat == null
                          ? null
                          : l10n.text('Open chat'),
                      onAction: widget.onOpenChat,
                    )
                  else
                    GgCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  l10n.text('My trainees'),
                                  style: textTheme.titleMedium,
                                ),
                              ),
                              if (widget.onOpenTrainees != null)
                                GgButton(
                                  label: l10n.text('View all trainees'),
                                  variant: GgButtonVariant.ghost,
                                  onPressed: widget.onOpenTrainees,
                                ),
                            ],
                          ),
                          SizedBox(height: tokens.spacingXs),
                          for (var i = 0; i < previewTrainees.length; i++)
                            _TraineePreviewRow(
                              trainee: previewTrainees[i],
                              showDivider: i < previewTrainees.length - 1,
                              onTap: () {
                                final traineeId =
                                    previewTrainees[i]['id'] as String?;
                                if (traineeId == null || traineeId.isEmpty) {
                                  return;
                                }
                                context.navGo(
                                  AppRoutes.trainerTraineeDetailPath(traineeId),
                                  extra: previewTrainees[i],
                                );
                              },
                            ),
                        ],
                      ),
                    ),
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
}

class _TraineePreviewRow extends StatelessWidget {
  const _TraineePreviewRow({
    required this.trainee,
    required this.showDivider,
    required this.onTap,
  });

  final Map<String, dynamic> trainee;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rawName = (trainee['full_name'] as String?)?.trim() ?? '';
    final name = rawName.isEmpty ? l10n.text('GymGenie member') : rawName;
    final email = (trainee['email'] as String?)?.trim() ?? '';
    final isActive = trainee['is_active'] != false;

    return GgListRow(
      leading: GgAvatar(
        name: name,
        tone: isActive ? GgStatusTone.info : GgStatusTone.neutral,
      ),
      title: name,
      subtitle: email,
      trailing: GgStatusChip(
        label: l10n.text(isActive ? 'Active' : 'Inactive'),
        tone: isActive ? GgStatusTone.success : GgStatusTone.neutral,
      ),
      showChevron: true,
      showDivider: showDivider,
      onTap: onTap,
    );
  }
}
