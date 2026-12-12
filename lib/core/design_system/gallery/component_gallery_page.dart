import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Debug-only design system gallery showcasing GymGenie Phase 2 tokens and
/// shared Material 3 components in light/dark and English/Arabic modes.
class ComponentGalleryPage extends StatefulWidget {
  const ComponentGalleryPage({super.key});

  @override
  State<ComponentGalleryPage> createState() => _ComponentGalleryPageState();
}

class _ComponentGalleryPageState extends State<ComponentGalleryPage> {
  final _emailController = TextEditingController(text: 'coach@gymgenie.app');
  final _passwordController = TextEditingController(text: 'GymGenie123!');

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    final sections = <Widget>[
      // 1. Brand & Semantic Color Tokens (real active-theme values)
      _SectionHeader(title: l10n.text('Color tokens')),
      SizedBox(height: tokens.spacingSm),
      GgCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: tokens.spacingSm,
              runSpacing: tokens.spacingSm,
              children: [
                _ColorSwatch(
                  label: l10n.text('Primary'),
                  color: tokens.primary,
                  onColor: tokens.onPrimary,
                ),
                _ColorSwatch(
                  label: l10n.text('Energy'),
                  color: tokens.energy,
                  onColor: tokens.onEnergy,
                ),
                _ColorSwatch(
                  label: l10n.text('Success'),
                  color: tokens.success,
                  onColor: tokens.onSuccess,
                ),
                _ColorSwatch(
                  label: l10n.text('Warning'),
                  color: tokens.warning,
                  onColor: tokens.onWarning,
                ),
                _ColorSwatch(
                  label: l10n.text('Danger'),
                  color: tokens.error,
                  onColor: tokens.onError,
                ),
                _ColorSwatch(
                  label: l10n.text('Surface'),
                  color: tokens.surfaceVariant,
                  onColor: tokens.onSurface,
                ),
              ],
            ),
            SizedBox(height: tokens.spacingMd),
            Text(
              l10n.text('Container tokens'),
              style: textTheme.labelMedium?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
            ),
            SizedBox(height: tokens.spacingSm),
            Wrap(
              spacing: tokens.spacingSm,
              runSpacing: tokens.spacingSm,
              children: [
                _ColorSwatch(
                  label: l10n.text('Primary container'),
                  color: tokens.primaryContainer,
                  onColor: tokens.onPrimaryContainer,
                ),
                _ColorSwatch(
                  label: l10n.text('Energy container'),
                  color: tokens.energyContainer,
                  onColor: tokens.onEnergyContainer,
                ),
                _ColorSwatch(
                  label: l10n.text('Success container'),
                  color: tokens.successContainer,
                  onColor: tokens.onSuccessContainer,
                ),
                _ColorSwatch(
                  label: l10n.text('Warning container'),
                  color: tokens.warningContainer,
                  onColor: tokens.onWarningContainer,
                ),
                _ColorSwatch(
                  label: l10n.text('Danger container'),
                  color: tokens.errorContainer,
                  onColor: tokens.onErrorContainer,
                ),
                _ColorSwatch(
                  label: l10n.text('Info container'),
                  color: tokens.infoContainer,
                  onColor: tokens.onInfoContainer,
                ),
              ],
            ),
          ],
        ),
      ),
      SizedBox(height: tokens.spacingLg),

          // 2. Typography Scale
          _SectionHeader(title: l10n.text('Typography scale')),
          SizedBox(height: tokens.spacingSm),
          GgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.text('Headline medium sample'),
                  style: textTheme.headlineMedium,
                ),
                SizedBox(height: tokens.spacingXs),
                Text(
                  l10n.text('Title medium sample'),
                  style: textTheme.titleMedium,
                ),
                SizedBox(height: tokens.spacingXs),
                Text(
                  l10n.text('Body medium sample copy for bilingual readability.'),
                  style: textTheme.bodyMedium,
                ),
                SizedBox(height: tokens.spacingXs),
                Text(
                  l10n.text('Label medium · 4/8 spacing grid'),
                  style: textTheme.labelMedium?.copyWith(
                    color: tokens.onSurfaceMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spacingLg),

          // 3. Buttons
          _SectionHeader(title: l10n.text('Buttons')),
          SizedBox(height: tokens.spacingSm),
          GgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GgButton(
                  label: l10n.text('Primary action'),
                  icon: Icons.bolt_rounded,
                  expand: true,
                  onPressed: () {},
                ),
                SizedBox(height: tokens.spacingSm),
                Wrap(
                  spacing: tokens.spacingSm,
                  runSpacing: tokens.spacingSm,
                  children: [
                    GgButton(
                      label: l10n.text('Secondary'),
                      variant: GgButtonVariant.secondary,
                      onPressed: () {},
                    ),
                    GgButton(
                      label: l10n.text('Outlined'),
                      variant: GgButtonVariant.outlined,
                      onPressed: () {},
                    ),
                    GgButton(
                      label: l10n.text('Ghost'),
                      variant: GgButtonVariant.ghost,
                      onPressed: () {},
                    ),
                    GgButton(
                      label: l10n.text('Danger'),
                      variant: GgButtonVariant.danger,
                      onPressed: () {},
                    ),
                    GgButton(
                      label: l10n.text('Loading'),
                      isLoading: true,
                      onPressed: () {},
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spacingLg),

          // 4. Inputs & Password Field
          _SectionHeader(title: l10n.text('Inputs')),
          SizedBox(height: tokens.spacingSm),
          GgCard(
            child: Column(
              children: [
                GgTextField(
                  controller: _emailController,
                  label: l10n.text('Email Address'),
                  prefixIcon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  forceLtr: true,
                ),
                SizedBox(height: tokens.spacingSmMd),
                GgPasswordField(
                  controller: _passwordController,
                  label: l10n.text('Password'),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spacingLg),

          // 5. Stat Tiles, Status Chips, Avatars & List Rows
          _SectionHeader(title: l10n.text('Cards, metrics & status')),
          SizedBox(height: tokens.spacingSm),
          Row(
            children: [
              Expanded(
                child: GgStatTile(
                  label: l10n.text('Active trainees'),
                  value: '48',
                  icon: Icons.groups_outlined,
                  tone: GgStatusTone.info,
                ),
              ),
              SizedBox(width: tokens.spacingSmMd),
              Expanded(
                child: GgStatTile(
                  label: l10n.text('Ending in the next 7 days'),
                  value: '4',
                  icon: Icons.schedule_outlined,
                  tone: GgStatusTone.energy,
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spacingSmMd),
          GgCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: tokens.spacingSm,
                  runSpacing: tokens.spacingSm,
                  children: [
                    GgStatusChip(
                      label: l10n.text('Active'),
                      tone: GgStatusTone.success,
                      showDot: true,
                    ),
                    GgStatusChip(
                      label: l10n.text('Ending soon'),
                      tone: GgStatusTone.warning,
                      icon: Icons.schedule_outlined,
                    ),
                    GgStatusChip(
                      label: l10n.text('Expired'),
                      tone: GgStatusTone.danger,
                    ),
                    GgStatusChip(
                      label: l10n.text('Energy'),
                      tone: GgStatusTone.energy,
                    ),
                    GgStatusChip(
                      label: l10n.text('Info'),
                      tone: GgStatusTone.info,
                    ),
                    GgStatusChip(
                      label: l10n.text('Paused'),
                      tone: GgStatusTone.neutral,
                    ),
                  ],
                ),
                SizedBox(height: tokens.spacingMd),
                const Divider(),
                GgListRow(
                  leading: GgAvatar(
                    name: Localizations.localeOf(context).languageCode == 'ar'
                        ? 'نادية حسن'
                        : 'Nadia Hassan',
                    showOnlineDot: true,
                  ),
                  title: Localizations.localeOf(context).languageCode == 'ar'
                      ? 'نادية حسن'
                      : 'Nadia Hassan',
                  subtitle: l10n.text('Certified Trainer'),
                  trailing: GgStatusChip(
                    label: l10n.text('Active'),
                    tone: GgStatusTone.success,
                  ),
                  showChevron: true,
                  onTap: () {},
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spacingLg),

          // 6. Overlays (Bottom Sheet & Confirm Dialog)
          _SectionHeader(title: l10n.text('Sheets & dialogs')),
          SizedBox(height: tokens.spacingSm),
          GgCard(
            child: Wrap(
              spacing: tokens.spacingSm,
              runSpacing: tokens.spacingSm,
              children: [
                GgButton(
                  label: l10n.text('Open bottom sheet'),
                  variant: GgButtonVariant.secondary,
                  onPressed: () => GgBottomSheet.show<void>(
                    context: context,
                    title: l10n.text('Quick action sheet'),
                    subtitle: l10n.text('Shared modal bottom sheet surface'),
                    child: Text(
                      l10n.text('Sheet body content adapts to keyboard and RTL.'),
                    ),
                  ),
                ),
                GgButton(
                  label: l10n.text('Open confirm dialog'),
                  variant: GgButtonVariant.outlined,
                  onPressed: () => GgConfirmDialog.show(
                    context: context,
                    title: l10n.text('Confirm action'),
                    message: l10n.text(
                      'Standardized confirmation dialog for destructive or key actions.',
                    ),
                    confirmLabel: l10n.text('Confirm'),
                    isDestructive: true,
                    icon: Icons.warning_amber_rounded,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.spacingLg),

          // 7. Feedback States (Skeleton, Empty, Error, Offline)
          _SectionHeader(title: l10n.text('States')),
          SizedBox(height: tokens.spacingSm),
          const GgSkeletonCard(lines: 2),
          SizedBox(height: tokens.spacingSmMd),
          GgEmptyState(
            compact: true,
            title: l10n.text('Nothing scheduled yet'),
            message: l10n.text('Assigned plans and updates will appear here.'),
          ),
          SizedBox(height: tokens.spacingSmMd),
          GgOfflineState(
            compact: true,
            onRetry: () {},
          ),
          SizedBox(height: tokens.spacingSmMd),
          GgErrorState(
            compact: true,
            title: l10n.text('Could not load data'),
            message: l10n.text('Please try again in a moment.'),
            onRetry: () {},
          ),
          SizedBox(height: tokens.spacingLg),
    ];

    return GgScaffold(
      title: l10n.text('Component gallery'),
      subtitle: l10n.text('Design system tokens and shared components'),
      constrainBody: false,
      body: ListView.builder(
        padding: EdgeInsetsDirectional.symmetric(vertical: tokens.spacingMd),
        itemCount: sections.length,
        itemBuilder: (context, index) => GgConstrainedContent(
          maxWidth: 840,
          child: SizedBox(
            width: double.infinity,
            child: sections[index],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Text(
      title,
      style: textTheme.titleMedium?.copyWith(color: context.tokens.onSurface),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.label,
    required this.color,
    required this.onColor,
  });

  final String label;
  final Color color;
  final Color onColor;

  static String _hexOf(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).toUpperCase().padLeft(6, '0')}';
  }

  static double _contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final hex = _hexOf(color);
    final ratio = _contrastRatio(color, onColor).toStringAsFixed(1);

    return Container(
      width: 118,
      padding: EdgeInsetsDirectional.all(tokens.spacingSm),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelMedium?.copyWith(color: onColor),
          ),
          SizedBox(height: tokens.spacingXs / 2),
          Text(
            '$hex · $ratio:1',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.ltr,
            style: textTheme.labelSmall?.copyWith(
              color: onColor.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}
