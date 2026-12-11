import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Owner sample screen for Phase 2 (`Overview` tab).
///
/// Built exclusively with [GymGenieTokens] and shared `Gg*` components while
/// preserving existing [OwnerDashboardDataSource] queries and callbacks.
class OwnerOverviewPage extends ConsumerStatefulWidget {
  const OwnerOverviewPage({
    required this.displayName,
    required this.onSelect,
    super.key,
    this.onReviewSubscriptions,
    this.nowOverride,
  });

  final String displayName;
  final ValueChanged<int> onSelect;
  final VoidCallback? onReviewSubscriptions;
  final DateTime? nowOverride;

  @override
  ConsumerState<OwnerOverviewPage> createState() => _OwnerOverviewPageState();
}

class _OwnerOverviewPageState extends ConsumerState<OwnerOverviewPage> {
  late Future<OwnerDashboardSummary> _summary;

  @override
  void initState() {
    super.initState();
    _summary = ref.read(ownerDashboardDataSourceProvider).loadSummary();
  }

  Future<void> _reload() async {
    setState(() {
      _summary = ref.read(ownerDashboardDataSourceProvider).loadSummary();
    });
    await _summary;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();

    return FutureBuilder<OwnerDashboardSummary>(
      future: _summary,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const GgSkeletonList(showSpinner: true, itemCount: 4);
        }
        if (snapshot.hasError || !snapshot.hasData) {
          final error = snapshot.error;
          return Center(
            child: SingleChildScrollView(
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              child: error != null && isLikelyOfflineError(error)
                  ? GgOfflineState(
                      title: l10n.text('Overview could not be loaded.'),
                      actionLabel: l10n.text('Try again'),
                      onRetry: _reload,
                    )
                  : GgErrorState(
                      title: l10n.text('Overview could not be loaded.'),
                      message: l10n.text('Please try again in a moment.'),
                      actionLabel: l10n.text('Try again'),
                      onRetry: _reload,
                    ),
            ),
          );
        }

        final summary = snapshot.data!;
        final attentionCount =
            summary.expiringSoon + summary.expiredSubscriptions;

        return RefreshIndicator(
          onRefresh: _reload,
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  _WelcomeCard(
                    name: widget.displayName,
                    locale: locale,
                    now: widget.nowOverride ?? DateTime.now(),
                    attentionCount: attentionCount,
                    onPrimaryAction: widget.onReviewSubscriptions ??
                        () => widget.onSelect(2),
                  ),
                  SizedBox(height: tokens.spacingMd),
                  Text(
                    l10n.text('Gym at a glance'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  SizedBox(height: tokens.spacingSm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 720 ? 4 : 2;
                      final width = (constraints.maxWidth -
                              tokens.spacingSmMd * (columns - 1)) /
                          columns;
                      final fmt = NumberFormat.decimalPattern(locale);
                      return Wrap(
                        spacing: tokens.spacingSmMd,
                        runSpacing: tokens.spacingSmMd,
                        children: [
                          SizedBox(
                            width: width,
                            child: GgStatTile(
                              label: l10n.text('Total trainers'),
                              value: fmt.format(summary.totalTrainers),
                              icon: Icons.sports_outlined,
                              tone: GgStatusTone.info,
                              onTap: () => widget.onSelect(1),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: GgStatTile(
                              label: l10n.text('Active trainers'),
                              value: fmt.format(summary.activeTrainers),
                              icon: Icons.verified_user_outlined,
                              tone: GgStatusTone.success,
                              onTap: () => widget.onSelect(1),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: GgStatTile(
                              label: l10n.text('Total trainees'),
                              value: fmt.format(summary.totalTrainees),
                              icon: Icons.groups_outlined,
                              tone: GgStatusTone.energy,
                              onTap: () => widget.onSelect(2),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: GgStatTile(
                              label: l10n.text('Active trainees'),
                              value: fmt.format(summary.activeTrainees),
                              icon: Icons.directions_run_outlined,
                              tone: GgStatusTone.success,
                              onTap: () => widget.onSelect(2),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  SizedBox(height: tokens.spacingMd),
                  _SubscriptionSummary(summary: summary, locale: locale),
                  SizedBox(height: tokens.spacingMd),
                  _AccountBreakdown(summary: summary, locale: locale),
                  SizedBox(height: tokens.spacingMd),
                  _RecentRegistrations(
                    items: summary.recentRegistrations,
                    locale: locale,
                  ),
                  SizedBox(height: tokens.spacingMd),
                  _QuickActions(onSelect: widget.onSelect),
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

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({
    required this.name,
    required this.locale,
    required this.now,
    required this.attentionCount,
    required this.onPrimaryAction,
  });

  final String name;
  final String locale;
  final DateTime now;
  final int attentionCount;
  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final date = DateFormat.yMMMMd(locale).format(now);
    final fmt = NumberFormat.decimalPattern(locale);

    return GgCard(
      variant: GgCardVariant.highlighted,
      padding: EdgeInsetsDirectional.all(tokens.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: tokens.spacingSm,
            runSpacing: tokens.spacingXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GgStatusChip(
                label: l10n.text('Owner dashboard'),
                tone: GgStatusTone.info,
                icon: Icons.space_dashboard_outlined,
              ),
              if (attentionCount > 0)
                GgStatusChip(
                  label:
                      '${l10n.text('Needs attention')}: ${fmt.format(attentionCount)}',
                  tone: GgStatusTone.energy,
                  icon: Icons.schedule_outlined,
                ),
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          Text(
            l10n.text('Welcome back, {name}', values: {'name': name}),
            style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            date,
            style: textTheme.bodyMedium?.copyWith(color: tokens.onSurfaceMuted),
          ),
          SizedBox(height: tokens.spacingMd),
          GgButton(
            label: l10n.text('Review subscriptions'),
            icon: Icons.card_membership_outlined,
            expand: true,
            onPressed: onPrimaryAction,
          ),
        ],
      ),
    );
  }
}

class _SubscriptionSummary extends StatelessWidget {
  const _SubscriptionSummary({required this.summary, required this.locale});
  final OwnerDashboardSummary summary;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final fmt = NumberFormat.decimalPattern(locale);

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text('Subscriptions'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: tokens.spacingSm),
          _SubscriptionRow(
            label: l10n.text('Active subscriptions'),
            value: fmt.format(summary.activeSubscriptions),
            icon: Icons.check_circle_outline,
            tone: GgStatusTone.success,
          ),
          _SubscriptionRow(
            label: l10n.text('Paused subscriptions'),
            value: fmt.format(summary.pausedSubscriptions),
            icon: Icons.pause_circle_outline,
            tone: GgStatusTone.warning,
          ),
          _SubscriptionRow(
            label: l10n.text('Expired subscriptions'),
            value: fmt.format(summary.expiredSubscriptions),
            icon: Icons.event_busy_outlined,
            tone: GgStatusTone.danger,
          ),
          Padding(
            padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingSm),
            child: const Divider(),
          ),
          _SubscriptionRow(
            label: l10n.text('Ending in the next 7 days'),
            value: fmt.format(summary.expiringSoon),
            icon: Icons.schedule_outlined,
            tone: GgStatusTone.energy,
          ),
        ],
      ),
    );
  }
}

class _SubscriptionRow extends StatelessWidget {
  const _SubscriptionRow({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
  });

  final String label;
  final String value;
  final IconData icon;
  final GgStatusTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final (Color bg, Color fg) = ggStatusColors(tokens, tone);
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingXs),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
            child: Icon(icon, size: 16, color: fg),
          ),
          SizedBox(width: tokens.spacingSmMd),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          GgStatusChip(label: value, tone: tone),
        ],
      ),
    );
  }
}

