/// GymGenie — Settings Page
///
/// Presentation layer for the Settings screen across all authenticated roles
/// (Owner, Trainer, Trainee):
/// - Gradient hero header with 96 dp ringed avatar, camera picker, role badge,
///   Edit action, and 3 trainee body-stat tiles (Height, Weight, Goal).
/// - Animated profile completion banner (shown only when fields are missing).
/// - Color-accented sections: Account (primary), Preferences (theme-derived
///   purple with language pill + inline Light/Dark/System segmented control),
///   and Support & about (green/success).
/// - Outlined error-colored Log out button with confirmation dialog and app
///   version caption below.
/// - Responsive two-column layout on widths >= 900 dp; centered <= 600 dp
///   single column on narrow screens.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/settings/presentation/widgets/profile_completion_banner.dart';
import 'package:gym_genie/features/settings/presentation/widgets/profile_photo_picker.dart';
import 'package:gym_genie/features/settings/presentation/widgets/settings_hero.dart';
import 'package:gym_genie/features/settings/presentation/widgets/settings_row.dart';
import 'package:gym_genie/features/settings/presentation/widgets/settings_section.dart';
import 'package:gym_genie/features/settings/presentation/widgets/theme_segmented_control.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with SingleTickerProviderStateMixin {
  static const double _wideBreakpoint = 900;

  late final AnimationController _entranceController;
  bool _entranceStarted = false;
  bool _isUploadingPhoto = false;
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_entranceStarted) {
      _entranceStarted = true;
      if (MediaQuery.disableAnimationsOf(context)) {
        _entranceController.value = 1.0;
      } else {
        _entranceController.forward();
      }
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  Widget _staggered(int step, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;

    final start = (step * 0.11).clamp(0.0, 0.55);
    final end = (start + 0.45).clamp(0.0, 1.0);
    final animation = CurvedAnimation(
      parent: _entranceController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );

    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  Future<void> _handleAvatarTap(Map<String, dynamic>? profile) async {
    if (_isUploadingPhoto || profile == null) return;
    await ProfilePhotoPicker.showAndHandle(
      context: context,
      ref: ref,
      profile: profile,
      onUploadingChanged: (uploading) {
        if (mounted) setState(() => _isUploadingPhoto = uploading);
      },
    );
  }

  Future<void> _showLanguagePicker(
    String currentLanguage,
    AppPreferencesController controller,
  ) async {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final palette = SettingsSectionPalette.of(
      context,
      SettingsSectionAccent.preferences,
    );

    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusXl),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsetsDirectional.only(bottom: tokens.spacingSm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  tokens.spacingMd,
                  tokens.spacingXs,
                  tokens.spacingMd,
                  tokens.spacingSm,
                ),
                child: Text(
                  l10n.text('Language'),
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              _LanguageOptionTile(
                key: const ValueKey('language-option-en'),
                icon: Icons.language_rounded,
                title: l10n.text('English'),
                selected: currentLanguage == 'en',
                accentColor: palette.accent,
                onTap: () => Navigator.pop(sheetContext, 'en'),
              ),
              _LanguageOptionTile(
                key: const ValueKey('language-option-ar'),
                icon: Icons.translate_rounded,
                title: l10n.text('Arabic'),
                selected: currentLanguage == 'ar',
                accentColor: palette.accent,
                onTap: () => Navigator.pop(sheetContext, 'ar'),
              ),
            ],
          ),
        ),
      ),
    );

    if (selected != null && selected != currentLanguage) {
      await controller.setLanguage(selected);
    }
  }

  Future<void> _showInfoSheet({
    required String title,
    required List<({IconData icon, String heading, String body})> items,
  }) async {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final supportPalette = SettingsSectionPalette.of(
      context,
      SettingsSectionAccent.support,
    );

    await GgBottomSheet.show<void>(
      context: context,
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(height: tokens.spacingMd),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: supportPalette.iconContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    items[i].icon,
                    size: 18,
                    color: supportPalette.onIconContainer,
                  ),
                ),
                SizedBox(width: tokens.spacingSmMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        items[i].heading,
                        style: textTheme.titleSmall?.copyWith(
                          color: tokens.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: tokens.spacingXs),
                      Text(
                        items[i].body,
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.onSurfaceMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: tokens.spacingLg),
          GgButton(
            label: context.l10n.text('Close'),
            variant: GgButtonVariant.secondary,
            expand: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    if (_isSigningOut) return;
    final l10n = context.l10n;
    final confirmed = await GgConfirmDialog.show(
      context: context,
      title: l10n.text('Log out?'),
      message: l10n.text(
        'You will need to sign in again to access your plans and messages.',
      ),
      confirmLabel: l10n.text('Log out'),
      cancelLabel: l10n.text('Cancel'),
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isSigningOut = true);
    try {
      await ref.read(authNotifierProvider.notifier).signOut();
      if (!mounted) return;
      context.navGo(AppRoutes.login);
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authNotifierProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final preferences = ref.watch(appPreferencesProvider);
    final preferenceController = ref.read(appPreferencesProvider.notifier);
    final l10n = context.l10n;
    final tokens = context.tokens;

    final email = (profile?['email'] as String?)?.trim() ?? '';
    final fullName =
        (profile?['full_name'] as String?)?.trim().isNotEmpty == true
            ? (profile!['full_name'] as String).trim()
            : (email.isNotEmpty ? email : l10n.text('GymGenie member'));
    final role = profile?['role'] as String?;
    final isTrainee = role == 'trainee';

    final traineeData = isTrainee
        ? ref.watch(traineePersonalDataProvider).valueOrNull
        : null;

    final roleLabel = switch (role) {
      'owner' => l10n.text('Gym Owner'),
      'trainer' => l10n.text('Certified Trainer'),
      'trainee' => l10n.text('Trainee'),
      _ => l10n.text('GymGenie member'),
    };

    final languageValue = preferences.language == 'ar'
        ? l10n.text('Arabic')
        : l10n.text('English');

    final completion = ProfileCompletionSummary.compute(
      profile: profile,
      traineeData: traineeData,
      isTrainee: isTrainee,
    );

    void openProfile() => context.navPush(AppRoutes.profile);

    final heroWidget = _staggered(
      0,
      SettingsHero(
        fullName: fullName,
        email: email,
        roleLabel: roleLabel,
        avatarUrl: profile?['avatar_url'] as String?,
        isUploadingPhoto: _isUploadingPhoto,
        isTrainee: isTrainee,
        traineeData: traineeData,
        onTapProfile: openProfile,
        onTapAvatar: () => _handleAvatarTap(profile),
      ),
    );

    final completionWidget = completion.totalCount > 0 && !completion.isComplete
        ? _staggered(
            1,
            ProfileCompletionBanner(
              summary: completion,
              onCompleteProfile: openProfile,
            ),
          )
        : null;

    final accountSection = _staggered(
      2,
      SettingsSection(
        title: l10n.text('Account'),
        accent: SettingsSectionAccent.account,
        children: [
          SettingsRow(
            key: const ValueKey('settings-my-profile-tile'),
            icon: Icons.person_outline_rounded,
            title: l10n.text('My profile'),
            subtitle: l10n.text(
              isTrainee
                  ? 'Account details, body stats & fitness goal'
                  : 'Name, phone number & profile photo',
            ),
            accent: SettingsSectionAccent.account,
            onTap: openProfile,
          ),
          SettingsRow(
            key: const ValueKey('settings-change-password-tile'),
            icon: Icons.lock_outline_rounded,
            title: l10n.text('Change Password'),
            subtitle: l10n.text('Update your account password'),
            accent: SettingsSectionAccent.account,
            onTap: () => context.navPush(AppRoutes.changePassword),
          ),
        ],
      ),
    );

    final preferencesSection = _staggered(
      3,
      SettingsSection(
        title: l10n.text('Preferences'),
        accent: SettingsSectionAccent.preferences,
        children: [
          SettingsRow(
            key: const ValueKey('settings-language-tile'),
            icon: Icons.language_rounded,
            title: l10n.text('Language'),
            value: languageValue,
            valueAsPill: true,
            accent: SettingsSectionAccent.preferences,
            onTap: () => _showLanguagePicker(
              preferences.language,
              preferenceController,
            ),
          ),
          ThemeSegmentedControl(
            selectedMode: preferences.themeMode,
            onChanged: preferenceController.setTheme,
          ),
        ],
      ),
    );

    final supportSection = _staggered(
      4,
      SettingsSection(
        title: l10n.text('Support & about'),
        accent: SettingsSectionAccent.support,
        children: [
          SettingsRow(
            key: const ValueKey('settings-help-tile'),
            icon: Icons.help_outline_rounded,
            title: l10n.text('Help'),
            subtitle: l10n.text('Need assistance or have a question?'),
            accent: SettingsSectionAccent.support,
            onTap: () => _showInfoSheet(
              title: l10n.text('Help'),
              items: [
                (
                  icon: Icons.chat_bubble_outline_rounded,
                  heading: l10n.text('Training & plan questions'),
                  body: l10n.text(
                    'Reach out to your assigned trainer directly from the Chat tab for workout or nutrition adjustments.',
                  ),
                ),
                (
                  icon: Icons.support_agent_outlined,
                  heading: l10n.text('Account & subscription support'),
                  body: l10n.text(
                    'Contact your gym owner for membership renewals, account activation, or password resets.',
                  ),
                ),
              ],
            ),
          ),
          SettingsRow(
            key: const ValueKey('settings-privacy-tile'),
            icon: Icons.privacy_tip_outlined,
            title: l10n.text('Privacy policy'),
            subtitle: l10n.text('How your data and photos are protected'),
            accent: SettingsSectionAccent.support,
            onTap: () => _showInfoSheet(
              title: l10n.text('Privacy policy'),
              items: [
                (
                  icon: Icons.lock_person_outlined,
                  heading: l10n.text('Your personal data'),
                  body: l10n.text(
                    'Your profile details, body measurements, and fitness goals are accessible only to you, your assigned trainer, and your gym staff as required to deliver your plans.',
                  ),
                ),
                (
                  icon: Icons.photo_camera_front_outlined,
                  heading: l10n.text('Private progress photos'),
                  body: l10n.text(
                    'Progress photos are stored privately and visible only to you and your assigned trainer. The gym owner has no access, and only the two most recent photos are kept.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final footerLogoutAndVersion = _staggered(
      5,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: l10n.text('Log out'),
            child: OutlinedButton.icon(
              key: const ValueKey('settings-logout-tile'),
              onPressed: _isSigningOut ? null : _confirmSignOut,
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.error,
                minimumSize: const Size(double.infinity, 52),
                side: BorderSide(
                  color: tokens.error.withValues(alpha: 0.55),
                  width: 1.25,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
              ),
              icon: _isSigningOut
                  ? SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.error,
                      ),
                    )
                  : Icon(Icons.logout_rounded, color: tokens.error),
              label: Text(
                l10n.text('Log out'),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: tokens.error,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ),
          SizedBox(height: tokens.spacingMd),
          Text(
            'GymGenie · ${l10n.text('Version {version}', values: {'version': AppConstants.appVersion})}',
            key: const ValueKey('settings-version-tile'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.onSurfaceMuted,
                ),
          ),
        ],
      ),
    );

    return GgScaffold(
      title: l10n.text('Settings'),
      constrainBody: false,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= _wideBreakpoint;
          final horizontalPadding =
              constraints.maxWidth >= 600 ? tokens.spacingLg : tokens.spacingMd;

          return SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(
              horizontalPadding,
              tokens.spacingMd,
              horizontalPadding,
              tokens.spacing2xl,
            ),
            child: Align(
              alignment: AlignmentDirectional.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isWide ? 1120 : 600),
                child: isWide
                    ? Row(
                        key: const ValueKey('settings-two-column-layout'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                heroWidget,
                                if (completionWidget != null) ...[
                                  SizedBox(height: tokens.spacingMd),
                                  completionWidget,
                                ],
                              ],
                            ),
                          ),
                          SizedBox(width: tokens.spacingLg),
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                accountSection,
                                SizedBox(height: tokens.spacingLg),
                                preferencesSection,
                                SizedBox(height: tokens.spacingLg),
                                supportSection,
                                SizedBox(height: tokens.spacingXl),
                                footerLogoutAndVersion,
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        key: const ValueKey('settings-single-column-layout'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heroWidget,
                          if (completionWidget != null) ...[
                            SizedBox(height: tokens.spacingMd),
                            completionWidget,
                          ],
                          SizedBox(height: tokens.spacingLg),
                          accountSection,
                          SizedBox(height: tokens.spacingLg),
                          preferencesSection,
                          SizedBox(height: tokens.spacingLg),
                          supportSection,
                          SizedBox(height: tokens.spacingXl),
                          footerLogoutAndVersion,
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LanguageOptionTile extends StatelessWidget {
  const _LanguageOptionTile({
    required this.icon,
    required this.title,
    required this.selected,
    required this.accentColor,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ListTile(
      minTileHeight: 52,
      leading: Icon(
        icon,
        color: selected ? accentColor : tokens.onSurfaceMuted,
      ),
      title: Text(
        title,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: selected ? accentColor : tokens.onSurface,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
      ),
      trailing: selected ? Icon(Icons.check_rounded, color: accentColor) : null,
      onTap: onTap,
    );
  }
}
