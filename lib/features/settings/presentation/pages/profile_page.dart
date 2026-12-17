/// GymGenie — Unified Profile Page ("My profile" / "الملف الشخصي")
///
/// Combines account details (`full_name`, `phone`, `avatar_url`, read-only
/// `email` on `public.profiles`) and trainee body & goal attributes (`height`,
/// `weight`, `date_of_birth`, `goal`, `medical_notes` on
/// `public.trainee_profiles`) into a single scrollable form with a sticky
/// Save button and safe partial-failure recovery.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/settings/data/profile_information_service.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/settings/presentation/widgets/profile_photo_picker.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _formKey = GlobalKey<FormState>();

  // Account fields (public.profiles)
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();

  // Body & goals fields (public.trainee_profiles — trainee role only)
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _goalController = TextEditingController();
  final _medicalNotesController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  bool _allowPopAfterConfirm = false;

  String? _loadError;

  // Partial-failure tracking across the two backend targets.
  String? _accountSaveError;
  String? _bodySaveError;
  bool _accountSavedInLastAttempt = false;
  bool _bodySavedInLastAttempt = false;

  // Loaded baselines for dirty checking and safe retry.
  Map<String, dynamic> _loadedProfile = const {};
  String _initialFullName = '';
  String _initialPhone = '';
  TraineePersonalData _initialBodyData = const TraineePersonalData();
  DateTime? _dateOfBirth;

  bool get _isTrainee => _loadedProfile['role'] == 'trainee';

  @override
  void initState() {
    super.initState();
    for (final c in [
      _fullNameController,
      _phoneController,
      _heightController,
      _weightController,
      _goalController,
      _medicalNotesController,
    ]) {
      c.addListener(_onFieldChanged);
    }
    _loadAll();
  }

  @override
  void dispose() {
    for (final c in [
      _fullNameController,
      _phoneController,
      _heightController,
      _weightController,
      _goalController,
      _medicalNotesController,
    ]) {
      c
        ..removeListener(_onFieldChanged)
        ..dispose();
    }
    super.dispose();
  }

  void _onFieldChanged() {
    if (!mounted) return;
    setState(() {});
  }

  TraineePersonalData _currentBodyData() {
    return TraineePersonalData(
      heightCm:
          TraineePersonalDataValidator.parseDecimal(_heightController.text),
      weightKg:
          TraineePersonalDataValidator.parseDecimal(_weightController.text),
      dateOfBirth: _dateOfBirth,
      goal: _goalController.text.trim().isEmpty
          ? null
          : _goalController.text.trim(),
      medicalNotes: _medicalNotesController.text.trim().isEmpty
          ? null
          : _medicalNotesController.text.trim(),
    );
  }

  bool get _isAccountDirty {
    if (_isLoading || _loadError != null) return false;
    return _fullNameController.text.trim() != _initialFullName.trim() ||
        _phoneController.text.trim() != _initialPhone.trim();
  }

  bool get _isBodyDirty {
    if (!_isTrainee || _isLoading || _loadError != null) return false;
    final rawHeight = _heightController.text.trim();
    final initialHeight =
        TraineePersonalDataValidator.formatDecimal(_initialBodyData.heightCm);
    final rawWeight = _weightController.text.trim();
    final initialWeight =
        TraineePersonalDataValidator.formatDecimal(_initialBodyData.weightKg);
    if (rawHeight != initialHeight &&
        TraineePersonalDataValidator.parseDecimal(rawHeight) == null) {
      return true;
    }
    if (rawWeight != initialWeight &&
        TraineePersonalDataValidator.parseDecimal(rawWeight) == null) {
      return true;
    }
    return !_currentBodyData().equalsValues(_initialBodyData);
  }

  bool get _hasUnsavedChanges => _isAccountDirty || _isBodyDirty;

  bool get _hasPartialFailure =>
      (_accountSavedInLastAttempt && _bodySaveError != null) ||
      (_bodySavedInLastAttempt && _accountSaveError != null);

  bool get _hasAnySaveError =>
      _accountSaveError != null || _bodySaveError != null;

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _accountSaveError = null;
      _bodySaveError = null;
      _accountSavedInLastAttempt = false;
      _bodySavedInLastAttempt = false;
    });

    try {
      final profile = await ref.read(currentProfileProvider.future);
      TraineePersonalData bodyData = const TraineePersonalData();
      if (profile['role'] == 'trainee') {
        final repo = ref.read(traineePersonalDataRepositoryProvider);
        bodyData = await repo.fetchCurrentTraineeData();
      }
      if (!mounted) return;
      _applyProfile(profile);
      _applyBodyData(bodyData);
      setState(() => _isLoading = false);
    } catch (e, st) {
      AppLogger.e(
        'ProfilePage failed to load profile data',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      if (e is SessionExpiredException) {
        _handleSessionExpired(e);
        return;
      }
      setState(() {
        _isLoading = false;
        _loadError = context.l10n.error(e);
      });
    }
  }

  void _applyProfile(Map<String, dynamic> profile) {
    _loadedProfile = Map<String, dynamic>.from(profile);
    _initialFullName = (profile['full_name'] as String?) ?? '';
    _initialPhone = (profile['phone'] as String?) ?? '';
    _fullNameController.text = _initialFullName;
    _phoneController.text = _initialPhone;
  }

  void _applyBodyData(TraineePersonalData data) {
    _initialBodyData = data;
    _heightController.text =
        TraineePersonalDataValidator.formatDecimal(data.heightCm);
    _weightController.text =
        TraineePersonalDataValidator.formatDecimal(data.weightKg);
    _dateOfBirth = data.dateOfBirth;
    _goalController.text = data.goal ?? '';
    _medicalNotesController.text = data.medicalNotes ?? '';
  }

  void _handleSessionExpired(SessionExpiredException error) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        AppTheme.feedbackSnackBar(
          context,
          message: context.l10n.error(error),
          isError: true,
        ),
      );
    context.navReplace(AppRoutes.login);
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

  Future<void> _handleChangePhoto() async {
    if (_isUploadingPhoto || _isSaving || _loadedProfile.isEmpty) return;
    final latestProfile =
        ref.read(currentProfileProvider).valueOrNull ?? _loadedProfile;
    await ProfilePhotoPicker.showAndHandle(
      context: context,
      ref: ref,
      profile: latestProfile,
      onUploadingChanged: (uploading) {
        if (mounted) setState(() => _isUploadingPhoto = uploading);
      },
    );
  }

  /// Saves Account (`public.profiles`) and Body & goals
  /// (`public.trainee_profiles`) in a safe order.
  ///
  /// - Only dirty (or previously failed when [retryOnlyFailed] is true)
  ///   sections are submitted so a retry never re-submits an already-saved part.
  /// - When one section succeeds and the other fails, the succeeded section's
  ///   local baseline is updated immediately and an explicit partial-failure
  ///   banner allows retrying only the failed section.
  Future<void> _handleSave({bool retryOnlyFailed = false}) async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    final saveAccount =
        retryOnlyFailed ? _accountSaveError != null : _isAccountDirty;
    final saveBody = _isTrainee &&
        (retryOnlyFailed ? _bodySaveError != null : _isBodyDirty);

    if (!saveAccount && !saveBody) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.text('Your profile is already up to date.'),
          ),
        );
      return;
    }

    setState(() {
      _isSaving = true;
      if (!retryOnlyFailed) {
        _accountSavedInLastAttempt = false;
        _bodySavedInLastAttempt = false;
      }
      if (saveAccount) _accountSaveError = null;
      if (saveBody) _bodySaveError = null;
    });

    var accountOk = _accountSavedInLastAttempt;
    var bodyOk = _bodySavedInLastAttempt;
    String? accountErr = _accountSaveError;
    String? bodyErr = _bodySaveError;

    // 1. Save Account details (`full_name`, `phone`) on `public.profiles`.
    if (saveAccount) {
      try {
        final updatedRow = await ref
            .read(profileInformationRepositoryProvider)
            .updateCurrentUser(
              originalFullName: _initialFullName,
              originalPhone: _initialPhone,
              fullName: _fullNameController.text,
              phone: _phoneController.text,
            );
        if (!mounted) return;
        _loadedProfile = {
          ..._loadedProfile,
          ...updatedRow,
        };
        _initialFullName =
            (updatedRow['full_name'] as String?) ?? _fullNameController.text.trim();
        _initialPhone =
            (updatedRow['phone'] as String?) ?? _phoneController.text.trim();
        accountOk = true;
        accountErr = null;
        ref.invalidate(currentProfileProvider);
      } on SessionExpiredException catch (e) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        _handleSessionExpired(e);
        return;
      } catch (e, st) {
        AppLogger.e(
          'ProfilePage failed to save account details',
          error: e,
          stackTrace: st,
        );
        if (!mounted) return;
        accountErr = e is ProfileInformationException
            ? context.l10n.text(e.message)
            : context.l10n.error(e);
      }
    }

    // 2. Save Trainee Body & goals (`height`, `weight`, `date_of_birth`,
    //    `goal`, `medical_notes`) on `public.trainee_profiles`.
    if (saveBody) {
      try {
        final savedBody = await ref
            .read(traineePersonalDataRepositoryProvider)
            .saveCurrentTraineeData(_currentBodyData());
        if (!mounted) return;
        _applyBodyData(savedBody);
        bodyOk = true;
        bodyErr = null;
        ref.invalidate(traineePersonalDataProvider);
        ref.invalidate(currentProfileProvider);
      } on SessionExpiredException catch (e) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        _handleSessionExpired(e);
        return;
      } catch (e, st) {
        AppLogger.e(
          'ProfilePage failed to save body & goals data',
          error: e,
          stackTrace: st,
        );
        if (!mounted) return;
        bodyErr = context.l10n.error(e);
      }
    }

    if (!mounted) return;

    final allSucceeded = accountErr == null && bodyErr == null;
    setState(() {
      _isSaving = false;
      _accountSavedInLastAttempt = accountOk;
      _bodySavedInLastAttempt = bodyOk;
      _accountSaveError = accountErr;
      _bodySaveError = bodyErr;
      if (allSucceeded) {
        _allowPopAfterConfirm = true;
      }
    });

    if (allSucceeded) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          AppTheme.feedbackSnackBar(
            context,
            message: context.l10n.text('Profile updated successfully.'),
          ),
        );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    }
  }

  Future<void> _confirmDiscardAndPop() async {
    final l10n = context.l10n;
    final discard = await GgConfirmDialog.show(
      context: context,
      title: l10n.text('Discard unsaved changes?'),
      message: l10n.text('Your edited profile details have not been saved yet.'),
      confirmLabel: l10n.text('Discard'),
      cancelLabel: l10n.text('Keep editing'),
      isDestructive: true,
    );
    if (discard && mounted) {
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
    final liveProfile =
        ref.watch(currentProfileProvider).valueOrNull ?? _loadedProfile;
    final canPop = _allowPopAfterConfirm || !_hasUnsavedChanges;

    return PopScope(
      canPop: canPop && !_isSaving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _isSaving) return;
        _confirmDiscardAndPop();
      },
      child: GgScaffold(
        title: l10n.text('My profile'),
        constrainBody: false,
        maxContentWidth: 600,
        body: _isLoading
            ? _buildLoadingState(tokens)
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: GgErrorState(
                          title: l10n.text('Could not load profile'),
                          message: _loadError!,
                          actionLabel: l10n.text('Retry'),
                          onRetry: _loadAll,
                        ),
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _buildFormScrollView(
                          context,
                          l10n,
                          tokens,
                          liveProfile,
                        ),
                      ),
                      SafeArea(
                        top: false,
                        child: Container(
                          key: const ValueKey('profile-sticky-save-bar'),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            border: Border(
                              top: BorderSide(color: tokens.outline),
                            ),
                          ),
                          padding: EdgeInsetsDirectional.fromSTEB(
                            tokens.spacingMd,
                            tokens.spacingSmMd,
                            tokens.spacingMd,
                            tokens.spacingSmMd,
                          ),
                          child: Align(
                            alignment: AlignmentDirectional.center,
                            heightFactor: 1,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 600),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildSaveFeedbackBanner(
                                    context,
                                    l10n,
                                    tokens,
                                  ),
                                  GgButton(
                                    key: const ValueKey('profile-save-button'),
                                    label: _hasPartialFailure
                                        ? l10n.text('Retry failed section')
                                        : l10n.text('Save changes'),
                                    icon: _hasPartialFailure
                                        ? Icons.refresh_rounded
                                        : Icons.check_rounded,
                                    minHeight: 52,
                                    isLoading: _isSaving,
                                    expand: true,
                                    onPressed: () => _handleSave(
                                      retryOnlyFailed: _hasPartialFailure,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildLoadingState(GymGenieTokens tokens) {
    return ListView(
      padding: EdgeInsetsDirectional.all(tokens.spacingMd),
      children: [
        Align(
          alignment: AlignmentDirectional.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: GgCard(
              padding: EdgeInsetsDirectional.all(tokens.spacingLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: GgSkeletonBox(
                      height: 80,
                      width: 80,
                      borderRadius: BorderRadius.all(Radius.circular(40)),
                    ),
                  ),
                  SizedBox(height: tokens.spacingLg),
                  const GgSkeletonBox(height: 56),
                  SizedBox(height: tokens.spacingMd),
                  const GgSkeletonBox(height: 56),
                  SizedBox(height: tokens.spacingMd),
                  const GgSkeletonBox(height: 56),
                  SizedBox(height: tokens.spacingMd),
                  const GgSkeletonBox(height: 92),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSaveFeedbackBanner(
    BuildContext context,
    AppLocalizations l10n,
    GymGenieTokens tokens,
  ) {
    if (!_hasAnySaveError) return const SizedBox.shrink();

    final isPartial = _hasPartialFailure;
    final bgColor =
        isPartial ? tokens.warningContainer : tokens.errorContainer;
    final fgColor =
        isPartial ? tokens.onWarningContainer : tokens.onErrorContainer;
    final borderColor =
        (isPartial ? tokens.warning : tokens.error).withValues(alpha: 0.4);

    final String headline;
    final List<String> details = [];
    if (_accountSavedInLastAttempt && _bodySaveError != null) {
      headline = l10n.text(
        'Account details were saved, but body & goals could not be saved.',
      );
      details.add(_bodySaveError!);
    } else if (_bodySavedInLastAttempt && _accountSaveError != null) {
      headline = l10n.text(
        'Body & goals were saved, but account details could not be saved.',
      );
      details.add(_accountSaveError!);
    } else {
      headline = l10n.text('Could not save your changes.');
      if (_accountSaveError != null) details.add(_accountSaveError!);
      if (_bodySaveError != null && _bodySaveError != _accountSaveError) {
        details.add(_bodySaveError!);
      }
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: tokens.spacingMd),
      child: Container(
        key: const ValueKey('profile-save-error'),
        padding: EdgeInsetsDirectional.all(tokens.spacingMd),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isPartial
                      ? Icons.warning_amber_rounded
                      : Icons.error_outline_rounded,
                  color: fgColor,
                  size: 20,
                ),
                SizedBox(width: tokens.spacingSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: fgColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      for (final detail in details) ...[
                        SizedBox(height: tokens.spacingXs),
                        Text(
                          detail,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: fgColor,
                                  ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: tokens.spacingSm),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                key: const ValueKey('profile-retry-failed-button'),
                onPressed: _isSaving
                    ? null
                    : () => _handleSave(retryOnlyFailed: true),
                icon: Icon(
                  Icons.refresh_rounded,
                  color: fgColor,
                  size: 18,
                ),
                label: Text(
                  isPartial
                      ? l10n.text('Retry failed section')
                      : l10n.text('Retry'),
                  style: TextStyle(
                    color: fgColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormScrollView(
    BuildContext context,
    AppLocalizations l10n,
    GymGenieTokens tokens,
    Map<String, dynamic> liveProfile,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final email = (liveProfile['email'] as String?)?.trim() ?? '';
    final avatarUrl = liveProfile['avatar_url'] as String?;
    final displayName = _fullNameController.text.trim().isNotEmpty
        ? _fullNameController.text.trim()
        : (email.isNotEmpty ? email : l10n.text('GymGenie member'));

    final formattedDob = _dateOfBirth == null
        ? null
        : '${_dateOfBirth!.year.toString().padLeft(4, '0')}-'
            '${_dateOfBirth!.month.toString().padLeft(2, '0')}-'
            '${_dateOfBirth!.day.toString().padLeft(2, '0')}';

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        0,
        tokens.spacingMd,
        0,
        tokens.spacingLg,
      ),
      child: GgConstrainedContent(
        maxWidth: 600,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Section 1: Account ──────────────────────────────────
              Padding(
                padding: EdgeInsetsDirectional.only(
                  start: tokens.spacingXs,
                  bottom: tokens.spacingSm,
                ),
                child: Text(
                  l10n.text('Account'),
                  style: textTheme.titleSmall?.copyWith(
                    color: tokens.onSurfaceMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              GgCard(
                padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Avatar + change photo
                    Center(
                      child: Column(
                        children: [
                          Semantics(
                            button: true,
                            label: l10n.text('Change profile photo'),
                            child: InkWell(
                              key: const ValueKey('profile-avatar-button'),
                              customBorder: const CircleBorder(),
                              onTap: _isUploadingPhoto || _isSaving
                                  ? null
                                  : _handleChangePhoto,
                              child: Stack(
                                alignment: AlignmentDirectional.bottomEnd,
                                children: [
                                  UserAvatar(
                                    name: displayName,
                                    imageUrl: avatarUrl,
                                    radius: 42,
                                    backgroundColor: tokens.primary,
                                    foregroundColor: tokens.onPrimary,
                                  ),
                                  if (_isUploadingPhoto)
                                    const Positioned.fill(
                                      child: CircleAvatar(
                                        backgroundColor: Colors.black54,
                                        child: SizedBox.square(
                                          dimension: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: tokens.primaryContainer,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: tokens.surface,
                                        width: 2,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.camera_alt_outlined,
                                      size: 16,
                                      color: tokens.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: tokens.spacingXs),
                          TextButton(
                            onPressed: _isUploadingPhoto || _isSaving
                                ? null
                                : _handleChangePhoto,
                            child: Text(l10n.text('Change profile photo')),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: tokens.spacingMd),

                    // Read-only Email
                    if (email.isNotEmpty) ...[
                      TextFormField(
                        key: const ValueKey('profile-email-field'),
                        initialValue: email,
                        enabled: false,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: l10n.text('Email'),
                          prefixIcon: const Icon(Icons.email_outlined),
                        ),
                      ),
                      SizedBox(height: tokens.spacingMd),
                    ],

                    // Full name
                    TextFormField(
                      key: const ValueKey('profile-full-name-field'),
                      controller: _fullNameController,
                      enabled: !_isSaving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.text('Full name'),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                      ),
                      validator: (value) {
                        final key = ProfileInformationService.validateFullName(
                          value ?? '',
                        );
                        return key == null ? null : l10n.text(key);
                      },
                    ),
                    SizedBox(height: tokens.spacingMd),

                    // Phone (optional)
                    TextFormField(
                      key: const ValueKey('profile-phone-field'),
                      controller: _phoneController,
                      enabled: !_isSaving,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      textInputAction: _isTrainee
                          ? TextInputAction.next
                          : TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: l10n.text('Phone (optional)'),
                        prefixIcon: const Icon(Icons.phone_outlined),
                      ),
                      validator: (value) {
                        final key = ProfileInformationService.validatePhone(
                          value ?? '',
                        );
                        return key == null ? null : l10n.text(key);
                      },
                    ),
                  ],
                ),
              ),

              // ── Section 2: Body & goals (Trainee only) ──────────────
              if (_isTrainee) ...[
                SizedBox(height: tokens.spacingLg),
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: tokens.spacingXs,
                    bottom: tokens.spacingSm,
                  ),
                  child: Text(
                    l10n.text('Body & goals'),
                    style: textTheme.titleSmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                GgCard(
                  padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.text(
                          'Keep your physical details up to date so your trainer can tailor your workout and nutrition plans.',
                        ),
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.onSurfaceMuted,
                        ),
                      ),
                      SizedBox(height: tokens.spacingMd),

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
                                TraineePersonalDataValidator.validateHeight(
                              value,
                            );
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
                                TraineePersonalDataValidator.validateWeight(
                              value,
                            );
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
                                    : const Icon(
                                        Icons.calendar_today_outlined,
                                      ),
                              ),
                              child: Text(
                                formattedDob ?? l10n.text('Select date'),
                                style: textTheme.bodyLarge?.copyWith(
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
                          final key = TraineePersonalDataValidator.validateGoal(
                            value,
                          );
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
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