class _AccountBreakdown extends StatelessWidget {
  const _AccountBreakdown({required this.summary, required this.locale});
  final OwnerDashboardSummary summary;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final fmt = NumberFormat.decimalPattern(locale);

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text('Account activity'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: tokens.spacingMd),
          _AccountBar(
            label: l10n.text('Trainers'),
            active: summary.activeTrainers,
            total: summary.totalTrainers,
            locale: locale,
          ),
          SizedBox(height: tokens.spacingMd),
          _AccountBar(
            label: l10n.text('Trainees'),
            active: summary.activeTrainees,
            total: summary.totalTrainees,
            locale: locale,
          ),
          SizedBox(height: tokens.spacingMd),
          Row(
            children: [
              Icon(
                Icons.pause_circle_outline,
                size: 18,
                color: tokens.warning,
              ),
              SizedBox(width: tokens.spacingSm),
              Expanded(child: Text(l10n.text('Inactive accounts'))),
              GgStatusChip(
                label: fmt.format(summary.inactiveAccounts),
                tone: summary.inactiveAccounts > 0
                    ? GgStatusTone.warning
                    : GgStatusTone.neutral,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountBar extends StatelessWidget {
  const _AccountBar({
    required this.label,
    required this.active,
    required this.total,
    required this.locale,
  });

  final String label;
  final int active;
  final int total;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final fmt = NumberFormat.decimalPattern(locale);
    final ratio = total == 0 ? 0.0 : (active / total).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              context.l10n.text(
                '{active} of {total}',
                values: {
                  'active': fmt.format(active),
                  'total': fmt.format(total),
                },
              ),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
            ),
          ],
        ),
        SizedBox(height: tokens.spacingSm),
        ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusFull),
          child: LinearProgressIndicator(
            minHeight: 8,
            value: ratio,
            backgroundColor: tokens.surfaceVariant,
            color: tokens.success,
          ),
        ),
      ],
    );
  }
}

