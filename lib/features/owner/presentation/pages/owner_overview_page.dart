import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class OwnerOverviewPage extends ConsumerStatefulWidget {
  const OwnerOverviewPage({
    required this.displayName,
    required this.onSelect,
    super.key,
  });

  final String displayName;
  final ValueChanged<int> onSelect;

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
    final locale = Localizations.localeOf(context).toLanguageTag();
    return FutureBuilder<OwnerDashboardSummary>(
      future: _summary,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return _OverviewError(onRetry: _reload);
        }
        final summary = snapshot.data!;
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            children: [
              _WelcomeCard(name: widget.displayName, locale: locale),
              const SizedBox(height: AppTheme.spacingMd),
              Text(context.l10n.text('Gym at a glance'),
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppTheme.spacingSm),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 720 ? 4 : 2;
                  final width = (constraints.maxWidth -
                          AppTheme.spacingSm * (columns - 1)) /
                      columns;
                  return Wrap(
                    spacing: AppTheme.spacingSm,
                    runSpacing: AppTheme.spacingSm,
                    children: [
                      _StatTile(
                        width: width,
                        label: 'Total trainers',
                        value: summary.totalTrainers,
                        icon: Icons.sports_outlined,
                        color: context.tokens.primary,
                        locale: locale,
                      ),
                      _StatTile(
                        width: width,
                        label: 'Active trainers',
                        value: summary.activeTrainers,
                        icon: Icons.verified_user_outlined,
                        color: context.tokens.success,
                        locale: locale,
                      ),
                      _StatTile(
                        width: width,
                        label: 'Total trainees',
                        value: summary.totalTrainees,
                        icon: Icons.groups_outlined,
                        color: context.tokens.secondary,
                        locale: locale,
                      ),
                      _StatTile(
                        width: width,
                        label: 'Active trainees',
                        value: summary.activeTrainees,
                        icon: Icons.directions_run_outlined,
                        color: context.tokens.success,
                        locale: locale,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppTheme.spacingMd),
              _AccountBreakdown(summary: summary, locale: locale),
              const SizedBox(height: AppTheme.spacingMd),
              _SubscriptionSummary(summary: summary, locale: locale),
              const SizedBox(height: AppTheme.spacingMd),
              _RecentRegistrations(
                items: summary.recentRegistrations,
                locale: locale,
              ),
              const SizedBox(height: AppTheme.spacingMd),
              _QuickActions(onSelect: widget.onSelect),
              const SizedBox(height: AppTheme.spacingLg),
            ],
          ),
        );
      },
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.name, required this.locale});
  final String name;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat.yMMMMd(locale).format(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingLg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            context.tokens.primary,
            context.tokens.primary.withValues(alpha: .76),
          ],
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.waving_hand_outlined,
                color: context.tokens.onPrimary.withValues(alpha: .88)),
            const SizedBox(width: AppTheme.spacingXs),
            Text(context.l10n.text('Owner dashboard'),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: context.tokens.onPrimary.withValues(alpha: .9))),
          ]),
          const SizedBox(height: AppTheme.spacingSm),
          Text(
            context.l10n.text('Welcome back, {name}', values: {'name': name}),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: context.tokens.onPrimary, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppTheme.spacingXs),
          Text(date,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.tokens.onPrimary.withValues(alpha: .82))),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.locale,
  });

  final double width;
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final String locale;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color),
                const SizedBox(height: AppTheme.spacingSm),
                Text(NumberFormat.decimalPattern(locale).format(value),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: context.tokens.onSurface,
                          fontWeight: FontWeight.w700,
                        )),
                const SizedBox(height: 2),
                Text(context.l10n.text(label),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.tokens.onSurfaceMuted,
                        )),
              ],
            ),
          ),
        ),
      );
}

