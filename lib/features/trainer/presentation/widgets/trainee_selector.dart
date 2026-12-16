/// GymGenie — Shared Trainer Trainee Selector & Monitoring Mode Switcher
library;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/trainer/domain/trainer_monitoring_models.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Shared segmented control letting a trainer switch between Performance
/// Monitoring (`/trainer/reports`) and Progress Photos (`/trainer/progress-photos`).
class TrainerMonitoringSwitcher extends StatelessWidget {
  const TrainerMonitoringSwitcher({
    required this.activeMode,
    required this.onSelectPerformance,
    required this.onSelectProgressPhotos,
    super.key,
  });

  /// `'performance'` or `'photos'`.
  final String activeMode;
  final VoidCallback onSelectPerformance;
  final VoidCallback onSelectProgressPhotos;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<String>(
      key: const ValueKey('trainer-monitoring-switcher'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment<String>(
          value: 'performance',
          icon: const Icon(Icons.bar_chart_rounded, size: 18),
          label: Text(
            l10n.text('Performance'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ButtonSegment<String>(
          value: 'photos',
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: Text(
            l10n.text('Progress Photos'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      selected: {activeMode},
      onSelectionChanged: (values) {
        if (values.isEmpty) return;
        final next = values.first;
        if (next == activeMode) return;
        if (next == 'performance') {
          onSelectPerformance();
        } else {
          onSelectProgressPhotos();
        }
      },
    );
  }
}

/// Searchable trainee selector shared by Trainer Performance Monitoring and
/// Trainer Progress Photos. Lists only trainees actively linked to the trainer.
class TraineeSelector extends StatelessWidget {
  const TraineeSelector({
    required this.trainees,
    required this.selectedTraineeId,
    required this.onChanged,
    this.isLoading = false,
    super.key,
  });

  final List<AssignedTraineeSummary> trainees;
  final String? selectedTraineeId;
  final ValueChanged<String> onChanged;
  final bool isLoading;

  AssignedTraineeSummary? get _selected {
    if (trainees.isEmpty) return null;
    if (selectedTraineeId != null) {
      for (final t in trainees) {
        if (t.id == selectedTraineeId) return t;
      }
    }
    return trainees.first;
  }

  Future<void> _openPicker(BuildContext context) async {
    if (trainees.isEmpty || isLoading) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _TraineeSearchSheet(
        trainees: trainees,
        selectedTraineeId: _selected?.id,
      ),
    );
    if (picked != null && picked.isNotEmpty) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final selected = _selected;
    final label = selected?.fullName ?? l10n.text('Select a trainee');

    return Semantics(
      button: true,
      label: '${l10n.text('Select a trainee')}: $label',
      child: Material(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        child: InkWell(
          key: const ValueKey('trainer-trainee-selector'),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          onTap: trainees.isEmpty || isLoading
              ? null
              : () => _openPicker(context),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: tokens.spacingMd,
              vertical: tokens.spacingSm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(color: tokens.outline),
            ),
            child: Row(
              children: [
                if (selected != null)
                  UserAvatar(
                    name: selected.fullName,
                    imageUrl: selected.avatarUrl,
                    radius: 18,
                    backgroundColor: tokens.primaryContainer,
                    foregroundColor: tokens.onPrimaryContainer,
                  )
                else
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: tokens.surfaceVariant,
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 18,
                      color: tokens.onSurfaceMuted,
                    ),
                  ),
                SizedBox(width: tokens.spacingSmMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.text('Selected trainee'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: tokens.onSurfaceMuted,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: tokens.onSurface,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                SizedBox(width: tokens.spacingSm),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: tokens.onSurfaceMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TraineeSearchSheet extends StatefulWidget {
  const _TraineeSearchSheet({
    required this.trainees,
    required this.selectedTraineeId,
  });

  final List<AssignedTraineeSummary> trainees;
  final String? selectedTraineeId;

  @override
  State<_TraineeSearchSheet> createState() => _TraineeSearchSheetState();
}

class _TraineeSearchSheetState extends State<_TraineeSearchSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final normalized = _query.trim().toLowerCase();
    final filtered = normalized.isEmpty
        ? widget.trainees
        : widget.trainees.where((t) {
            return t.fullName.toLowerCase().contains(normalized) ||
                t.email.toLowerCase().contains(normalized);
          }).toList(growable: false);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) => Padding(
        padding: EdgeInsetsDirectional.only(
          start: tokens.spacingMd,
          end: tokens.spacingMd,
          bottom: MediaQuery.viewInsetsOf(context).bottom + tokens.spacingMd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.text('Select a trainee'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            SizedBox(height: tokens.spacingSmMd),
            TextField(
              key: const ValueKey('trainee-selector-search'),
              controller: _searchController,
              decoration: InputDecoration(
                hintText: l10n.text('Search trainees'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: l10n.text('Clear'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            SizedBox(height: tokens.spacingSmMd),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: GgEmptyState(
                        compact: true,
                        icon: Icons.person_search_outlined,
                        title: l10n.text('No matching trainees'),
                        message: l10n.text('Try another name or email.'),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: tokens.outline.withValues(alpha: 0.5),
                      ),
                      itemBuilder: (context, index) {
                        final trainee = filtered[index];
                        final isSelected =
                            trainee.id == widget.selectedTraineeId;
                        return ListTile(
                          minTileHeight: 56,
                          contentPadding: EdgeInsetsDirectional.symmetric(
                            horizontal: tokens.spacingSm,
                            vertical: tokens.spacingXs,
                          ),
                          leading: UserAvatar(
                            name: trainee.fullName,
                            imageUrl: trainee.avatarUrl,
                            radius: 20,
                            backgroundColor: isSelected
                                ? tokens.primary
                                : tokens.primaryContainer,
                            foregroundColor: isSelected
                                ? tokens.onPrimary
                                : tokens.onPrimaryContainer,
                          ),
                          title: Text(
                            trainee.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          subtitle: trainee.email.isNotEmpty
                              ? Text(
                                  trainee.email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : null,
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: tokens.primary,
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(trainee.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
