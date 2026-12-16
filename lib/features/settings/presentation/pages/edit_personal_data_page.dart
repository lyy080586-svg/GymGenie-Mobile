/// GymGenie — Edit Personal Data Page (Trainee)
///
/// Allows an authenticated trainee to view and update their own physical
/// measurements and fitness metadata (`height`, `weight`, `date_of_birth`,
/// `goal`, `medical_notes`) stored in `public.trainee_profiles`.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class EditPersonalDataPage extends ConsumerStatefulWidget {
  const EditPersonalDataPage({super.key});

  @override
  ConsumerState<EditPersonalDataPage> createState() =>
      _EditPersonalDataPageState();
}

class _EditPersonalDataPageState extends ConsumerState<EditPersonalDataPage> {
  final _formKey = GlobalKey<FormState>();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _goalController = TextEditingController();
  final _medicalNotesController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _allowPopAfterConfirm = false;
  String? _loadError;
  String? _saveError;

  TraineePersonalData _initialData = const TraineePersonalData();
  DateTime? _dateOfBirth;

  @override
  void initState() {
    super.initState();
    _heightController.addListener(_onFormFieldChanged);
    _weightController.addListener(_onFormFieldChanged);
    _goalController.addListener(_onFormFieldChanged);
    _medicalNotesController.addListener(_onFormFieldChanged);
    _loadData();
  }

  @override
  void dispose() {
    _heightController
      ..removeListener(_onFormFieldChanged)
      ..dispose();
    _weightController
      ..removeListener(_onFormFieldChanged)
      ..dispose();
    _goalController
      ..removeListener(_onFormFieldChanged)
      ..dispose();
    _medicalNotesController
      ..removeListener(_onFormFieldChanged)
      ..dispose();
    super.dispose();
  }

  void _onFormFieldChanged() {
    if (!mounted) return;
    setState(() {});
  }

  TraineePersonalData _currentFormData() {
    return TraineePersonalData(
      heightCm: TraineePersonalDataValidator.parseDecimal(
        _heightController.text,
      ),
      weightKg: TraineePersonalDataValidator.parseDecimal(
        _weightController.text,
      ),
      dateOfBirth: _dateOfBirth,
      goal: _goalController.text.trim().isEmpty
          ? null
          : _goalController.text.trim(),
      medicalNotes: _medicalNotesController.text.trim().isEmpty
          ? null
          : _medicalNotesController.text.trim(),
    );
  }

