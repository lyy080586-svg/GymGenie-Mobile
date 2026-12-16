import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/people/data/account_status_service.dart';
import 'package:gym_genie/features/owner/presentation/pages/trainee_details_page.dart';
import 'package:gym_genie/features/owner/data/owner_management_service.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_plans_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class PeoplePage extends ConsumerStatefulWidget {
  const PeoplePage({
    required this.viewerRole,
    required this.personRole,
    this.searchDebounceDuration = const Duration(milliseconds: 250),
    super.key,
  });

  final String viewerRole;
  final String personRole;
  final Duration searchDebounceDuration;

  @override
  ConsumerState<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends ConsumerState<PeoplePage> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _searchDebounce;
  late Future<List<Map<String, dynamic>>> _peopleFuture;
  String _query = '';
  String _statusFilter = 'all';
  final Set<String> _statusUpdatingIds = {};
  final Set<String> _trainerEditingIds = {};

  @override
  void initState() {
    super.initState();
    _peopleFuture = _loadPeople();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final normalized = value.trim().toLowerCase();
    if (widget.searchDebounceDuration <= Duration.zero) {
      setState(() => _query = normalized);
      return;
    }
    _searchDebounce = Timer(widget.searchDebounceDuration, () {
      if (!mounted) return;
      setState(() => _query = normalized);
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<List<Map<String, dynamic>>> _loadPeople() async {
    final client = ref.read(supabaseClientProvider);
    final user = client.auth.currentUser;
    if (user == null || user.isAnonymous) {
      throw const AuthException('Sign in to view gym members.');
    }

    if (widget.viewerRole == 'trainer') {
      // Resolve IDs from the active assignment table first. The profiles query
      // is consequently restricted to the trainees assigned to this trainer.
      final assignmentRows = await client
          .from('trainer_assignments')
          .select('trainee_id')
          .eq('trainer_id', user.id)
          .eq('is_active', true);
      final ids = (assignmentRows as List)
          .map((row) => row['trainee_id'] as String)
          .toSet()
          .toList();
      if (ids.isEmpty) return const [];
      final rows = await client
          .from('profiles')
          .select('id, full_name, email, avatar_url, is_active')
          .inFilter('id', ids)
          .order('full_name')
          .range(0, 49);
      final people = List<Map<String, dynamic>>.from(rows);

      // Optional batched active-plan badges: exactly one query per plan type
      // for all listed trainees (zero N+1).
      final listedIds = people
          .map((row) => row['id'] as String?)
          .whereType<String>()
          .toList(growable: false);
      if (listedIds.isNotEmpty) {
        try {
          final planFlags = await ref
              .read(trainerPlanServiceProvider)
              .activePlanTraineeIds(listedIds);
          for (final person in people) {
            final id = person['id'] as String?;
            if (id == null) continue;
            person['has_active_workout_plan'] =
                planFlags.workoutTraineeIds.contains(id);
            person['has_active_nutrition_plan'] =
                planFlags.nutritionTraineeIds.contains(id);
          }
        } catch (_) {
          // Non-critical indicator; keep the trainees list functional.
        }
      }

      return people;
    }

    if (widget.viewerRole != 'owner') {
      throw const AuthException(
          'You do not have permission to view this list.');
    }

    final rows = await client
        .from('profiles')
        .select(
            'id, full_name, email, phone, avatar_url, is_active, created_at')
        .eq('role', widget.personRole)
        .order('full_name')
        .range(0, 49);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _reload() async {
    setState(() => _peopleFuture = _loadPeople());
    await _peopleFuture;
  }

  String? _validatePhone(String? value) {
    final normalized = value?.trim() ?? '';
    if (normalized.isEmpty) return null;
    final digits = normalized.runes.where((rune) =>
        (rune >= 0x30 && rune <= 0x39) ||
        (rune >= 0x660 && rune <= 0x669) ||
        (rune >= 0x6f0 && rune <= 0x6f9));
    if (normalized.length <= 30 &&
        digits.length >= 5 &&
        RegExp(r'^[+0-9\u0660-\u0669\u06f0-\u06f9().\-\s]+$')
            .hasMatch(normalized)) {
      return null;
    }
    return context.l10n.text('Enter a valid phone number.');
  }

  Future<void> _editTrainer(String trainerId) async {
    if (!_trainerEditingIds.add(trainerId)) return;
    if (mounted) setState(() {});
    final service = OwnerManagementService(ref.read(supabaseClientProvider));
    TextEditingController? name;
    TextEditingController? phone;
    TextEditingController? specialization;
    TextEditingController? bio;
    try {
      final profile = await service.getTrainerForEdit(trainerId);
      if (!mounted) return;
      final nameController = TextEditingController(
        text: profile['full_name'] as String? ?? '',
      );
      final phoneController = TextEditingController(
        text: profile['phone'] as String? ?? '',
      );
      final specializationController = TextEditingController(
        text: profile['specialization'] as String? ?? '',
      );
      final bioController = TextEditingController(
        text: profile['bio'] as String? ?? '',
      );
      name = nameController;
      phone = phoneController;
      specialization = specializationController;
      bio = bioController;
      await _showTrainerEditDialog(
        trainerId: trainerId,
        service: service,
        originalProfile: profile,
        name: nameController,
        phone: phoneController,
        specialization: specializationController,
        bio: bioController,
      );
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.error(failure.toString()))),
        );
      }
    } finally {
      name?.dispose();
      phone?.dispose();
      specialization?.dispose();
      bio?.dispose();
      _trainerEditingIds.remove(trainerId);
      if (mounted) setState(() {});
    }
  }

  Future<void> _showTrainerEditDialog({
    required String trainerId,
    required OwnerManagementService service,
    required Map<String, dynamic> originalProfile,
    required TextEditingController name,
    required TextEditingController phone,
    required TextEditingController specialization,
    required TextEditingController bio,
  }) async {
    final formKey = GlobalKey<FormState>();
    var saving = false;
    String? error;
    final saved = await showDialog<bool>(
      barrierDismissible: false,
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(context.l10n.text('Edit trainer information')),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                        labelText: context.l10n.text('Full name')),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? context.l10n.text('Enter the trainer name.')
                        : value.trim().length > 120
                            ? context.l10n.text('Name is too long.')
                            : null,
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  TextFormField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                        labelText: context.l10n.text('Phone (optional)')),
                    validator: _validatePhone,
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  TextFormField(
                    controller: specialization,
                    decoration: InputDecoration(
                        labelText: context.l10n.text('Specialization')),
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  TextFormField(
                    controller: bio,
                    minLines: 2,
                    maxLines: 4,
                    decoration:
                        InputDecoration(labelText: context.l10n.text('Bio')),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: AppTheme.spacingSm),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(context.l10n.error(error!),
                          style: TextStyle(color: context.tokens.error)),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  saving ? null : () => Navigator.pop(dialogContext, false),
              child: Text(context.l10n.text('Cancel')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await service.updateTrainerProfile(
                          trainerId: trainerId,
                          originalProfile: originalProfile,
                          fullName: name.text,
                          phone: phone.text,
                          specialization: specialization.text,
                          bio: bio.text,
                        );
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext, true);
                        }
                      } catch (failure) {
                        try {
                          await _reload();
                        } catch (_) {}
                        setDialogState(() {
                          saving = false;
                          error = failure.toString();
                        });
                      }
                    },
              child: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(context.l10n.text('Save')),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(context.l10n.text('Profile information updated.'))),
        );
      }
    }
  }

  Future<void> _changeAccountStatus(Map<String, dynamic> person) async {
    if (widget.viewerRole != 'owner' ||
        !const {'trainer', 'trainee'}.contains(widget.personRole)) {
      return;
    }
    final id = person['id'] as String?;
    if (id == null || _statusUpdatingIds.contains(id)) return;
    final enable = person['is_active'] != true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n
            .text(enable ? 'Reactivate account?' : 'Deactivate account?')),
        content: Text(context.l10n.text(
          enable
              ? 'This will restore access for {name}.'
              : '{name} will lose access to GymGenie.',
          values: {'name': person['full_name'] ?? 'This member'},
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child:
                Text(context.l10n.text(enable ? 'Reactivate' : 'Deactivate')),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;

    setState(() => _statusUpdatingIds.add(id));
    try {
      final result = await AccountStatusService(
        ref.read(supabaseClientProvider),
      ).setActive(profileId: id, isActive: enable);
      if (!mounted) return;
      if (result.confirmed) {
        final currentPeople = await _peopleFuture;
        final updatedPeople = currentPeople.map((entry) {
          if (entry['id'] != id) return entry;
          return {...entry, 'is_active': enable};
        }).toList();
        setState(() => _peopleFuture = Future.value(updatedPeople));
        try {
          await _reload();
        } catch (_) {
          if (mounted) {
            setState(() => _peopleFuture = Future.value(updatedPeople));
          }
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(context.l10n.text(
                    enable ? 'Account reactivated.' : 'Account deactivated.'))),
          );
        }
      } else {
        if (!mounted) return;
        final message = Localizations.localeOf(context).languageCode == 'en' &&
                result.message != null
            ? result.message!
            : switch (result.failure) {
                AccountStatusFailure.authentication =>
                  'Your session has expired. Sign in again before changing account status.',
                AccountStatusFailure.authorization =>
                  'You are not authorized to change this account status.',
                AccountStatusFailure.validation =>
                  'The account status request was rejected. Review the account and try again.',
                AccountStatusFailure.conflict =>
                  'This account has a conflicting or unresolved status operation.',
                AccountStatusFailure.network =>
                  'The result could not be confirmed. Refresh the list before trying again.',
                _ =>
                  'The server did not confirm the status change. Refresh the list before trying again.',
              };
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.l10n.text(message))));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.l10n.text(
                'The result could not be confirmed. Refresh the list before trying again.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _statusUpdatingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.spacingMd,
            AppTheme.spacingSm,
            AppTheme.spacingMd,
            0,
          ),
          child: Align(
            alignment: AlignmentDirectional.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: ValueKey(
                        'people-search-${widget.viewerRole}-${widget.personRole}',
                      ),
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: context.l10n.text('Search by name or email'),
                        suffixIcon: _searchController.text.isNotEmpty ||
                                _query.isNotEmpty
                            ? IconButton(
                                tooltip: context.l10n.text('Clear'),
                                icon: const Icon(Icons.close_rounded),
                                onPressed: _clearSearch,
                              )
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (widget.viewerRole == 'owner')
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.spacingMd,
              AppTheme.spacingXs,
              AppTheme.spacingMd,
              0,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                spacing: AppTheme.spacingXs,
                children: [
                  for (final filter in const ['all', 'active', 'inactive'])
                    ChoiceChip(
                      label: Text(context.l10n.text(switch (filter) {
                        'active' => 'Active',
                        'inactive' => 'Inactive',
                        _ => 'All',
                      })),
                      selected: _statusFilter == filter,
                      onSelected: (_) => setState(() => _statusFilter = filter),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _peopleFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppTheme.spacingLg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 40),
                        const SizedBox(height: 12),
                        Text(context.l10n.text('Could not load this list.')),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh),
                          label: Text(context.l10n.text('Try again')),
                        ),
                      ],
                    ),
                  ),
                );
              }
              final allPeople = snapshot.data ?? const [];
              final people = allPeople.where((person) {
                final name =
                    (person['full_name'] as String? ?? '').toLowerCase();
                final email = (person['email'] as String? ?? '').toLowerCase();
                final matchesSearch = _query.isEmpty ||
                    name.contains(_query) ||
                    email.contains(_query);
                final active = person['is_active'] == true;
                final matchesStatus = _statusFilter == 'all' ||
                    (_statusFilter == 'active' && active) ||
                    (_statusFilter == 'inactive' && !active);
                return matchesSearch && matchesStatus;
              }).toList();
              if (people.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppTheme.spacingLg),
                    child: Text(
                      allPeople.isEmpty
                          ? (widget.viewerRole == 'trainer'
                              ? context.l10n
                                  .text('No trainees are assigned to you yet.')
                              : context.l10n.text(
                                  'No {role}s found.',
                                  values: {
                                    'role': context.l10n.text(
                                      widget.personRole == 'trainer'
                                          ? 'Trainers'
                                          : 'Trainees',
                                    ),
                                  },
                                ))
                          : context.l10n.text('No matches found.'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                );
              }
              return RefreshIndicator(
                onRefresh: _reload,
                child: ListView.separated(
                  key: PageStorageKey<String>(
                    'people-list-${widget.viewerRole}-${widget.personRole}',
                  ),
                  controller: _scrollController,
                  padding: const EdgeInsets.all(AppTheme.spacingMd),
                  itemCount: people.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final person = people[index];
                    final isActive = person['is_active'] == true;
                    final hasActiveWorkout =
                        person['has_active_workout_plan'] == true;
                    final hasActiveNutrition =
                        person['has_active_nutrition_plan'] == true;
                    final name =
                        person['full_name'] as String? ?? 'GymGenie member';
                    final email = person['email'] as String? ?? '';
                    return Align(
                      alignment: AlignmentDirectional.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 840),
                        child: Card(
                          child: ListTile(
                            leading: UserAvatar(
                              name: name,
                              imageUrl: person['avatar_url'] as String?,
                              radius: 20,
                              backgroundColor: context.tokens.primary
                                  .withValues(alpha: .12),
                              foregroundColor: context.tokens.primary,
                            ),
                            title: Text(name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (email.isNotEmpty)
                                  Text(
                                    email,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                if (widget.viewerRole == 'trainer' &&
                                    (hasActiveWorkout ||
                                        hasActiveNutrition)) ...[
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (hasActiveWorkout)
                                        _PlanPresenceBadge(
                                          icon: Icons.fitness_center_rounded,
                                          label: context.l10n
                                              .text('Active workout'),
                                          backgroundColor:
                                              context.tokens.primaryContainer,
                                          foregroundColor:
                                              context.tokens.onPrimaryContainer,
                                        ),
                                      if (hasActiveNutrition)
                                        _PlanPresenceBadge(
                                          icon: Icons.restaurant_rounded,
                                          label: context.l10n
                                              .text('Active nutrition'),
                                          backgroundColor:
                                              context.tokens.successContainer,
                                          foregroundColor:
                                              context.tokens.onSuccessContainer,
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                        trailing: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Chip(
                              avatar: Icon(
                                isActive
                                    ? Icons.check_circle
                                    : Icons.pause_circle,
                                size: 16,
                              ),
                              label: Text(context.l10n
                                  .text(isActive ? 'Active' : 'Inactive')),
                            ),
                            if (widget.viewerRole == 'owner')
                              if (widget.personRole == 'trainer')
                                IconButton(
                                  tooltip:
                                      context.l10n.text('Edit information'),
                                  onPressed: _trainerEditingIds
                                          .contains(person['id'])
                                      ? null
                                      : () =>
                                          _editTrainer(person['id'] as String),
                                  icon:
                                      _trainerEditingIds.contains(person['id'])
                                          ? const SizedBox.square(
                                              dimension: 18,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            )
                                          : const Icon(Icons.edit_outlined),
                                ),
                            if (widget.viewerRole == 'owner')
                              IconButton(
                                tooltip: context.l10n.text(isActive
                                    ? 'Deactivate account'
                                    : 'Reactivate account'),
                                onPressed:
                                    _statusUpdatingIds.contains(person['id'])
                                        ? null
                                        : () => _changeAccountStatus(person),
                                icon: _statusUpdatingIds.contains(person['id'])
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : Icon(isActive
                                        ? Icons.pause_circle_outline
                                        : Icons.play_circle_outline),
                              ),
                          ],
                        ),
                        onTap: widget.viewerRole == 'owner' &&
                                widget.personRole == 'trainee'
                            ? () async {
                                await Navigator.of(
                                  context,
                                  rootNavigator: true,
                                ).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => TraineeDetailsPage(
                                      traineeId: person['id'] as String,
                                    ),
                                  ),
                                );
                                if (mounted) await _reload();
                              }
                            : widget.viewerRole == 'owner' &&
                                    widget.personRole == 'trainer'
                                ? () => _editTrainer(person['id'] as String)
                                : widget.viewerRole == 'trainer' &&
                                        widget.personRole == 'trainee'
                                    ? () {
                                        final traineeId =
                                            person['id'] as String?;
                                        if (traineeId == null ||
                                            traineeId.isEmpty) {
                                          return;
                                        }
                                        final router =
                                            GoRouter.maybeOf(context);
                                        if (router != null) {
                                          router.push(
                                            AppRoutes.trainerTraineeDetailPath(
                                              traineeId,
                                            ),
                                            extra: person,
                                          );
                                        } else {
                                          Navigator.of(context).push<void>(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  TrainerTraineeRoutePage(
                                                traineeId: traineeId,
                                                initialTrainee: person,
                                                showSettingsAction: false,
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    : null,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PlanPresenceBadge extends StatelessWidget {
  const _PlanPresenceBadge({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foregroundColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: foregroundColor,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
