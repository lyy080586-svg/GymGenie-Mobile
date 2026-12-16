import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Scrollable performing-set body for the guided workout screen.
///
/// The primary "Complete set" button and "Undo last set" button are pinned in
/// [GuidedSetBottomBar] via `GgScaffold.bottomAction` so they remain visible
/// at 320 dp width and 1.3x text scale even when media is shown.
class GuidedSetView extends StatefulWidget {
  const GuidedSetView({
    required this.workout,
    this.showOptionBInputs = false,
    this.draftReps,
    this.draftWeightKg,
    this.onRepsChanged,
    this.onWeightChanged,
    super.key,
  });

  final GuidedWorkoutState workout;
  final bool showOptionBInputs;
  final int? draftReps;
  final double? draftWeightKg;
  final ValueChanged<int?>? onRepsChanged;
  final ValueChanged<double?>? onWeightChanged;

  @override
  State<GuidedSetView> createState() => _GuidedSetViewState();
}

class _GuidedSetViewState extends State<GuidedSetView> {
  bool _descriptionExpanded = false;

  @override
  void didUpdateWidget(covariant GuidedSetView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workout.currentExercise != widget.workout.currentExercise) {
      _descriptionExpanded = false;
    }
  }

  String _formatWeight(double kg) {
    if (kg == kg.roundToDouble()) return kg.toInt().toString();
    final s = kg.toStringAsFixed(2);
    return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
  }

  String _normalizeDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const easternArabic = '۰۱۲۳۴۵۶۷۸۹';
    final buf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      final aIdx = arabicIndic.indexOf(ch);
      if (aIdx >= 0) {
        buf.write(aIdx);
      } else {
        final eIdx = easternArabic.indexOf(ch);
        if (eIdx >= 0) {
          buf.write(eIdx);
        } else if (ch == '٫' || ch == ',') {
          buf.write('.');
        } else {
          buf.write(ch);
        }
      }
    }
    return buf.toString().trim();
  }

  Future<void> _openOptionBEditor(GuidedExercise exercise) async {
    final l10n = context.l10n;
    final initialReps = widget.draftReps ?? exercise.targetReps;
    final result = await GgBottomSheet.show<({int? reps, double? weightKg})>(
      context: context,
      title: l10n.text('Edit set details'),
      subtitle: exercise.name.isEmpty ? null : exercise.name,
      child: _OptionBEditorForm(
        initialReps: initialReps,
        targetReps: exercise.targetReps,
        initialWeightText: widget.draftWeightKg != null
            ? _formatWeight(widget.draftWeightKg!)
            : '',
        normalizeDigits: _normalizeDigits,
      ),
    );

    if (result != null && mounted) {
      widget.onRepsChanged?.call(result.reps);
      widget.onWeightChanged?.call(result.weightKg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final workout = widget.workout;
    final exercise = workout.exercises[workout.currentExercise];
    final exercisePos = workout.runnablePosition(workout.currentExercise);
    final totalExercises = workout.runnableIndices.length;
    final currentSet = workout.currentSetNumber;
    final totalSetsForEx = exercise.sets;
    final overallProgress = workout.totalSets == 0
        ? 0.0
        : (workout.completedSetCount / workout.totalSets).clamp(0.0, 1.0);

    final screenHeight = MediaQuery.sizeOf(context).height;
    final mediaHeight = math.min(220.0, screenHeight * 0.28);
    final exerciseName = exercise.name.isEmpty
        ? l10n.text('Exercise unavailable')
        : exercise.name;
    final effectiveReps = widget.draftReps ?? exercise.targetReps;

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        tokens.spacingSmMd,
        0,
        tokens.spacingLg,
      ),
      child: GgConstrainedContent(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: tokens.spacingSm,
              runSpacing: tokens.spacingXs,
              children: [
                GgStatusChip(
                  label: l10n.text(
                    'Exercise {current} of {total}',
                    values: {'current': exercisePos, 'total': totalExercises},
                  ),
                  tone: GgStatusTone.info,
                  icon: Icons.fitness_center_rounded,
                ),
                GgStatusChip(
                  label: l10n.text(
                    'Set {current} of {total}',
                    values: {'current': currentSet, 'total': totalSetsForEx},
                  ),
                  tone: GgStatusTone.energy,
                  icon: Icons.repeat_rounded,
                ),
              ],
            ),
            SizedBox(height: tokens.spacingSm),
            ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusFull),
              child: LinearProgressIndicator(
                value: overallProgress,
                minHeight: 6,
                backgroundColor: tokens.surfaceVariant,
                color: tokens.primary,
              ),
            ),
            SizedBox(height: tokens.spacingMd),
            ExerciseMediaStage(
              imageUrl: exercise.imageUrl,
              semanticLabel: exerciseName,
              height: mediaHeight,
            ),
            SizedBox(height: tokens.spacingMd),
            Text(
              exerciseName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.headlineSmall?.copyWith(color: tokens.onSurface),
            ),
            SizedBox(height: tokens.spacingSm),
            GgCard(
              variant: GgCardVariant.highlighted,
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: tokens.spacingMd,
                vertical: tokens.spacingSmMd,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    color: tokens.onPrimaryContainer,
                    size: 22,
                  ),
                  SizedBox(width: tokens.spacingSm),
                  Expanded(
                    child: Text(
                      exercise.targetReps != null
                          ? l10n.targetReps(exercise.targetReps!)
                          : l10n.text('Target reps not set'),
                      style: textTheme.titleLarge?.copyWith(
                        color: tokens.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.showOptionBInputs) ...[
              SizedBox(height: tokens.spacingSm),
              Wrap(
                spacing: tokens.spacingSm,
                runSpacing: tokens.spacingSm,
                children: [
                  GgButton(
                    key: const ValueKey('guided-edit-reps-button'),
                    label: effectiveReps != null
                        ? l10n.text(
                            'Reps: {count}',
                            values: {'count': effectiveReps},
                          )
                        : l10n.text('Actual reps'),
                    icon: Icons.edit_outlined,
                    variant: GgButtonVariant.outlined,
                    minHeight: 48,
                    onPressed: () => _openOptionBEditor(exercise),
                  ),
                  GgButton(
                    key: const ValueKey('guided-edit-weight-button'),
                    label: widget.draftWeightKg != null
                        ? l10n.text(
                            'Weight: {weight} kg',
                            values: {
                              'weight': _formatWeight(widget.draftWeightKg!),
                            },
                          )
                        : l10n.text('Add weight'),
                    icon: Icons.fitness_center_outlined,
                    variant: GgButtonVariant.outlined,
                    minHeight: 48,
                    onPressed: () => _openOptionBEditor(exercise),
                  ),
                ],
              ),
            ],
            if (exercise.notes?.isNotEmpty == true) ...[
              SizedBox(height: tokens.spacingMd),
              GgCard(
                variant: GgCardVariant.muted,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Trainer notes'),
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      exercise.notes!,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (exercise.description?.isNotEmpty == true) ...[
              SizedBox(height: tokens.spacingMd),
              GgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Description'),
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.onSurface,
                      ),
                    ),
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      exercise.description!,
                      maxLines: _descriptionExpanded ? null : 3,
                      overflow: _descriptionExpanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                    if (exercise.description!.length > 110) ...[
                      SizedBox(height: tokens.spacingXs),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: GgButton(
                          label: l10n.text(
                            _descriptionExpanded ? 'Show less' : 'Show more',
                          ),
                          variant: GgButtonVariant.ghost,
                          onPressed: () => setState(
                            () => _descriptionExpanded = !_descriptionExpanded,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (exercise.videoUrl?.trim().isNotEmpty == true) ...[
              SizedBox(height: tokens.spacingMd),
              ExerciseVideoPanel(
                videoUrl: exercise.videoUrl,
                initiallyExpanded: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pinned bottom actions for [GuidedSetView] (>= 56 dp tall).
class GuidedSetBottomBar extends StatelessWidget {
  const GuidedSetBottomBar({
    required this.onCompleteSet,
    required this.onUndo,
    required this.canUndo,
    super.key,
  });

  final VoidCallback onCompleteSet;
  final VoidCallback onUndo;
  final bool canUndo;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GgButton(
          key: const ValueKey('guided-complete-set-button'),
          label: l10n.text('Complete set'),
          icon: Icons.check_rounded,
          minHeight: 56,
          expand: true,
          onPressed: onCompleteSet,
        ),
        SizedBox(height: tokens.spacingXs),
        GgButton(
          key: const ValueKey('guided-undo-button'),
          label: l10n.text('Undo last set'),
          icon: Icons.undo_rounded,
          variant: GgButtonVariant.ghost,
          minHeight: 56,
          expand: true,
          onPressed: canUndo ? onUndo : null,
        ),
      ],
    );
  }
}

class _OptionBEditorForm extends StatefulWidget {
  const _OptionBEditorForm({
    required this.initialReps,
    required this.targetReps,
    required this.initialWeightText,
    required this.normalizeDigits,
  });

  final int? initialReps;
  final int? targetReps;
  final String initialWeightText;
  final String Function(String) normalizeDigits;

  @override
  State<_OptionBEditorForm> createState() => _OptionBEditorFormState();
}

class _OptionBEditorFormState extends State<_OptionBEditorForm> {
  late final TextEditingController _repsController;
  late final TextEditingController _weightController;
  String? _repsError;
  String? _weightError;

  @override
  void initState() {
    super.initState();
    _repsController = TextEditingController(
      text: widget.initialReps != null ? '${widget.initialReps}' : '',
    );
    _weightController = TextEditingController(text: widget.initialWeightText);
  }

  @override
  void dispose() {
    _repsController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _apply() {
    final l10n = context.l10n;
    final rawReps = widget.normalizeDigits(_repsController.text);
    final rawWeight = widget.normalizeDigits(_weightController.text);
    int? parsedReps;
    double? parsedWeight;
    String? nextRepsError;
    String? nextWeightError;

    if (rawReps.isNotEmpty) {
      parsedReps = int.tryParse(rawReps);
      if (parsedReps == null || parsedReps < 0 || parsedReps > 500) {
        nextRepsError = l10n.text('Enter a value between 0 and 500.');
      }
    }
    if (rawWeight.isNotEmpty) {
      parsedWeight = double.tryParse(rawWeight);
      if (parsedWeight == null || parsedWeight < 0 || parsedWeight > 1500) {
        nextWeightError = l10n.text('Enter a value between 0 and 1500.');
      }
    }

    if (nextRepsError != null || nextWeightError != null) {
      setState(() {
        _repsError = nextRepsError;
        _weightError = nextWeightError;
      });
      return;
    }

    Navigator.of(context).pop((
      reps: parsedReps,
      weightKg: parsedWeight,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GgTextField(
          key: const ValueKey('guided-optionb-reps-field'),
          controller: _repsController,
          label: l10n.text('Actual reps'),
          hint: widget.targetReps != null
              ? '${widget.targetReps}'
              : l10n.text('Optional'),
          errorText: _repsError,
          keyboardType: TextInputType.number,
          forceLtr: true,
        ),
        SizedBox(height: tokens.spacingMd),
        GgTextField(
          key: const ValueKey('guided-optionb-weight-field'),
          controller: _weightController,
          label: l10n.text('Weight (kg)'),
          hint: l10n.text('Optional'),
          errorText: _weightError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          forceLtr: true,
        ),
        SizedBox(height: tokens.spacingLg),
        GgButton(
          key: const ValueKey('guided-optionb-apply-button'),
          label: l10n.text('Apply'),
          minHeight: 56,
          expand: true,
          onPressed: _apply,
        ),
        if (_weightController.text.isNotEmpty) ...[
          SizedBox(height: tokens.spacingXs),
          GgButton(
            key: const ValueKey('guided-optionb-clear-weight-button'),
            label: l10n.text('Clear weight'),
            variant: GgButtonVariant.ghost,
            minHeight: 48,
            expand: true,
            onPressed: () {
              setState(() {
                _weightController.clear();
                _weightError = null;
              });
            },
          ),
        ],
      ],
    );
  }
}
