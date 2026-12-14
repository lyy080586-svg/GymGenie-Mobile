import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Trainee Workout tab listing assigned workout plans, weekdays, and exercises
/// with lightweight thumbnails that open [TraineeExerciseDetailPage] on tap.
class TraineeWorkoutTab extends StatelessWidget {
  const TraineeWorkoutTab({
    required this.plans,
    required this.onRefresh,
    required this.onOpenWorkout,
    required this.onOpenExercise,
    super.key,
  });

  final List<Map<String, dynamic>> plans;
  final Future<void> Function() onRefresh;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    if (plans.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: GgConstrainedContent(
            maxWidth: 460,
            child: GgEmptyState(
              icon: Icons.fitness_center_outlined,
              title: l10n.text('Workout plan'),
              message: l10n.text('No workout plan is assigned.'),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          tokens.spacingMd,
          0,
          tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: plans.length,
        separatorBuilder: (_, __) => SizedBox(height: tokens.spacingSmMd),
        itemBuilder: (context, index) => GgConstrainedContent(
          child: _WorkoutPlanCard(
            plan: plans[index],
            onOpenWorkout: onOpenWorkout,
            onOpenExercise: onOpenExercise,
          ),
        ),
      ),
    );
  }
}

class _WorkoutPlanCard extends StatelessWidget {
  const _WorkoutPlanCard({
    required this.plan,
    required this.onOpenWorkout,
    required this.onOpenExercise,
  });

  final Map<String, dynamic> plan;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final days = List<Map<String, dynamic>>.from(
      plan['workout_days'] as List? ?? const [],
    );
    final durationType = (plan['duration_type'] as String?) ?? '';

    return GgCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingXs,
          ),
          childrenPadding: EdgeInsetsDirectional.only(
            bottom: tokens.spacingSm,
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.primaryContainer,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
            child: Icon(
              Icons.fitness_center_rounded,
              size: 20,
              color: tokens.onPrimaryContainer,
            ),
          ),
          title: Text(
            plan['name'] as String? ?? l10n.text('Workout plan'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(color: tokens.onSurface),
          ),
          subtitle: durationType.isEmpty
              ? null
              : Text(
                  l10n.text(durationType),
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
                ),
          children: [
            for (final day in days)
              _WorkoutDaySection(
                plan: plan,
                day: day,
                onOpenWorkout: onOpenWorkout,
                onOpenExercise: onOpenExercise,
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutDaySection extends StatelessWidget {
  const _WorkoutDaySection({
    required this.plan,
    required this.day,
    required this.onOpenWorkout,
    required this.onOpenExercise,
  });

  final Map<String, dynamic> plan;
  final Map<String, dynamic> day;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final selection = WorkoutPlanSelection.fromRows(plan, day);
    final dayTitle = (day['name'] as String?)?.trim().isNotEmpty == true
        ? (day['name'] as String).trim()
        : _weekday(context, (day['day_of_week'] as num?)?.toInt());

    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: tokens.spacingSmMd,
        vertical: tokens.spacingXs,
      ),
      child: GgCard(
        variant: GgCardVariant.muted,
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          tilePadding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingXs,
          ),
          childrenPadding: EdgeInsetsDirectional.fromSTEB(
            tokens.spacingMd,
            0,
            tokens.spacingMd,
            tokens.spacingMd,
          ),
          title: Text(
            dayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleSmall?.copyWith(color: tokens.onSurface),
          ),
          subtitle: Text(
            l10n.exerciseCount(selection.exercises.length),
            style: textTheme.bodySmall?.copyWith(
              color: tokens.onSurfaceMuted,
            ),
          ),
          children: [
            GgButton(
              label: l10n.text('Start workout'),
              icon: Icons.play_arrow_rounded,
              variant: GgButtonVariant.secondary,
              expand: true,
              onPressed: () => onOpenWorkout(selection),
            ),
            SizedBox(height: tokens.spacingSm),
            for (var i = 0; i < selection.exercises.length; i++)
              _ExerciseRowItem(
                prescription: selection.exercises[i],
                showDivider: i < selection.exercises.length - 1,
                onTap: () => onOpenExercise(selection.exercises[i]),
              ),
          ],
        ),
      ),
    );
  }

  static String _weekday(BuildContext context, int? day) =>
      context.l10n.text(const [
        'Sunday',
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
      ][day != null && day >= 0 && day < 7 ? day : 0]);
}

class _ExerciseRowItem extends StatelessWidget {
  const _ExerciseRowItem({
    required this.prescription,
    required this.showDivider,
    required this.onTap,
  });

  final WorkoutExercisePrescription prescription;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final details = <String>[
      '${prescription.sets} × ${prescription.repetitions}',
      if (prescription.notes?.trim().isNotEmpty == true)
        prescription.notes!.trim(),
      if (prescription.description?.trim().isNotEmpty == true)
        prescription.description!.trim(),
    ].join('\n');

    final title = prescription.name.trim().isEmpty
        ? l10n.text('Exercise unavailable')
        : prescription.name.trim();

    return Semantics(
      button: true,
      hint: l10n.text('View exercise details'),
      child: GgListRow(
        padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingSm),
        leading: ExerciseThumbnail(
          imageUrl: prescription.imageUrl,
          size: 52,
          semanticLabel: title,
        ),
        title: title,
        subtitle: details,
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: tokens.onSurfaceMuted,
          semanticLabel: l10n.text('View exercise details'),
        ),
        showDivider: showDivider,
        onTap: onTap,
      ),
    );
  }
}
