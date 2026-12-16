import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/people/presentation/pages/people_page.dart';
import 'package:gym_genie/features/chat/presentation/pages/chat_page.dart';
import 'package:gym_genie/features/owner/presentation/pages/owner_overview_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_performance_page.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.title, this.description);
  final String label;
  final IconData icon;
  final String title;
  final String description;
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);
    return profile.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => _AccessBlocked(
        message: _profileErrorMessage(error),
        onSignOut: () => ref.read(authNotifierProvider.notifier).signOut(),
        onRetry: () => ref.invalidate(currentProfileProvider),
      ),
      data: (user) => _buildShell(context, user),
    );
  }

  Widget _buildShell(BuildContext context, Map<String, dynamic> profile) {
    final role = profile['role'] as String;
    final destinations = _destinationsFor(role, context.l10n);
    final index = _selectedIndex.clamp(0, destinations.length - 1);
    final destination = destinations[index];
    final name = (profile['full_name'] as String?)?.trim();
    final email = profile['email'] as String? ?? '';
    final displayName = (name == null || name.isEmpty)
        ? (email.contains('@')
            ? email.split('@').first
            : context.l10n.text('GymGenie member'))
        : name;

    return Scaffold(
      appBar: AppBar(
        title: Text(destination.label),
        actions: [
          IconButton(
            tooltip: context.l10n.text('Settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.settings),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: index,
          children: [
            for (var i = 0; i < destinations.length; i++)
              if (i == index)
                _RoleDestinationPage(
                  role: role,
                  index: i,
                  destination: destinations[i],
                  displayName: displayName,
                  onSelect: (next) => setState(() => _selectedIndex = next),
                )
              else
                const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) =>
            setState(() => _selectedIndex = value),
        destinations: [
          for (final item in destinations)
            NavigationDestination(
              icon: Icon(item.icon),
              label: item.label,
            ),
        ],
      ),
    );
  }
}

List<_Destination> _destinationsFor(String role, AppLocalizations l10n) {
  final source = switch (role) {
    'owner' => const [
        _Destination('Overview', Icons.space_dashboard_outlined, 'Gym overview',
            'Manage your gym from one place.'),
        _Destination('Trainers', Icons.sports_outlined, 'Trainer management',
            'Search and manage the trainers at your gym.'),
        _Destination('Trainees', Icons.groups_outlined, 'Trainee management',
            'Manage trainee accounts and trainer assignments.'),
        _Destination('Chat', Icons.chat_bubble_outline, 'Conversations',
            'Keep up with your gym team.'),
      ],
    'trainer' => const [
        _Destination(
            'Overview',
            Icons.space_dashboard_outlined,
            'Your coaching day',
            'Keep your assigned trainees and plans in view.'),
        _Destination('Trainees', Icons.groups_outlined, 'My trainees',
            'Review the trainees assigned to you.'),
        _Destination('Reports', Icons.bar_chart_outlined, 'Performance Monitoring',
            'Track trainee workout adherence, sets, reps, and recent session logs.'),
        _Destination('Chat', Icons.chat_bubble_outline, 'Conversations',
            'Talk with your trainees and gym owner.'),
      ],
    _ => const [
        _Destination('Home', Icons.home_outlined, 'Your fitness',
            'Your training, nutrition, and progress belong here.'),
        _Destination('Workouts', Icons.fitness_center, 'Workout library',
            'Explore the exercise library while your assigned plan loads.'),
        _Destination('Nutrition', Icons.restaurant_outlined, 'Nutrition',
            'Your assigned nutrition plan and meal tracking.'),
        _Destination('Progress', Icons.trending_up, 'Your progress',
            'Review your training progress and monthly photos.'),
        _Destination('Chat', Icons.chat_bubble_outline, 'Conversations',
            'Keep up with your training groups.'),
      ],
  };
  return source
      .map((item) => _Destination(l10n.text(item.label), item.icon,
          l10n.text(item.title), l10n.text(item.description)))
      .toList();
}

class _RoleDestinationPage extends StatelessWidget {
  const _RoleDestinationPage({
    required this.role,
    required this.index,
    required this.destination,
    required this.displayName,
    required this.onSelect,
  });

  final String role;
  final int index;
  final _Destination destination;
  final String displayName;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final isOverview = index == 0;
    final isWorkoutLibrary = role == 'trainee' && index == 1;
    final peopleRole = role == 'owner' && index == 1
        ? 'trainer'
        : ((role == 'owner' && index == 2) || (role == 'trainer' && index == 1))
            ? 'trainee'
            : null;
    if (peopleRole != null) {
      return PeoplePage(viewerRole: role, personRole: peopleRole);
    }
    if (role == 'owner' && isOverview) {
      return OwnerOverviewPage(
        displayName: displayName,
        onSelect: onSelect,
      );
    }
    if (role == 'trainer' && index == 2) return const TrainerPerformancePage();
    if (role == 'trainee' && index <= 2) {
      return TraineeFoundationPage(section: index);
    }
    if ((role == 'owner' || role == 'trainer') && index == 3) {
      return ChatPage(role: role);
    }
    if (role == 'trainee' && index == 4) return const ChatPage(role: 'trainee');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isOverview) ...[
            Text(
                context.l10n.text('Welcome back, {name}',
                    values: {'name': displayName}),
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppTheme.spacingSm),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            decoration: BoxDecoration(
              color: context.tokens.surface,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: Border.all(color: context.tokens.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(destination.icon, color: context.tokens.primary, size: 28),
                const SizedBox(height: AppTheme.spacingMd),
                Text(destination.title,
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppTheme.spacingXs),
                Text(destination.description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.tokens.onSurfaceMuted,
                        )),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spacingLg),
          if (isWorkoutLibrary) ...[
            Text(context.l10n.text('Explore exercises'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTheme.spacingSm),
            for (final group in AppConstants.muscleGroups)
              Card(
                margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
                child: ListTile(
                  leading: const Icon(Icons.fitness_center_outlined),
                  title: Text(context.l10n.text(_titleCase(group))),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.exerciseList,
                    arguments: group,
                  ),
                ),
              ),
          ] else if (isOverview) ...[
            Text(context.l10n.text('Quick access'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppTheme.spacingSm),
            _QuickAccess(role: role, onSelect: onSelect),
          ] else ...[
            _ModuleUnavailable(role: role, section: destination.label),
          ],
        ],
      ),
    );
  }
}

