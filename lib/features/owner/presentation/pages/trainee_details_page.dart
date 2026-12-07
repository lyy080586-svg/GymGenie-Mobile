import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/owner/data/owner_management_service.dart';
import 'package:gym_genie/features/people/data/account_status_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TraineeDetailsPage extends ConsumerStatefulWidget {
  const TraineeDetailsPage({required this.traineeId, super.key});
  final String traineeId;

  @override
  ConsumerState<TraineeDetailsPage> createState() => _TraineeDetailsPageState();
}

class _TraineeDetailsPageState extends ConsumerState<TraineeDetailsPage> {
  late Future<Map<String, dynamic>> _details;
  bool _statusUpdating = false;
  bool _profileUpdating = false;

  OwnerManagementService get _service =>
      OwnerManagementService(ref.read(supabaseClientProvider));

  @override
  void initState() {
    super.initState();
    _details = _service.getTrainee(widget.traineeId);
  }

  Future<void> _reload() async {
    setState(() => _details = _service.getTrainee(widget.traineeId));
    await _details;
  }

  Future<void> _runAction(
      Future<SubscriptionActionResult> Function() action) async {
    try {
      final result = await action();
      if (!mounted) return;
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.warning == null
              ? context.l10n.text(result.confirmed
                  ? 'Subscription updated.'
                  : 'The change was not confirmed.')
              : context.l10n.error(result.warning!)),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'The change could not be confirmed. Refresh this page before trying again.'),
        ),
      );
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.text('Keep as is')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _editProfile(Map<String, dynamic> profile) async {
    if (_profileUpdating) return;
    setState(() => _profileUpdating = true);
    final formKey = GlobalKey<FormState>();
    final name =
        TextEditingController(text: profile['full_name'] as String? ?? '');
    final phone =
        TextEditingController(text: profile['phone'] as String? ?? '');
    final dateOfBirth = TextEditingController();
    final height = TextEditingController();
    final weight = TextEditingController();
    final goal = TextEditingController();
    final medicalNotes = TextEditingController();
    try {
      final fields = await _service.getTraineeEditableFields(widget.traineeId);
      name.text = fields['full_name'] as String? ?? '';
      phone.text = fields['phone'] as String? ?? '';
      dateOfBirth.text = fields['date_of_birth'] as String? ?? '';
      height.text = fields['height']?.toString() ?? '';
      weight.text = fields['weight']?.toString() ?? '';
      goal.text = fields['goal'] as String? ?? '';
      medicalNotes.text = fields['medical_notes'] as String? ?? '';
      if (!mounted) return;
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.text('Edit trainee information')),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .65,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                            labelText: context.l10n.text('Full name')),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? context.l10n.text('Enter the trainee name.')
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
                        controller: dateOfBirth,
                        keyboardType: TextInputType.datetime,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: context.l10n.text('Date of birth'),
                          hintText: 'YYYY-MM-DD',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return null;
                          }
                          final date = DateTime.tryParse(value.trim());
                          return date == null || date.isAfter(DateTime.now())
                              ? context.l10n.text('Enter a valid date.')
                              : null;
                        },
                      ),
                      const SizedBox(height: AppTheme.spacingSm),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: height,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                  labelText: context.l10n.text('Height (cm)')),
                              validator: _validatePositiveMeasurement,
                            ),
                          ),
                          const SizedBox(width: AppTheme.spacingSm),
                          Expanded(
                            child: TextFormField(
                              controller: weight,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                  labelText: context.l10n.text('Weight (kg)')),
                              validator: _validatePositiveMeasurement,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spacingSm),
                      TextFormField(
                        controller: goal,
                        decoration: InputDecoration(
                            labelText: context.l10n.text('Goal')),
                      ),
                      const SizedBox(height: AppTheme.spacingSm),
                      TextFormField(
                        controller: medicalNotes,
                        minLines: 2,
                        maxLines: 4,
                        decoration: InputDecoration(
                            labelText: context.l10n.text('Medical notes')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.text('Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(context, true);
                }
              },
              child: Text(context.l10n.text('Save')),
            ),
          ],
        ),
      );
      if (saved == true) {
        try {
          await _service.updateTraineeProfile(
            traineeId: widget.traineeId,
            fullName: name.text,
            phone: phone.text,
            originalFullName: fields['full_name'] as String? ?? '',
            originalPhone: fields['phone'] as String? ?? '',
            dateOfBirth: dateOfBirth.text,
            height: _parseLocalizedMeasurement(height.text),
            weight: _parseLocalizedMeasurement(weight.text),
            goal: goal.text,
            medicalNotes: medicalNotes.text,
            includeTraineeFields: true,
            originalTraineeFields: fields,
          );
          if (!mounted) return;
          await _reload();
          _showSuccess('Profile information updated.');
        } catch (error) {
          try {
            await _reload();
          } catch (_) {}
          rethrow;
        }
      }
    } catch (error) {
      _showMessage(error.toString());
    } finally {
      name.dispose();
      phone.dispose();
      dateOfBirth.dispose();
      height.dispose();
      weight.dispose();
      goal.dispose();
      medicalNotes.dispose();
      if (mounted) setState(() => _profileUpdating = false);
    }
  }

  String? _validatePositiveMeasurement(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = _parseLocalizedMeasurement(value);
    return parsed == null || parsed <= 0 || parsed > 1000
        ? context.l10n.text('Enter a valid measurement.')
        : null;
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

  double? _parseLocalizedMeasurement(String value) {
    final normalized = value
        .trim()
        .replaceAllMapped(
            RegExp('[٠-٩]'),
            (match) => String.fromCharCode(
                match.group(0)!.codeUnitAt(0) - 0x0660 + 0x30))
        .replaceAllMapped(
            RegExp('[۰-۹]'),
            (match) => String.fromCharCode(
                match.group(0)!.codeUnitAt(0) - 0x06f0 + 0x30));
    return normalized.isEmpty ? null : double.tryParse(normalized);
  }

  Future<void> _assignTrainer(Map<String, dynamic> trainee) async {
    try {
      final trainers = await _service.getTrainers();
      if (!mounted) return;
      String? selected =
          (trainee['trainer'] as Map<String, dynamic>?)?['id'] as String?;
      final result = await showDialog<String?>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(context.l10n.text('Assign trainer')),
            content: DropdownButtonFormField<String?>(
              initialValue: selected,
              decoration:
                  InputDecoration(labelText: context.l10n.text('Trainer')),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(context.l10n.text('No trainer assigned')),
                ),
                for (final trainer in trainers)
                  if (trainer['is_active'] == true)
                    DropdownMenuItem<String?>(
                      value: trainer['id'] as String,
                      child: Text(trainer['full_name'] as String? ?? 'Trainer'),
                    ),
              ],
              onChanged: (value) => setDialogState(() => selected = value),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, 'cancel'),
                child: Text(context.l10n.text('Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, selected ?? ''),
                child: Text(context.l10n.text('Save assignment')),
              ),
            ],
          ),
        ),
      );
      if (result == null || result == 'cancel') {
        return;
      }
      if (result.isEmpty) {
        await _service.removeTrainer(traineeId: widget.traineeId);
      } else {
        await _service.assignTrainer(
          traineeId: widget.traineeId,
          trainerId: result,
        );
      }
      await _reload();
    } catch (_) {
      _showMessage(
          'Trainer assignment could not be confirmed. Refresh before retrying.');
    }
  }

  Future<void> _createSubscription() async {
    final today = DateUtils.dateOnly(DateTime.now());
    var start = today;
    var end = DateUtils.addMonthsToMonthDate(today, 1);
    final result =
        await _subscriptionDates(start, end, title: 'Create subscription');
    if (result == null) return;
    try {
      final warning = await _service.createSubscription(
        traineeId: widget.traineeId,
        startDate: result.$1,
        endDate: result.$2,
      );
      await _reload();
      if (warning != null) _showMessage(warning);
    } catch (_) {
      _showMessage(
          'Subscription creation could not be confirmed. Refresh before retrying.');
    }
  }

  Future<(DateTime, DateTime)?> _subscriptionDates(
    DateTime start,
    DateTime end, {
    required String title,
  }) async {
    final value = await showDialog<(DateTime, DateTime)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> pick(bool isStart) async {
            final selected = await showDatePicker(
              context: context,
              initialDate: isStart ? start : end,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (selected == null) return;
            setDialogState(() {
              if (isStart) {
                start = DateUtils.dateOnly(selected);
              } else {
                end = DateUtils.dateOnly(selected);
              }
            });
          }

          return AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () => pick(true),
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text('Start: ${_formatDate(context, start)}'),
                ),
                OutlinedButton.icon(
                  onPressed: () => pick(false),
                  icon: const Icon(Icons.event_outlined),
                  label: Text('End: ${_formatDate(context, end)}'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(context.l10n.text('Cancel')),
              ),
              FilledButton(
                onPressed: end.isBefore(start)
                    ? null
                    : () => Navigator.pop(dialogContext, (start, end)),
                child: Text(context.l10n.text('Save dates')),
              ),
            ],
          );
        },
      ),
    );
    return value;
  }

  Future<void> _renew(Map<String, dynamic> subscription) async {
    final oldEnd =
        DateTime.tryParse(subscription['end_date'] as String? ?? '') ??
            DateTime.now();
    final start = DateUtils.dateOnly(DateTime.now());
    final result = await _subscriptionDates(
      start,
      DateUtils.addMonthsToMonthDate(oldEnd, 1),
      title: 'Renew subscription',
    );
    if (result == null) return;
    await _runAction(() => _service.renewSubscription(subscription, result.$2));
  }

  Future<void> _toggleAccount(Map<String, dynamic> profile) async {
    if (_statusUpdating) return;
    final active = profile['is_active'] == true;
    final accepted = await _confirm(
      active ? 'Deactivate trainee?' : 'Reactivate trainee?',
      active
          ? 'This trainee will lose access to GymGenie.'
          : 'This trainee will regain access to GymGenie.',
      active ? 'Deactivate' : 'Reactivate',
    );
    if (!accepted) return;
    setState(() => _statusUpdating = true);
    try {
      final result = await AccountStatusService(
        ref.read(supabaseClientProvider),
      ).setActive(profileId: widget.traineeId, isActive: !active);
      if (!mounted) return;
      if (result.confirmed) {
        final updatedProfile = {...profile, 'is_active': !active};
        setState(() => _details = Future.value(updatedProfile));
        try {
          await _reload();
        } catch (_) {
          if (mounted) setState(() => _details = Future.value(updatedProfile));
        }
        if (mounted) {
          _showSuccess(
              active ? 'Account deactivated.' : 'Account reactivated.');
        }
      } else {
        final localizedFailure = switch (result.failure) {
          AccountStatusFailure.authentication =>
            'Your session has expired. Sign in again before changing account status.',
          AccountStatusFailure.authorization =>
            'You are not authorized to change this account status.',
          AccountStatusFailure.validation =>
            'The account status request was rejected. Review the account and try again.',
          AccountStatusFailure.conflict =>
            'This account has a conflicting or unresolved status operation.',
          AccountStatusFailure.network =>
            'The result could not be confirmed. Refresh before retrying.',
          _ =>
            'The account status change was not confirmed. Refresh before retrying.',
        };
        _showMessage(
          Localizations.localeOf(context).languageCode == 'en'
              ? result.message ?? localizedFailure
              : localizedFailure,
        );
      }
    } catch (_) {
      _showMessage(
          'The account status change was not confirmed. Refresh before retrying.');
    } finally {
      if (mounted) setState(() => _statusUpdating = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.error(message))));
  }

  void _showSuccess(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.text(message))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.l10n.text('Trainee details'))),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _details,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.l10n
                        .text('Trainee details could not be loaded.')),
                    TextButton.icon(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh),
                      label: Text(context.l10n.text('Try again')),
                    ),
                  ],
                ),
              );
            }
            final profile = snapshot.data!;
            final subscriptions =
                profile['subscriptions'] as List<Map<String, dynamic>>;
            final trainer = profile['trainer'] as Map<String, dynamic>?;
            final active = profile['is_active'] == true;
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppTheme.spacingMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              UserAvatar(
                                name: profile['full_name'] as String? ??
                                    'Trainee',
                                imageUrl: profile['avatar_url'] as String?,
                                radius: 28,
                              ),
                              const SizedBox(width: AppTheme.spacingSm),
                              Expanded(
                                child: Text(
                                  profile['full_name'] as String? ?? 'Trainee',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              Chip(
                                label: Text(context.l10n
                                    .text(active ? 'Active' : 'Inactive')),
                                avatar: Icon(
                                  active
                                      ? Icons.check_circle
                                      : Icons.pause_circle,
                                  size: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.spacingXs),
                          Text(profile['email'] as String? ?? ''),
                          if ((profile['phone'] as String?)?.isNotEmpty == true)
                            Text(profile['phone'] as String),
                          const SizedBox(height: AppTheme.spacingSm),
                          Wrap(
                            spacing: AppTheme.spacingSm,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _profileUpdating
                                    ? null
                                    : () => _editProfile(profile),
                                icon: _profileUpdating
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.edit_outlined),
                                label:
                                    Text(context.l10n.text('Edit information')),
                              ),
                              OutlinedButton.icon(
                                onPressed: _statusUpdating
                                    ? null
                                    : () => _toggleAccount(profile),
                                icon: _statusUpdating
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : Icon(active
                                        ? Icons.pause
                                        : Icons.play_arrow),
                                label: Text(context.l10n.text(
                                    active ? 'Deactivate' : 'Reactivate')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  Card(
                    child: ListTile(
                      leading: trainer == null
                          ? const Icon(Icons.sports_outlined)
                          : UserAvatar(
                              name:
                                  trainer['full_name'] as String? ?? 'Trainer',
                              imageUrl: trainer['avatar_url'] as String?,
                              radius: 20,
                            ),
                      title: Text(context.l10n.text('Assigned trainer')),
                      subtitle: Text(
                        trainer?['full_name'] as String? ??
                            'No trainer assigned',
                      ),
                      trailing: IconButton(
                        tooltip: context.l10n.text('Change trainer assignment'),
                        onPressed: () => _assignTrainer(profile),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingLg),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Subscriptions',
                            style: Theme.of(context).textTheme.titleLarge),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _createSubscription,
                        icon: const Icon(Icons.add),
                        label: Text(context.l10n.text('Add')),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  if (subscriptions.isEmpty)
                    const _EmptySubscriptions()
                  else
                    for (final subscription in subscriptions)
                      _SubscriptionCard(
                        subscription: subscription,
                        history: () => _service.getSubscriptionHistory(
                          subscription['id'] as String,
                        ),
                        onPause: () => _runAction(
                          () => _service.pauseSubscription(subscription),
                        ),
                        onResume: () => _runAction(
                          () => _service.resumeSubscription(subscription),
                        ),
                        onCancel: () async {
                          final accepted = await _confirm(
                            'Cancel subscription?',
                            'The subscription will be marked cancelled and the trainee account deactivated.',
                            'Cancel subscription',
                          );
                          if (accepted) {
                            await _runAction(
                              () => _service.cancelSubscription(subscription),
                            );
                          }
                        },
                        onRenew: () => _renew(subscription),
                      ),
                ],
              ),
            );
          },
        ),
      );
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.subscription,
    required this.history,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    required this.onRenew,
  });

  final Map<String, dynamic> subscription;
  final Future<List<Map<String, dynamic>>> Function() history;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final status = subscription['status'] as String? ?? 'unknown';
    final start = _parseDate(subscription['start_date']);
    final end = _parseDate(subscription['end_date']);
    final remaining = end == null
        ? null
        : end
            .difference(DateUtils.dateOnly(DateTime.now()))
            .inDays
            .clamp(0, 99999);
    final canChange = status == 'active' || status == 'paused';
    return Card(
      margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
      child: ExpansionTile(
        title: Row(
          children: [
            Expanded(
              child: Text(
                _statusLabel(status),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            _StatusChip(status: status),
          ],
        ),
        subtitle: Text(
          'Ends ${end == null ? '—' : MaterialLocalizations.of(context).formatMediumDate(end)}${remaining == null ? '' : ' · $remaining days left'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'Start: ${start == null ? '—' : MaterialLocalizations.of(context).formatMediumDate(start)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: history(),
            builder: (context, snapshot) {
              final entries = snapshot.data ?? const [];
              return Column(
                children: [
                  for (final entry in entries.take(5))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(_statusLabel(
                          entry['action'] as String? ?? 'updated')),
                      subtitle: Text(
                          _formatHistoryDate(context, entry['created_at'])),
                    ),
                  if (snapshot.hasError)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(context.l10n
                          .text('Subscription history is unavailable.')),
                    ),
                ],
              );
            },
          ),
          Wrap(
            spacing: 8,
            children: [
              if (canChange) ...[
                TextButton.icon(
                  onPressed: status == 'paused' ? onResume : onPause,
                  icon:
                      Icon(status == 'paused' ? Icons.play_arrow : Icons.pause),
                  label: Text(status == 'paused' ? 'Resume' : 'Pause'),
                ),
                TextButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(context.l10n.text('Cancel')),
                ),
              ],
              TextButton.icon(
                onPressed: onRenew,
                icon: const Icon(Icons.refresh),
                label: Text(context.l10n.text('Renew')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'active' => context.tokens.success,
      'paused' => context.tokens.warning,
      'cancelled' || 'expired' => context.tokens.onSurfaceMuted,
      _ => context.tokens.outlineStrong,
    };
    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text(_statusLabel(status)),
      side: BorderSide(color: color.withValues(alpha: .35)),
    );
  }
}

class _EmptySubscriptions extends StatelessWidget {
  const _EmptySubscriptions();
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(
            children: [
              const Icon(Icons.event_busy_outlined, size: 38),
              const SizedBox(height: AppTheme.spacingSm),
              Text('No subscriptions yet',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppTheme.spacingXs),
              Text(context.l10n
                  .text('Add a subscription to start this trainee’s plan.')),
            ],
          ),
        ),
      );
}

DateTime? _parseDate(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

String _statusLabel(String value) => switch (value) {
      'active' => 'Active',
      'paused' => 'Paused',
      'expired' => 'Expired',
      'cancelled' => 'Cancelled',
      'created' => 'Created',
      'renewed' => 'Renewed',
      'activated' => 'Resumed',
      'updated' => 'Updated',
      _ => value,
    };

String _formatHistoryDate(BuildContext context, Object? value) {
  final date = _parseDate(value);
  return date == null
      ? '—'
      : MaterialLocalizations.of(context).formatMediumDate(date);
}

String _formatDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);
