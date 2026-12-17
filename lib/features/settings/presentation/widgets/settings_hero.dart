import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/user_avatar.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/settings/presentation/widgets/stat_tile.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Hero profile header for the Settings screen.
///
/// Features a soft theme-derived gradient backdrop, a 96 dp avatar with a
/// colored ring and camera badge, display name, role badge, Edit action, and
/// a 3-tile body-stats row (Height, Weight, Goal) for trainees.
class SettingsHero extends StatelessWidget {
  const SettingsHero({
    required this.fullName,
    required this.roleLabel,
    required this.avatarUrl,
    required this.isUploadingPhoto,
    required this.isTrainee,
    required this.traineeData,
    required this.onTapProfile,
    required this.onTapAvatar,
    this.email,
    super.key,
  });

  final String fullName;
  final String? email;
  final String roleLabel;
  final String? avatarUrl;
  final bool isUploadingPhoto;
  final bool isTrainee;
  final TraineePersonalData? traineeData;
  final VoidCallback onTapProfile;
  final VoidCallback onTapAvatar;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final gradientStart = Color.alphaBlend(
      scheme.primary.withValues(alpha: isDark ? 0.24 : 0.13),
      tokens.surface,
    );
    final gradientMid = Color.alphaBlend(
      tokens.energy.withValues(alpha: isDark ? 0.10 : 0.05),
      tokens.surface,
    );