class _RecentRegistrations extends StatelessWidget {
  const _RecentRegistrations({required this.items, required this.locale});
  final List<OwnerRecentRegistration> items;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text('Recent registrations'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: tokens.spacingSm),
          if (items.isEmpty)
            Text(
              l10n.text('No recent registrations.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
            )
          else
            for (var i = 0; i < items.length; i++)
              GgListRow(
                leading: GgAvatar(
                  name: items[i].name.isEmpty
                      ? l10n.text('GymGenie member')
                      : items[i].name,
                  imageUrl: items[i].avatarUrl,
                  tone: items[i].role == 'trainer'
                      ? GgStatusTone.info
                      : GgStatusTone.energy,
                ),
                title: items[i].name.isEmpty
                    ? l10n.text('GymGenie member')
                    : items[i].name,
                subtitle: l10n.text(
                  items[i].role == 'trainer'
                      ? 'Trainer registered'
                      : 'Trainee registered',
                ),
                trailing: items[i].createdAt == null
                    ? null
                    : Text(
                        DateFormat.yMMMd(locale).format(items[i].createdAt!),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                showDivider: i < items.length - 1,
              ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text('Quick actions'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          SizedBox(height: tokens.spacingSm),
          Wrap(
            spacing: tokens.spacingSm,
            runSpacing: tokens.spacingSm,
            children: [
              GgButton(
                label: l10n.text('Manage trainers'),
                icon: Icons.sports_outlined,
                variant: GgButtonVariant.outlined,
                onPressed: () => onSelect(1),
              ),
              GgButton(
                label: l10n.text('Manage trainees'),
                icon: Icons.groups_outlined,
                variant: GgButtonVariant.outlined,
                onPressed: () => onSelect(2),
              ),
              GgButton(
                label: l10n.text('Open conversations'),
                icon: Icons.chat_bubble_outline,
                variant: GgButtonVariant.outlined,
                onPressed: () => onSelect(3),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
