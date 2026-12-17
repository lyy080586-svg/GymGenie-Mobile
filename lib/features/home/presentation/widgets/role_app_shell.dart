import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/features/people/presentation/pages/people_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Selected segment (`'trainee'` or `'trainer'`) on the Owner People tab,
/// reset whenever the authenticated user changes.
final ownerPeopleSegmentProvider = StateProvider<String>((ref) {
  watchSessionUserId(ref);
  return 'trainee';
});

class RoleTabSpec {
  const RoleTabSpec({
    required this.labelKey,
    required this.icon,
    required this.selectedIcon,
  });

  final String labelKey;
  final IconData icon;
  final IconData selectedIcon;
}

/// Shared role shell wrapping `StatefulNavigationShell` so each tab preserves
/// its widget state and Settings/Profile opens from the app bar.
class RoleAppShell extends ConsumerWidget {
  const RoleAppShell({
    required this.navigationShell,
    required this.tabs,
    this.currentPath = '',
    super.key,
  });

  final StatefulNavigationShell navigationShell;
  final List<RoleTabSpec> tabs;
  final String currentPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    return profileAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => AccessBlockedScaffold(
        error: error,
        onSignOut: () => ref.read(authNotifierProvider.notifier).signOut(),
        onRetry: () => ref.invalidate(currentProfileProvider),
      ),
      data: (_) {
        final l10n = context.l10n;
        final currentIndex =
            navigationShell.currentIndex.clamp(0, tabs.length - 1);
        final currentTab = tabs[currentIndex];
        final hideShellAppBar = currentPath == AppRoutes.trainerTrainees ||
            currentPath.startsWith('${AppRoutes.trainerTrainees}/');

        return Scaffold(
          appBar: hideShellAppBar
              ? null
              : AppBar(
                  title: Text(l10n.text(currentTab.labelKey)),
                  actions: [
                    IconButton(
                      tooltip: l10n.text('Settings'),
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => context.navPush(AppRoutes.settings),
                    ),
                    SizedBox(width: context.tokens.spacingSm),
                  ],
                ),
          body: SafeArea(top: !hideShellAppBar, child: navigationShell),
          bottomNavigationBar: NavigationBar(
            selectedIndex: currentIndex,
            onDestinationSelected: (index) => navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            ),
            destinations: [
              for (final tab in tabs)
                NavigationDestination(
                  icon: Icon(tab.icon),
                  selectedIcon: Icon(tab.selectedIcon),
                  label: l10n.text(tab.labelKey),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Root tab scaffold used by shell branches that push nested routes with their
/// own [AppBar] (such as `/trainer/trainees` -> `/trainer/trainees/:traineeId`).
/// Keeping the AppBar inside the branch's root route prevents the underlying
/// list viewport from resizing when a child route is pushed or popped.
class RoleBranchRootScaffold extends StatelessWidget {
  const RoleBranchRootScaffold({
    required this.titleKey,
    required this.body,
    super.key,
  });

  final String titleKey;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.text(titleKey)),
        actions: [
          IconButton(
            tooltip: l10n.text('Settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.navPush(AppRoutes.settings),
          ),
          SizedBox(width: context.tokens.spacingSm),
        ],
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}

/// Gate page rendered at `/home` while `currentProfileProvider` is loading or
/// when an authenticated user's profile is deactivated/unavailable.
class HomeRoleGatePage extends ConsumerWidget {
  const HomeRoleGatePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    return profileAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => AccessBlockedScaffold(
        error: error,
        onSignOut: () => ref.read(authNotifierProvider.notifier).signOut(),
        onRetry: () => ref.invalidate(currentProfileProvider),
      ),
      data: (_) => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

/// Standardized access-blocked screen preserving `'Sign out'` and `'Try again'`
/// actions from Phase 1.
class AccessBlockedScaffold extends StatelessWidget {
  const AccessBlockedScaffold({
    required this.error,
    required this.onSignOut,
    required this.onRetry,
    super.key,
  });

  final Object error;
  final VoidCallback onSignOut;
  final VoidCallback onRetry;

  String _message() {
    if (error is AuthException) return (error as AuthException).message;
    return 'Your GymGenie profile could not be loaded right now.';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    return GgScaffold(
      showAppBar: false,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingLg),
            child: GgErrorState(
              title: l10n.text('Access unavailable'),
              message: l10n.error(_message()),
              actionLabel: l10n.text('Try again'),
              onRetry: onRetry,
              secondaryActionLabel: l10n.text('Sign out'),
              onSecondaryAction: onSignOut,
            ),
          ),
        ),
      ),
    );
  }
}

/// Owner `People` tab combining Trainees and Trainers with state preservation.
class OwnerPeopleShellTab extends ConsumerWidget {
  const OwnerPeopleShellTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final selected = ref.watch(ownerPeopleSegmentProvider);
    final index = selected == 'trainer' ? 1 : 0;

    return Column(
      children: [
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            tokens.spacingMd,
            tokens.spacingSm,
            tokens.spacingMd,
            tokens.spacingXs,
          ),
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment<String>(
                value: 'trainee',
                icon: const Icon(Icons.groups_outlined),
                label: Text(l10n.text('Trainees')),
              ),
              ButtonSegment<String>(
                value: 'trainer',
                icon: const Icon(Icons.sports_outlined),
                label: Text(l10n.text('Trainers')),
              ),
            ],
            selected: {selected},
            onSelectionChanged: (values) {
              if (values.isNotEmpty) {
                ref.read(ownerPeopleSegmentProvider.notifier).state =
                    values.first;
              }
            },
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: index,
            children: const [
              PeoplePage(
                key: ValueKey('owner_people_trainees'),
                viewerRole: 'owner',
                personRole: 'trainee',
              ),
              PeoplePage(
                key: ValueKey('owner_people_trainers'),
                viewerRole: 'owner',
                personRole: 'trainer',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Owner `Subscriptions` tab surfacing real subscription counts from
/// [ownerDashboardDataSourceProvider] and direct member selection via [PeoplePage].
class OwnerSubscriptionsShellTab extends ConsumerStatefulWidget {
  const OwnerSubscriptionsShellTab({super.key});

  @override
  ConsumerState<OwnerSubscriptionsShellTab> createState() =>
      _OwnerSubscriptionsShellTabState();
}

class _OwnerSubscriptionsShellTabState
    extends ConsumerState<OwnerSubscriptionsShellTab> {
  late Future<OwnerDashboardSummary> _summaryFuture;

  @override
  void initState() {
    super.initState();
    _summaryFuture = ref.read(ownerDashboardDataSourceProvider).loadSummary();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<OwnerDashboardSummary>(
          future: _summaryFuture,
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const SizedBox.shrink();
            final s = snapshot.data!;
            final fmt = NumberFormat.decimalPattern(locale);
            return Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                tokens.spacingMd,
                tokens.spacingSm,
                tokens.spacingMd,
                tokens.spacingXs,
              ),
              child: GgCard(
                padding: EdgeInsetsDirectional.all(tokens.spacingSmMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text(
                        'Manage member subscriptions by selecting a trainee below.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    SizedBox(height: tokens.spacingSm),
                    Wrap(
                      spacing: tokens.spacingSm,
                      runSpacing: tokens.spacingXs,
                      children: [
                        GgStatusChip(
                          label: '${l10n.text('Active')}: ${fmt.format(s.activeSubscriptions)}',
                          tone: GgStatusTone.success,
                        ),
                        GgStatusChip(
                          label: '${l10n.text('Ending soon')}: ${fmt.format(s.expiringSoon)}',
                          tone: GgStatusTone.warning,
                        ),
                        GgStatusChip(
                          label: '${l10n.text('Paused')}: ${fmt.format(s.pausedSubscriptions)}',
                          tone: GgStatusTone.neutral,
                        ),
                        GgStatusChip(
                          label: '${l10n.text('Expired')}: ${fmt.format(s.expiredSubscriptions)}',
                          tone: GgStatusTone.danger,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const Expanded(
          child: PeoplePage(
            key: ValueKey('owner_subscriptions_trainees'),
            viewerRole: 'owner',
            personRole: 'trainee',
          ),
        ),
      ],
    );
  }
}

/// Honest Progress tab placeholder until Progress Photos is connected in Phase 3.
class TraineeProgressPlaceholderTab extends StatelessWidget {
  const TraineeProgressPlaceholderTab({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.all(tokens.spacingMd),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: GgEmptyState(
            icon: Icons.trending_up_rounded,
            title: l10n.text('Progress tracking is coming in the next release.'),
            message: l10n.text(
              'Monthly progress photos will be enabled once privacy checks are completed.',
            ),
          ),
        ),
      ),
    );
  }
}

/// Helper to resolve a display name from a loaded profile map.
String displayNameFromProfile(
  Map<String, dynamic>? profile,
  AppLocalizations l10n,
) {
  final name = (profile?['full_name'] as String?)?.trim();
  if (name != null && name.isNotEmpty) return name;
  final email = profile?['email'] as String? ?? '';
  if (email.contains('@')) return email.split('@').first;
  return l10n.text('GymGenie member');
}