  bool get _hasUnsavedChanges {
    if (_isLoading || _loadError != null) return false;
    final rawHeight = _heightController.text.trim();
    final initialHeight =
        TraineePersonalDataValidator.formatDecimal(_initialData.heightCm);
    final rawWeight = _weightController.text.trim();
    final initialWeight =
        TraineePersonalDataValidator.formatDecimal(_initialData.weightKg);
    if (rawHeight != initialHeight &&
        TraineePersonalDataValidator.parseDecimal(rawHeight) == null) {
      return true;
    }
    if (rawWeight != initialWeight &&
        TraineePersonalDataValidator.parseDecimal(rawWeight) == null) {
      return true;
    }
    return !_currentFormData().equalsValues(_initialData);
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _saveError = null;
    });

    try {
      final repo = ref.read(traineePersonalDataRepositoryProvider);
      final data = await repo.fetchCurrentTraineeData();
      if (!mounted) return;
      _applyData(data);
      setState(() => _isLoading = false);
    } catch (e, st) {
      AppLogger.e(
        'EditPersonalDataPage failed to load trainee personal data',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      if (e is SessionExpiredException) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            AppTheme.feedbackSnackBar(
              context,
              message: context.l10n.error(e),
              isError: true,
            ),
          );
        context.navReplace(AppRoutes.login);
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = context.l10n.error(e);
      });
    }
  }

  void _applyData(TraineePersonalData data) {
    _initialData = data;
    _heightController.text =
        TraineePersonalDataValidator.formatDecimal(data.heightCm);
    _weightController.text =
        TraineePersonalDataValidator.formatDecimal(data.weightKg);
    _dateOfBirth = data.dateOfBirth;
    _goalController.text = data.goal ?? '';
    _medicalNotesController.text = data.medicalNotes ?? '';
  }

  Future<void> _pickDateOfBirth() async {
    if (_isSaving) return;
    final now = DateTime.now();
    final initial = _dateOfBirth ?? DateTime(now.year - 25, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
      helpText: context.l10n.text('Date of birth'),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateOfBirth = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      final repo = ref.read(traineePersonalDataRepositoryProvider);
      final saved = await repo.saveCurrentTraineeData(_currentFormData());
      if (!mounted) return;
      _applyData(saved);
      ref.invalidate(currentProfileProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.text('Personal data updated successfully.'),
          ),
        );
      setState(() => _allowPopAfterConfirm = true);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } catch (e, st) {
      AppLogger.e(
        'EditPersonalDataPage failed to save trainee personal data',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      if (e is SessionExpiredException) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            AppTheme.feedbackSnackBar(
              context,
              message: context.l10n.error(e),
              isError: true,
            ),
          );
        context.navReplace(AppRoutes.login);
        return;
      }
      setState(() {
        _saveError = context.l10n.error(e);
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _confirmDiscardAndPop() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.text('Discard unsaved changes?')),
        content: Text(
          context.l10n.text(
            'Your edited personal data has not been saved yet.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.text('Keep editing')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.text('Discard')),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _allowPopAfterConfirm = true);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final canPop = _allowPopAfterConfirm || !_hasUnsavedChanges;

    return PopScope(
      canPop: canPop && !_isSaving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _isSaving) return;
        _confirmDiscardAndPop();
      },
      child: GgScaffold(
        title: l10n.text('Edit personal data'),
        maxContentWidth: 640,
        body: _isLoading
            ? _buildLoadingState(tokens)
            : _loadError != null
                ? Center(
                    child: GgErrorState(
                      title: l10n.text('Could not load personal data'),
                      message: _loadError!,
                      actionLabel: l10n.text('Retry'),
                      onRetry: _loadData,
                    ),
                  )
                : _buildForm(context, l10n, tokens),
      ),
    );
  }

  Widget _buildLoadingState(GymGenieTokens tokens) {
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      children: [
        GgCard(
          padding: EdgeInsetsDirectional.all(tokens.spacingLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const GgSkeletonBox(height: 20, width: 160),
              SizedBox(height: tokens.spacingMd),
              const GgSkeletonBox(height: 56),
              SizedBox(height: tokens.spacingMd),
              const GgSkeletonBox(height: 56),
              SizedBox(height: tokens.spacingMd),
              const GgSkeletonBox(height: 56),
              SizedBox(height: tokens.spacingMd),
              const GgSkeletonBox(height: 92),
              SizedBox(height: tokens.spacingLg),
              const GgSkeletonBox(height: 48),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm(
    BuildContext context,
    AppLocalizations l10n,
    GymGenieTokens tokens,
  ) {
    final formattedDob = _dateOfBirth == null
        ? null
        : '${_dateOfBirth!.year.toString().padLeft(4, '0')}-'
            '${_dateOfBirth!.month.toString().padLeft(2, '0')}-'
            '${_dateOfBirth!.day.toString().padLeft(2, '0')}';

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GgCard(
              padding: EdgeInsetsDirectional.all(tokens.spacingLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.text('Body measurements & fitness info'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  SizedBox(height: tokens.spacingXs),
                  Text(
                    l10n.text(
                      'Keep your physical details up to date so your trainer can tailor your workout and nutrition plans.',
                    ),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: tokens.onSurfaceMuted,
                        ),
                  ),
                  if (_saveError != null) ...[
                    SizedBox(height: tokens.spacingMd),
                    Container(
                      key: const ValueKey('personal-data-save-error'),
                      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                      decoration: BoxDecoration(
                        color: tokens.errorContainer,
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                        border: Border.all(
                          color: tokens.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                color: tokens.onErrorContainer,
                                size: 20,
                              ),
                              SizedBox(width: tokens.spacingSm),
                              Expanded(
                                child: Text(
                                  _saveError!,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: tokens.onErrorContainer,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: tokens.spacingSm),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton.icon(
                              onPressed: _isSaving ? null : _handleSave,
                              icon: Icon(
                                Icons.refresh_rounded,
                                color: tokens.onErrorContainer,
                                size: 18,
                              ),
                              label: Text(
                                l10n.text('Retry'),
                                style: TextStyle(
                                  color: tokens.onErrorContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: tokens.spacingLg),

                  // Height (cm)
                  Semantics(
                    label: '${l10n.text('Height')} (${l10n.text('cm')})',
                    child: TextFormField(
                      key: const ValueKey('personal-data-height-field'),
                      controller: _heightController,
                      enabled: !_isSaving,
                      textDirection: TextDirection.ltr,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.text('Height'),
                        hintText: '175',
                        helperText: l10n.text('Between 100 and 250 cm'),
                        prefixIcon: const Icon(Icons.height_rounded),
                        suffixText: l10n.text('cm'),
                      ),
                      validator: (value) {
                        final key =
                            TraineePersonalDataValidator.validateHeight(value);
                        return key == null ? null : l10n.text(key);
                      },
                    ),
                  ),
                  SizedBox(height: tokens.spacingMd),

                  // Weight (kg)
                  Semantics(
                    label: '${l10n.text('Weight')} (${l10n.text('kg')})',
                    child: TextFormField(
                      key: const ValueKey('personal-data-weight-field'),
                      controller: _weightController,
                      enabled: !_isSaving,
                      textDirection: TextDirection.ltr,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.text('Weight'),
                        hintText: '75.5',
                        helperText: l10n.text('Between 30 and 300 kg'),
                        prefixIcon:
                            const Icon(Icons.monitor_weight_outlined),
                        suffixText: l10n.text('kg'),
                      ),
                      validator: (value) {
                        final key =
                            TraineePersonalDataValidator.validateWeight(value);
                        return key == null ? null : l10n.text(key);
                      },
                    ),
                  ),
                  SizedBox(height: tokens.spacingMd),

                  // Date of birth
                  Semantics(
                    button: true,
                    label: l10n.text('Date of birth'),
                    value: formattedDob ?? l10n.text('Select date'),
                    child: InkWell(
                      key: const ValueKey('personal-data-dob-picker'),
                      onTap: _isSaving ? null : _pickDateOfBirth,
                      borderRadius: BorderRadius.circular(tokens.radiusMd),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: l10n.text('Date of birth'),
                            prefixIcon: const Icon(Icons.cake_outlined),
                            suffixIcon: _dateOfBirth != null
                                ? IconButton(
                                    tooltip: l10n.text('Clear date'),
                                    onPressed: _isSaving
                                        ? null
                                        : () => setState(
                                              () => _dateOfBirth = null,
                                            ),
                                    icon: const Icon(Icons.close_rounded),
                                  )
                                : const Icon(Icons.calendar_today_outlined),
                          ),
                          child: Text(
                            formattedDob ?? l10n.text('Select date'),
                            style: Theme.of(context)
                                .textTheme
                                .bodyLarge
                                ?.copyWith(
                                  color: formattedDob == null
                                      ? tokens.onSurfaceMuted
                                      : tokens.onSurface,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: tokens.spacingMd),

                  // Fitness goal
                  TextFormField(
                    key: const ValueKey('personal-data-goal-field'),
                    controller: _goalController,
                    enabled: !_isSaving,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: TraineePersonalDataValidator.maxGoalLength,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.text('Fitness goal'),
                      hintText: l10n.text(
                        'e.g. Build muscle, lose fat, improve endurance',
                      ),
                      prefixIcon: const Icon(Icons.flag_outlined),
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      final key =
                          TraineePersonalDataValidator.validateGoal(value);
                      return key == null ? null : l10n.text(key);
                    },
                  ),
                  SizedBox(height: tokens.spacingMd),

                  // Medical notes
                  TextFormField(
                    key: const ValueKey('personal-data-notes-field'),
                    controller: _medicalNotesController,
                    enabled: !_isSaving,
                    minLines: 2,
                    maxLines: 4,
                    maxLength:
                        TraineePersonalDataValidator.maxMedicalNotesLength,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: l10n.text('Medical notes'),
                      hintText: l10n.text(
                        'Optional: injuries, allergies, or health considerations',
                      ),
                      prefixIcon:
                          const Icon(Icons.medical_information_outlined),
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      final key = TraineePersonalDataValidator
                          .validateMedicalNotes(value);
                      return key == null ? null : l10n.text(key);
                    },
                  ),
                  SizedBox(height: tokens.spacingLg),

                  GgButton(
                    key: const ValueKey('personal-data-save-button'),
                    label: l10n.text('Save changes'),
                    icon: Icons.check_rounded,
                    isLoading: _isSaving,
                    expand: true,
                    onPressed: _handleSave,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
