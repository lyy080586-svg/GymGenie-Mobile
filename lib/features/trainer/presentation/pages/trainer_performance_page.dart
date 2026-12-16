/// GymGenie — Trainer Performance Monitoring Page (`/trainer/reports`)
///
/// Mirrors GymGenie-Web's `PerformanceReportsPage.tsx` adapted for mobile and
/// tablets: searchable trainee selector (shared with Progress Photos), 2-column
/// KPI grid, retention status banner, 30-day execution donut chart, yearly
/// monthly adherence bar chart, and expandable recent sessions list.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/trainer/data/trainer_monitoring_repository.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/adherence_bar_chart.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/execution_donut.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/session_tile.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/stat_card.dart';
import 'package:gym_genie/features/trainer/presentation/widgets/trainee_selector.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TrainerPerformancePage extends ConsumerStatefulWidget {
  const TrainerPerformancePage({
    super.key,
    this.yearOverride,
    this.showModeSwitcher = true,
  });

  final int? yearOverride;
  final bool showModeSwitcher;

  @override
  ConsumerState<TrainerPerformancePage> createState() =>
      _TrainerPerformancePageState();
}

class _TrainerPerformancePageState
    extends ConsumerState<TrainerPerformancePage> {
  late final int _currentYear = widget.yearOverride ?? DateTime.now().year;

  String? _loadedTraineeId;
  bool _isLoadingReport = false;
  Object? _reportError;
  TrainerPerformanceReport? _report;

  void _syncSelectedTrainee(List<AssignedTraineeSummary> trainees) {
    if (trainees.isEmpty) return;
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
        _loadReport(resolvedId);
      });
    }
  }

  Future<void> _loadReport(String traineeId) async {
    setState(() {
      _loadedTraineeId = traineeId;
      _isLoadingReport = true;
      _reportError = null;
    });

    try {
      final report = await ref
          .read(trainerMonitoringRepositoryProvider)
          .fetchPerformanceReport(
            traineeId,
            days: 30,
            year: _currentYear,
          );
      if (!mounted || _loadedTraineeId != traineeId) return;
      setState(() {
        _report = report;
        _isLoadingReport = false;
      });
    } catch (e, st) {
      AppLogger.e(
        'TrainerPerformancePage failed to load performance report',
        error: e,
        stackTrace: st,
      );
      if (!mounted || _loadedTraineeId != traineeId) return;
      setState(() {
        _report = null;
        _reportError = e;
        _isLoadingReport = false;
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
    await _loadReport(targetId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final traineesAsync = ref.watch(trainerAssignedTraineesProvider);
    final selectedTraineeId = ref.watch(selectedTrainerTraineeIdProvider);

    return traineesAsync.when(
      loading: () => const GgSkeletonList(showSpinner: true, itemCount: 4),
      error: (error, _) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: isLikelyOfflineError(error)
              ? GgOfflineState(
                  title: l10n.text('Could not load performance data.'),
                  onRetry: () => ref.invalidate(trainerAssignedTraineesProvider),
                )
              : GgErrorState(
                  title: l10n.text('Could not load performance data.'),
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
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 900;
              return SingleChildScrollView(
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
                            activeMode: 'performance',
                            onSelectPerformance: () {},
                            onSelectProgressPhotos: () => context.navGo(
                              AppRoutes.trainerProgressPhotos,
                            ),
                          ),
                          SizedBox(height: tokens.spacingMd),
                        ],
                        Text(
                          l10n.text('Performance Monitoring'),
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: tokens.spacingXs),
                        Text(
                          l10n.text(
                            'Track trainee workout adherence, sets, reps, and recent session logs.',
                          ),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: tokens.onSurfaceMuted,
                                  ),
                        ),
                        SizedBox(height: tokens.spacingMd),
                        if (trainees.isEmpty)
                          GgEmptyState(
                            icon: Icons.groups_outlined,
                            title: l10n.text('No assigned trainees yet'),
                            message: l10n.text(
                              'Once trainees are assigned to you, their workout performance will appear here.',
                            ),
                          )
                        else ...[
                          TraineeSelector(
                            trainees: trainees,
                            selectedTraineeId: effectiveTraineeId,
                            isLoading: _isLoadingReport,
                            onChanged: (nextId) {
                              ref
                                  .read(selectedTrainerTraineeIdProvider.notifier)
                                  .state = nextId;
                              _loadReport(nextId);
                            },
                          ),
                          SizedBox(height: tokens.spacingMd),
                          _buildReportBody(
                            context,
                            l10n,
                            tokens,
                            effectiveTraineeId!,
                            isWide: isWide,
                          ),
                        ],
                        SizedBox(height: tokens.spacingLg),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildReportBody(
    BuildContext context,
    AppLocalizations l10n,
    GymGenieTokens tokens,
    String traineeId, {
    required bool isWide,
  }) {
    if (_isLoadingReport && _report == null) {
      return Column(
        children: [
          Row(
            children: [
              const Expanded(child: GgSkeletonBox(height: 112)),
              SizedBox(width: tokens.spacingSmMd),
              const Expanded(child: GgSkeletonBox(height: 112)),
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          Row(
            children: [
              const Expanded(child: GgSkeletonBox(height: 112)),
              SizedBox(width: tokens.spacingSmMd),
              const Expanded(child: GgSkeletonBox(height: 112)),
            ],
          ),
          SizedBox(height: tokens.spacingMd),
          const GgSkeletonBox(height: 240),
          SizedBox(height: tokens.spacingMd),
          const GgSkeletonBox(height: 240),
        ],
      );
    }

    if (_reportError != null) {
      return isLikelyOfflineError(_reportError!)
          ? GgOfflineState(
              title: l10n.text('Could not load performance data.'),
              onRetry: () => _loadReport(traineeId),
            )
          : GgErrorState(
              title: l10n.text('Could not load performance data.'),
              message: l10n.error(_reportError!),
              actionLabel: l10n.text('Retry'),
              onRetry: () => _loadReport(traineeId),
            );
    }

    final report =
        _report ?? TrainerPerformanceReport.empty(traineeId, year: _currentYear);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final numberFormat = NumberFormat.decimalPattern(locale);

    final sessionsSubtitle = report.abandonedSessions > 0
        ? '${l10n.text('Last 30 days')} · ${l10n.text('{count} partial', values: {'count': report.abandonedSessions})}'
        : l10n.text('Last 30 days');

    final statCards = [
      StatCard(
        title: l10n.text('Completed sessions'),
        value: numberFormat.format(report.completedSessions),
        subtitle: sessionsSubtitle,
        icon: Icons.check_circle_outline_rounded,
        tone: GgStatusTone.info,
      ),
      StatCard(
        title: l10n.text('Adherence rate'),
        value: '${report.roundedAdherenceRate}%',
        subtitle: l10n.text('Completed vs assigned'),
        icon: Icons.trending_up_rounded,
        tone: GgStatusTone.success,
      ),
      StatCard(
        title: l10n.text('Total sets'),
        value: numberFormat.format(report.totalSets),
        subtitle: l10n.text('Sets executed'),
        icon: Icons.fitness_center_rounded,
        tone: GgStatusTone.info,
      ),
      StatCard(
        title: l10n.text('Total repetitions'),
        value: numberFormat.format(report.totalReps),
        subtitle: l10n.text('Reps completed'),
        icon: Icons.repeat_rounded,
        tone: GgStatusTone.warning,
      ),
    ];

    final donutModel = TrainerPerformanceCalculator.buildDonut(report);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isLoadingReport) ...[
          const LinearProgressIndicator(),
          SizedBox(height: tokens.spacingSm),
        ],

        // 2-column (or 4-column on wide screens) stat card grid
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < statCards.length; i++) ...[
                Expanded(child: statCards[i]),
                if (i < statCards.length - 1)
                  SizedBox(width: tokens.spacingSmMd),
              ],
            ],
          )
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: statCards[0]),
              SizedBox(width: tokens.spacingSmMd),
              Expanded(child: statCards[1]),
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: statCards[2]),
              SizedBox(width: tokens.spacingSmMd),
              Expanded(child: statCards[3]),
            ],
          ),
        ],

        SizedBox(height: tokens.spacingSmMd),

        // Retention note matching Web's "30-day window active" badge
        Container(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingSmMd,
          ),
          decoration: BoxDecoration(
            color: tokens.infoContainer,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(color: tokens.info.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.history_toggle_off_rounded,
                size: 18,
                color: tokens.onInfoContainer,
              ),
              SizedBox(width: tokens.spacingSm),
              Expanded(
                child: Text(
                  '${l10n.text('30-day window active')} · ${l10n.text('Yearly summaries preserved')}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.onInfoContainer,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
        ),

        SizedBox(height: tokens.spacingMd),

        // Charts: side-by-side on wide screens, stacked on phones
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: ExecutionDonut(model: donutModel),
              ),
              SizedBox(width: tokens.spacingMd),
              Expanded(
                flex: 6,
                child: AdherenceBarChart(
                  summaries: report.monthlySummaries,
                  year: report.year,
                ),
              ),
            ],
          )
        else ...[
          ExecutionDonut(model: donutModel),
          SizedBox(height: tokens.spacingMd),
          AdherenceBarChart(
            summaries: report.monthlySummaries,
            year: report.year,
          ),
        ],

        SizedBox(height: tokens.spacingMd),

        // Recent Sessions (Last 30 Days)
        Row(
          children: [
            Icon(Icons.schedule_rounded, size: 20, color: tokens.primary),
            SizedBox(width: tokens.spacingSm),
            Expanded(
              child: Text(
                '${l10n.text('Recent sessions')} (${l10n.text('Last 30 days')})',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spacingSmMd),

        if (report.recentSessions.isEmpty)
          GgEmptyState(
            compact: true,
            icon: Icons.fitness_center_outlined,
            title: l10n.text('No data yet'),
            message: l10n.text(
              'No workout sessions recorded in the last 30 days for this trainee.',
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: report.recentSessions.length,
            separatorBuilder: (_, __) => SizedBox(height: tokens.spacingSmMd),
            itemBuilder: (_, index) =>
                SessionTile(session: report.recentSessions[index]),
          ),
      ],
    );
  }
}