class _QuickAccess extends StatelessWidget {
  const _QuickAccess({required this.role, required this.onSelect});
  final String role;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final labels = role == 'owner'
        ? ['Trainers', 'Trainees', 'Chat']
            .map((v) => context.l10n.text(v))
            .toList()
        : role == 'trainer'
            ? ['Trainees', 'Reports', 'Chat']
                .map((v) => context.l10n.text(v))
                .toList()
            : ['Workouts', 'Nutrition', 'Progress']
                .map((v) => context.l10n.text(v))
                .toList();
    return Wrap(
      spacing: AppTheme.spacingSm,
      runSpacing: AppTheme.spacingSm,
      children: [
        for (var i = 0; i < labels.length; i++)
          ActionChip(
            avatar: const Icon(Icons.arrow_forward, size: 16),
            label: Text(labels[i]),
            onPressed: () => onSelect(i + 1),
          ),
      ],
    );
  }
}

class _ModuleUnavailable extends StatelessWidget {
  const _ModuleUnavailable({required this.role, required this.section});
  final String role;
  final String section;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingXl),
          child: Column(
            children: [
              Icon(Icons.pending_outlined,
                  size: 42, color: context.tokens.onSurfaceMuted),
              const SizedBox(height: AppTheme.spacingSm),
              Text(
                  context.l10n.text('{section} is not available yet',
                      values: {'section': section}),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTheme.spacingXs),
              Text(
                context.l10n.text(
                    'This section needs its verified GymGenie data workflow before it can be used.'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.tokens.onSurfaceMuted,
                    ),
              ),
            ],
          ),
        ),
      );
}

class _AccessBlocked extends StatelessWidget {
  const _AccessBlocked({
    required this.message,
    required this.onSignOut,
    required this.onRetry,
  });
  final String message;
  final VoidCallback onSignOut;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 44, color: context.tokens.error),
                const SizedBox(height: AppTheme.spacingMd),
                Text(context.l10n.text('Access unavailable'),
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppTheme.spacingSm),
                Text(context.l10n.error(message), textAlign: TextAlign.center),
                const SizedBox(height: AppTheme.spacingMd),
                FilledButton(
                    onPressed: onRetry,
                    child: Text(context.l10n.text('Try again'))),
                TextButton(
                    onPressed: onSignOut,
                    child: Text(context.l10n.text('Sign out'))),
              ],
            ),
          ),
        ),
      );
}

String _profileErrorMessage(Object error) {
  final message = error.toString();
  if (message.contains('inactive')) {
    return 'This account is inactive. Contact the gym owner for help.';
  }
  if (message.contains('unsupported role')) {
    return 'Your account role is not recognized. Contact the gym owner.';
  }
  if (message.contains('could not be found')) {
    return 'No GymGenie profile is linked to this account.';
  }
  if (message.contains('GymGenie account is required')) {
    return 'Sign in with an account created by your gym owner.';
  }
  return 'We could not load your account. Check your connection and try again.';
}

String _titleCase(String value) => value
    .split('_')
    .map((word) =>
        word.isEmpty ? word : '${word[0].toUpperCase()}${word.substring(1)}')
    .join(' ');