    final heightText = traineeData?.heightCm != null
        ? '${TraineePersonalDataValidator.formatDecimal(traineeData!.heightCm)} ${l10n.text('cm')}'
        : null;
    final weightText = traineeData?.weightKg != null
        ? '${TraineePersonalDataValidator.formatDecimal(traineeData!.weightKg)} ${l10n.text('kg')}'
        : null;
    final goalText = (traineeData?.goal?.trim().isNotEmpty ?? false)
        ? traineeData!.goal!.trim()
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.radiusXl),
        boxShadow: tokens.softShadow,
      ),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusXl),
          side: BorderSide(
            color: scheme.primary.withValues(alpha: isDark ? 0.30 : 0.18),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                gradientStart,
                gradientMid,
                tokens.surface,
              ],
            ),
          ),
          child: InkWell(
            key: const ValueKey('settings-profile-header-card'),
            onTap: onTapProfile,
            splashColor: scheme.primary.withValues(alpha: 0.08),
            child: Padding(
              padding: EdgeInsetsDirectional.all(tokens.spacingLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top row: subtle Edit button aligned to end
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Semantics(
                        button: true,
                        label: l10n.text('Edit profile'),
                        child: Material(
                          color: tokens.surface.withValues(
                            alpha: isDark ? 0.75 : 0.9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(tokens.radiusFull),
                            side: BorderSide(color: tokens.outline),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: const ValueKey('settings-hero-edit-button'),
                            onTap: onTapProfile,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: 40,
                                minWidth: 48,
                              ),
                              child: Padding(
                                padding: EdgeInsetsDirectional.symmetric(
                                  horizontal: tokens.spacingSmMd,
                                  vertical: tokens.spacingXs,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                      color: scheme.primary,
                                    ),
                                    SizedBox(width: tokens.spacingXs),
                                    Text(
                                      l10n.text('Edit'),
                                      style: textTheme.labelMedium?.copyWith(
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Centered 96 dp avatar with colored gradient ring & camera badge
                  Center(
                    child: Semantics(
                      button: true,
                      label: l10n.text('Change profile photo'),
                      child: SizedBox(
                        width: 112,
                        height: 112,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            InkWell(
                              key: const ValueKey('settings-avatar-tap-target'),
                              customBorder: const CircleBorder(),
                              onTap: isUploadingPhoto ? null : onTapAvatar,
                              child: Container(
                                key: const ValueKey('settings-hero-avatar-ring'),
                                width: 104,
                                height: 104,
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      scheme.primary,
                                      tokens.energy,
                                    ],
                                  ),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: tokens.surface,
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      UserAvatar(
                                        key: const ValueKey(
                                          'settings-hero-avatar',
                                        ),
                                        name: fullName,
                                        imageUrl: avatarUrl,
                                        radius: 47,
                                        backgroundColor: scheme.primary,
                                        foregroundColor: scheme.onPrimary,
                                      ),
                                      if (isUploadingPhoto)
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
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            PositionedDirectional(
                              end: -2,
                              bottom: -2,
                              child: Material(
                                color: Colors.transparent,
                                shape: const CircleBorder(),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  key: const ValueKey(
                                    'settings-avatar-camera-button',
                                  ),
                                  onTap: isUploadingPhoto ? null : onTapAvatar,
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Center(
                                      child: Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: scheme.primary,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: tokens.surface,
                                            width: 2.5,
                                          ),
                                          boxShadow: tokens.softShadow,
                                        ),
                                        child: Icon(
                                          Icons.camera_alt_rounded,
                                          size: 16,
                                          color: scheme.onPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  SizedBox(height: tokens.spacingSmMd),

                  // Large name
                  Text(
                    fullName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.headlineSmall?.copyWith(
                      color: tokens.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  if (email != null &&
                      email!.isNotEmpty &&
                      email != fullName) ...[
                    SizedBox(height: tokens.spacingXs),
                    Text(
                      email!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                  ],

                  SizedBox(height: tokens.spacingSm),

                  // Role badge
                  Center(
                    child: GgStatusChip(
                      label: roleLabel,
                      tone: GgStatusTone.info,
                      icon: isTrainee
                          ? Icons.fitness_center_rounded
                          : Icons.verified_user_outlined,
                    ),
                  ),

                  // Trainee 3-stat tiles row (Height, Weight, Goal)
                  if (isTrainee) ...[
                    SizedBox(height: tokens.spacingLg),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final tiles = <Widget>[
                          StatTile(
                            key: const ValueKey('settings-stat-height'),
                            addButtonKey:
                                const ValueKey('settings-stat-height-add'),
                            icon: Icons.height_rounded,
                            label: l10n.text('Height'),
                            value: heightText,
                            accentColor: scheme.primary,
                            containerColor: tokens.primaryContainer,
                            onContainerColor: tokens.onPrimaryContainer,
                            onTap: onTapProfile,
                          ),
                          StatTile(
                            key: const ValueKey('settings-stat-weight'),
                            addButtonKey:
                                const ValueKey('settings-stat-weight-add'),
                            icon: Icons.monitor_weight_outlined,
                            label: l10n.text('Weight'),
                            value: weightText,
                            accentColor: tokens.energy,
                            containerColor: tokens.energyContainer,
                            onContainerColor: tokens.onEnergyContainer,
                            onTap: onTapProfile,
                          ),
                          StatTile(
                            key: const ValueKey('settings-stat-goal'),
                            addButtonKey:
                                const ValueKey('settings-stat-goal-add'),
                            icon: Icons.flag_rounded,
                            label: l10n.text('Goal'),
                            value: goalText,
                            accentColor: tokens.success,
                            containerColor: tokens.successContainer,
                            onContainerColor: tokens.onSuccessContainer,
                            onTap: onTapProfile,
                          ),
                        ];

                        // Keep 3 side-by-side equal tiles at normal widths;
                        // stack cleanly if extremely narrow (< 240 dp).
                        if (constraints.maxWidth < 240) {
                          return Column(
                            key: const ValueKey('settings-body-stats-row'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < tiles.length; i++) ...[
                                if (i > 0) SizedBox(height: tokens.spacingSm),
                                tiles[i],
                              ],
                            ],
                          );
                        }

                        return IntrinsicHeight(
                          child: Row(
                            key: const ValueKey('settings-body-stats-row'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: tiles[0]),
                              SizedBox(width: tokens.spacingSm),
                              Expanded(child: tiles[1]),
                              SizedBox(width: tokens.spacingSm),
                              Expanded(child: tiles[2]),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