class _AccountBreakdown extends StatelessWidget {
  const _AccountBreakdown({required this.summary, required this.locale});
  final OwnerDashboardSummary summary;
  final String locale;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.text('Account activity'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTheme.spacingMd),
              _AccountBar(
                label: 'Trainers',
                active: summary.activeTrainers,
                total: summary.totalTrainers,
                locale: locale,
              ),
              const SizedBox(height: AppTheme.spacingMd),
              _AccountBar(
                label: 'Trainees',
                active: summary.activeTrainees,
                total: summary.totalTrainees,
                locale: locale,
              ),
              const SizedBox(height: AppTheme.spacingMd),
              Row(children: [
                Icon(Icons.pause_circle_outline,
                    size: 18, color: context.tokens.warning),
                const SizedBox(width: AppTheme.spacingXs),
                Expanded(child: Text(context.l10n.text('Inactive accounts'))),
                Text(NumberFormat.decimalPattern(locale)
                    .format(summary.inactiveAccounts)),
              ]),
            ],
          ),
        ),
      );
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
    final ratio = total == 0 ? 0.0 : (active / total).clamp(0.0, 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(context.l10n.text(label))),
        Text(context.l10n.text('{active} of {total}', values: {
          'active': NumberFormat.decimalPattern(locale).format(active),
          'total': NumberFormat.decimalPattern(locale).format(total),
        })),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          minHeight: 9,
          value: ratio,
          backgroundColor: context.tokens.outline.withValues(alpha: .35),
          color: context.tokens.success,
        ),
      ),
    ]);
  }
}

class _SubscriptionSummary extends StatelessWidget {
  const _SubscriptionSummary({required this.summary, required this.locale});
  final OwnerDashboardSummary summary;
  final String locale;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.l10n.text('Subscriptions'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTheme.spacingSm),
            _SubscriptionLine(
                label: 'Active subscriptions',
                value: summary.activeSubscriptions,
                icon: Icons.check_circle_outline,
                color: context.tokens.success,
                locale: locale),
            _SubscriptionLine(
                label: 'Paused subscriptions',
                value: summary.pausedSubscriptions,
                icon: Icons.pause_circle_outline,
                color: context.tokens.warning,
                locale: locale),
            _SubscriptionLine(
                label: 'Expired subscriptions',
                value: summary.expiredSubscriptions,
                icon: Icons.event_busy_outlined,
                color: context.tokens.error,
                locale: locale),
            const Divider(height: AppTheme.spacingLg),
            _SubscriptionLine(
                label: 'Ending in the next 7 days',
                value: summary.expiringSoon,
                icon: Icons.schedule_outlined,
                color: context.tokens.primary,
                locale: locale),
          ]),
        ),
      );
}

class _SubscriptionLine extends StatelessWidget {
  const _SubscriptionLine({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.locale,
  });
  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final String locale;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingXs),
        child: Row(children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: AppTheme.spacingSm),
          Expanded(child: Text(context.l10n.text(label))),
          Text(NumberFormat.decimalPattern(locale).format(value),
              style: Theme.of(context).textTheme.titleSmall),
        ]),
      );
}

class _RecentRegistrations extends StatelessWidget {
  const _RecentRegistrations({required this.items, required this.locale});
  final List<OwnerRecentRegistration> items;
  final String locale;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.l10n.text('Recent registrations'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTheme.spacingSm),
            if (items.isEmpty)
              Text(context.l10n.text('No recent registrations.'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.tokens.onSurfaceMuted,
                      ))
            else
              for (final item in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: UserAvatar(
                    name: item.name.isEmpty
                        ? context.l10n.text('GymGenie member')
                        : item.name,
                    imageUrl: item.avatarUrl,
                    radius: 20,
                    backgroundColor:
                        context.tokens.primary.withValues(alpha: .12),
                    foregroundColor: context.tokens.primary,
                  ),
                  title: Text(item.name.isEmpty
                      ? context.l10n.text('GymGenie member')
                      : item.name),
                  subtitle: Text(context.l10n.text(item.role == 'trainer'
                      ? 'Trainer registered'
                      : 'Trainee registered')),
                  trailing: item.createdAt == null
                      ? null
                      : Text(DateFormat.yMMMd(locale).format(item.createdAt!)),
                ),
          ]),
        ),
      );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onSelect});
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.l10n.text('Quick actions'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTheme.spacingSm),
            Wrap(
                spacing: AppTheme.spacingSm,
                runSpacing: AppTheme.spacingSm,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => onSelect(1),
                    icon: const Icon(Icons.sports_outlined),
                    label: Text(context.l10n.text('Manage trainers')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => onSelect(2),
                    icon: const Icon(Icons.groups_outlined),
                    label: Text(context.l10n.text('Manage trainees')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => onSelect(3),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(context.l10n.text('Open conversations')),
                  ),
                ]),
          ]),
        ),
      );
}

class _OverviewError extends StatelessWidget {
  const _OverviewError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_outlined,
                size: 42, color: context.tokens.onSurfaceMuted),
            const SizedBox(height: AppTheme.spacingSm),
            Text(context.l10n.text('Overview could not be loaded.'),
                textAlign: TextAlign.center),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.text('Try again')),
            ),
          ]),
        ),
      );
}
