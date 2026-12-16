import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/workout_consistency_service.dart';
import 'package:gym_genie/features/trainee/domain/workout_consistency_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_history_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Home screen "My consistency" section displaying weekly or monthly workout
/// adherence (ring + KPI metrics + completed/partial sessions list).
class MyConsistencySection extends ConsumerStatefulWidget {
  const MyConsistencySection({
    required this.workouts,
    super.key,
    this.nowOverride,
    this.refreshEpoch = 0,
  });

  final List<Map<String, dynamic>> workouts;
  final DateTime? nowOverride;
  final int refreshEpoch;

  @override
  ConsumerState<MyConsistencySection> createState() =>
      _MyConsistencySectionState();
}

class _MyConsistencySectionState extends ConsumerState<MyConsistencySection> {
  WorkoutConsistencySummary? _summary;
  Object? _error;
  bool _loading = false;
  int _requestId = 0;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _syncOrFetch(ref.read(consistencyPeriodProvider));
  }

  @override
  void didUpdateWidget(covariant MyConsistencySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshEpoch != widget.refreshEpoch ||
        oldWidget.workouts != widget.workouts ||
        oldWidget.nowOverride != widget.nowOverride) {
      _syncOrFetch(ref.read(consistencyPeriodProvider));
    }
  }

  void _syncOrFetch(ConsistencyPeriod period) {
    final source = ref.read(workoutConsistencyDataSourceProvider);
    if (!source.isLive) {
      // Synchronous zeroed fallback so isolated widget/golden tests never
      // hang on an indeterminate loading indicator.
      _summary = WorkoutConsistencyCalculator.computeFromLocalData(
        period: period,
        now: _now,
        workoutPlans: widget.workouts,
        sessions: const <WorkoutSession>[],
      );
      _error = null;
      _loading = false;
      return;
    }

    final reqId = ++_requestId;
    _loading = true;
    _error = null;

    source
        .load(
          period: period,
          now: _now,
          workoutPlans: widget.workouts,
        )
        .then((result) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _summary = result;
        _error = null;
        _loading = false;
      });
    }).catchError((Object error) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    });
  }

  void _onSelectPeriod(ConsistencyPeriod next) {
    if (ref.read(consistencyPeriodProvider) == next) return;
    ref.read(consistencyPeriodProvider.notifier).state = next;
    setState(() {
      _syncOrFetch(next);
    });
  }

  void _openHistory() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => const WorkoutHistoryPage(),
      ),
    );
  }

  String _formatDuration(int totalSeconds, AppLocalizations l10n) {
    final safeMinutes = (totalSeconds / 60).floor().clamp(0, 99999);
    if (safeMinutes >= 60) {
      final hours = safeMinutes ~/ 60;
      final minutes = safeMinutes % 60;
      return l10n.text(
        '{hours}h {minutes}m',
        values: {'hours': hours, 'minutes': minutes},
      );
    }
    return l10n.text('{minutes} min', values: {'minutes': safeMinutes});
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(consistencyPeriodProvider);
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final numFmt = NumberFormat.decimalPattern(locale);

    final summary = _summary ??
        WorkoutConsistencyCalculator.computeFromLocalData(
          period: period,
          now: _now,
          workoutPlans: widget.workouts,
          sessions: const <WorkoutSession>[],
        );

    return GgCard(
      key: const ValueKey('home-my-consistency-card'),
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Week/Month Toggle
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spacingSm,
            runSpacing: tokens.spacingSm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tokens.primaryContainer,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                    child: Icon(
                      Icons.local_fire_department_outlined,
                      size: 20,
                      color: tokens.onPrimaryContainer,
                    ),
                  ),
                  SizedBox(width: tokens.spacingSm),
                  Text(
                    l10n.text('My consistency'),
                    style: textTheme.titleMedium?.copyWith(
                      color: tokens.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              _PeriodToggle(
                selected: period,
                onChanged: _onSelectPeriod,
              ),
            ],
          ),

          SizedBox(height: tokens.spacingMd),

          if (_loading && _summary == null)
            // Static non-spinning skeleton bars so tests calling pumpAndSettle
            // never hang while keeping loading feedback clean.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 84,
                  decoration: BoxDecoration(
                    color: tokens.surfaceVariant,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                  ),
                ),
                SizedBox(height: tokens.spacingSm),
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: tokens.surfaceVariant,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                  ),
                ),
              ],
            )
          else if (_error != null && _summary == null)
            GgErrorState(
              title: l10n.text('Consistency data could not be loaded.'),
              message: l10n.error(_error!),
              actionLabel: l10n.text('Retry'),
              onRetry: () => setState(() => _syncOrFetch(period)),
            )
          else ...[
            // Adherence Progress Ring + Primary Stats
            LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                final stackVertically =
                    constraints.maxWidth < 310 || textScale >= 1.35;

                final ring = _AdherenceRing(
                  percentage: summary.adherencePercentage,
                  ratio: summary.adherenceRatio,
                  size: stackVertically ? 96 : 104,
                );

                final headlineStats = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Completed vs scheduled'),
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs / 2),
                    Text(
                      '${numFmt.format(summary.completedWorkouts)} / '
                      '${numFmt.format(summary.scheduledWorkouts)}',
                      key: const ValueKey('consistency-workouts-ratio'),
                      style: textTheme.headlineSmall?.copyWith(
                        color: tokens.onSurface,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Wrap(
                      spacing: tokens.spacingSm,
                      runSpacing: tokens.spacingXs,
                      children: [
                        GgStatusChip(
                          label: l10n.text(
                            'Streak: {days} d',
                            values: {
                              'days': numFmt.format(summary.currentStreak),
                            },
                          ),
                          icon: Icons.local_fire_department_rounded,
                          tone: summary.currentStreak > 0
                              ? GgStatusTone.energy
                              : GgStatusTone.neutral,
                        ),
                        GgStatusChip(
                          label: _formatDuration(
                            summary.totalTrainingSeconds,
                            l10n,
                          ),
                          icon: Icons.timer_outlined,
                          tone: GgStatusTone.info,
                        ),
                      ],
                    ),
                  ],
                );

                if (stackVertically) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: ring),
                      SizedBox(height: tokens.spacingMd),
                      headlineStats,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ring,
                    SizedBox(width: tokens.spacingMd),
                    Expanded(child: headlineStats),
                  ],
                );
              },
            ),

            SizedBox(height: tokens.spacingMd),

            // Secondary KPI Row (Total sets, Total reps, Current streak, Training time)
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 460 ? 4 : 2;
                final spacing = tokens.spacingSm;
                final tileWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;

                final items = <Widget>[
                  _CompactMetricBox(
                    key: const ValueKey('consistency-total-sets'),
                    label: l10n.text('Total sets'),
                    value: numFmt.format(summary.totalSets),
                    icon: Icons.layers_outlined,
                    tone: GgStatusTone.info,
                  ),
                  _CompactMetricBox(
                    key: const ValueKey('consistency-total-reps'),
                    label: l10n.text('Total reps'),
                    value: numFmt.format(summary.totalReps),
                    icon: Icons.repeat_rounded,
                    tone: GgStatusTone.success,
                  ),
                  _CompactMetricBox(
                    key: const ValueKey('consistency-current-streak'),
                    label: l10n.text('Current streak'),
                    value: l10n.text(
                      '{days} d',
                      values: {'days': numFmt.format(summary.currentStreak)},
                    ),
                    icon: Icons.local_fire_department_outlined,
                    tone: GgStatusTone.energy,
                  ),
                  _CompactMetricBox(
                    key: const ValueKey('consistency-training-time'),
                    label: l10n.text('Training time'),
                    value: _formatDuration(summary.totalTrainingSeconds, l10n),
                    icon: Icons.schedule_rounded,
                    tone: GgStatusTone.neutral,
                  ),
                ];

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final item in items)
                      SizedBox(width: tileWidth, child: item),
                  ],
                );
              },
            ),

            SizedBox(height: tokens.spacingMd),
            Divider(height: 1, color: tokens.outline),
            SizedBox(height: tokens.spacingSmMd),

            // Sessions header
            Row(
              children: [
                Expanded(
                  child: Text(
                    period == ConsistencyPeriod.week
                        ? l10n.text('Workouts this week')
                        : l10n.text('Workouts this month'),
                    style: textTheme.labelLarge?.copyWith(
                      color: tokens.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (summary.hasSessions)
                  TextButton(
                    onPressed: _openHistory,
                    child: Text(l10n.text('View history')),
                  ),
              ],
            ),

            SizedBox(height: tokens.spacingXs),

            if (!summary.hasSessions)
              Container(
                key: const ValueKey('consistency-empty-sessions'),
                padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                decoration: BoxDecoration(
                  color: tokens.surfaceVariant,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.event_available_outlined,
                      size: 22,
                      color: tokens.onSurfaceMuted,
                    ),
                    SizedBox(width: tokens.spacingSmMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.text(
                              'No workouts logged for this period yet.',
                            ),
                            style: textTheme.bodyMedium?.copyWith(
                              color: tokens.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: tokens.spacingXs / 2),
                          Text(
                            l10n.text(
                              'Finish a scheduled workout to start tracking your consistency.',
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
              )
            else
              Column(
                children: [
                  for (var i = 0; i < summary.sessions.length; i++)
                    _ConsistencySessionRow(
                      item: summary.sessions[i],
                      durationLabel: _formatDuration(
                        summary.sessions[i].durationSeconds,
                        l10n,
                      ),
                      showDivider: i < summary.sessions.length - 1,
                      onTap: _openHistory,
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _PeriodToggle extends StatelessWidget {
  const _PeriodToggle({
    required this.selected,
    required this.onChanged,
  });

  final ConsistencyPeriod selected;
  final ValueChanged<ConsistencyPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<ConsistencyPeriod>(
      key: const ValueKey('consistency-period-toggle'),
      showSelectedIcon: false,
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(0, 48)),
        visualDensity: VisualDensity.compact,
      ),
      segments: [
        ButtonSegment<ConsistencyPeriod>(
          value: ConsistencyPeriod.week,
          label: Text(l10n.text('This week')),
        ),
        ButtonSegment<ConsistencyPeriod>(
          value: ConsistencyPeriod.month,
          label: Text(l10n.text('This month')),
        ),
      ],
      selected: {selected},
      onSelectionChanged: (values) {
        if (values.isNotEmpty) onChanged(values.first);
      },
    );
  }
}

class _AdherenceRing extends StatelessWidget {
  const _AdherenceRing({
    required this.percentage,
    required this.ratio,
    this.size = 104,
  });

  final double percentage;
  final double ratio;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final rounded = percentage.round().clamp(0, 100);

    return Semantics(
      label: l10n.text(
        'Adherence: {percent}%',
        values: {'percent': rounded},
      ),
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: ratio),
          duration: tokens.animationMedium,
          curve: Curves.easeOutCubic,
          builder: (context, animatedValue, _) {
            return Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: animatedValue,
                    strokeWidth: 9,
                    strokeCap: StrokeCap.round,
                    backgroundColor: tokens.surfaceVariant,
                    color: rounded >= 75
                        ? tokens.success
                        : rounded >= 40
                            ? tokens.primary
                            : tokens.energy,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$rounded%',
                          style: textTheme.titleLarge?.copyWith(
                            color: tokens.onSurface,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          l10n.text('Adherence'),
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CompactMetricBox extends StatelessWidget {
  const _CompactMetricBox({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
    super.key,
  });

  final String label;
  final String value;
  final IconData icon;
  final GgStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (Color badgeBg, Color badgeFg) = ggStatusColors(tokens, tone);

    return Container(
      padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
      decoration: BoxDecoration(
        color: tokens.surfaceVariant,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(tokens.radiusXs),
                ),
                child: Icon(icon, size: 15, color: badgeFg),
              ),
              SizedBox(width: tokens.spacingXs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(
              color: tokens.onSurface,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsistencySessionRow extends StatelessWidget {
  const _ConsistencySessionRow({
    required this.item,
    required this.durationLabel,
    required this.showDivider,
    required this.onTap,
  });

  final ConsistencySessionItem item;
  final String durationLabel;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dateText = MaterialLocalizations.of(context)
        .formatMediumDate(item.startedAt.toLocal());
    final isCompleted = item.status == WorkoutSessionStatus.completed;
    final title = item.displayTitle.isNotEmpty
        ? item.displayTitle
        : l10n.text('Workout plan');
    final subtitleParts = <String>[
      dateText,
      if (item.setsPlanned > 0)
        l10n.setsProgress(item.setsCompleted, item.setsPlanned)
      else
        '${item.setsCompleted} ${l10n.text('sets')}',
      durationLabel,
    ];

    return GgListRow(
      key: ValueKey('consistency-session-${item.id}'),
      title: title,
      subtitle: subtitleParts.join(' · '),
      trailing: GgStatusChip(
        label: isCompleted ? l10n.text('Completed') : l10n.text('Partial'),
        tone: isCompleted ? GgStatusTone.success : GgStatusTone.warning,
      ),
      showDivider: showDivider,
      onTap: onTap,
    );
  }
}
