import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Pure completion summary computed strictly from existing profile fields.
@immutable
class ProfileCompletionSummary {
  const ProfileCompletionSummary({
    required this.completedCount,
    required this.totalCount,
  });

  final int completedCount;
  final int totalCount;

  int get missingCount => (totalCount - completedCount).clamp(0, totalCount);

  double get ratio =>
      totalCount <= 0 ? 1.0 : (completedCount / totalCount).clamp(0.0, 1.0);

  int get percentage => (ratio * 100).round();

  bool get isComplete => missingCount == 0;

  /// Computes completeness from real persisted fields only:
  /// - Account: `avatar_url`, `full_name`, `phone`
  /// - Trainee body & goals (trainee role only): `heightCm`, `weightKg`,
  ///   `dateOfBirth`, `goal` (medical notes remain optional).
  static ProfileCompletionSummary compute({
    required Map<String, dynamic>? profile,
    required TraineePersonalData? traineeData,
    required bool isTrainee,
  }) {
    if (profile == null) {
      return const ProfileCompletionSummary(completedCount: 0, totalCount: 0);
    }

    var completed = 0;
    var total = 3;

    if (((profile['avatar_url'] as String?)?.trim().isNotEmpty ?? false)) {
      completed++;
    }
    if (((profile['full_name'] as String?)?.trim().isNotEmpty ?? false)) {
      completed++;
    }
    if (((profile['phone'] as String?)?.trim().isNotEmpty ?? false)) {
      completed++;
    }

    if (isTrainee) {
      total += 4;
      if (traineeData != null) {
        if (traineeData.heightCm != null) completed++;
        if (traineeData.weightKg != null) completed++;
        if (traineeData.dateOfBirth != null) completed++;
        if ((traineeData.goal?.trim().isNotEmpty ?? false)) completed++;
      }
    }

    return ProfileCompletionSummary(
      completedCount: completed,
      totalCount: total,
    );
  }
}

/// Banner prompting users with incomplete profiles to finish filling out their
/// profile details. Renders nothing when [summary.isComplete] is true.
class ProfileCompletionBanner extends StatelessWidget {
  const ProfileCompletionBanner({
    required this.summary,
    required this.onCompleteProfile,
    super.key,
  });

  final ProfileCompletionSummary summary;
  final VoidCallback onCompleteProfile;

  @override
  Widget build(BuildContext context) {
    if (summary.totalCount == 0 || summary.isComplete) {
      return const SizedBox.shrink();
    }

    final tokens = context.tokens;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    final remainingText = summary.missingCount == 1
        ? l10n.text('1 item left to complete your profile')
        : l10n.text(
            '{count} items left to complete your profile',
            values: {'count': summary.missingCount},
          );

    return DecoratedBox(
      key: const ValueKey('settings-profile-completion-banner'),
      decoration: BoxDecoration(
        color: tokens.energyContainer,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(
          color: tokens.energy.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onCompleteProfile,
          splashColor: tokens.energy.withValues(alpha: 0.12),
          child: Padding(
            padding: EdgeInsetsDirectional.all(tokens.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: tokens.energy.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        size: 18,
                        color: tokens.onEnergyContainer,
                      ),
                    ),
                    SizedBox(width: tokens.spacingSmMd),
                    Expanded(
                      child: Text(
                        l10n.text('Profile completion'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: tokens.onEnergyContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(width: tokens.spacingSm),
                    Text(
                      '${summary.percentage}%',
                      key: const ValueKey('settings-completion-percentage'),
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.onEnergyContainer,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spacingSmMd),
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: summary.ratio),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(tokens.radiusFull),
                      child: LinearProgressIndicator(
                        key: const ValueKey('settings-completion-progress'),
                        value: value,
                        minHeight: 7,
                        backgroundColor:
                            tokens.onEnergyContainer.withValues(alpha: 0.14),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          tokens.energy,
                        ),
                      ),
                    );
                  },
                ),
                SizedBox(height: tokens.spacingSm),
                Text(
                  remainingText,
                  style: textTheme.bodySmall?.copyWith(
                    color: tokens.onEnergyContainer.withValues(alpha: 0.9),
                  ),
                ),
                SizedBox(height: tokens.spacingSm),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Semantics(
                    button: true,
                    label: l10n.text('Complete your profile'),
                    child: TextButton.icon(
                      key: const ValueKey('settings-complete-profile-action'),
                      style: TextButton.styleFrom(
                        foregroundColor: tokens.onEnergyContainer,
                        minimumSize: const Size(48, 48),
                        padding: EdgeInsetsDirectional.symmetric(
                          horizontal: tokens.spacingSm,
                        ),
                      ),
                      onPressed: onCompleteProfile,
                      icon: Icon(
                        isRtl
                            ? Icons.arrow_back_rounded
                            : Icons.arrow_forward_rounded,
                        size: 18,
                        textDirection: TextDirection.ltr,
                      ),
                      iconAlignment: IconAlignment.end,
                      label: Text(
                        l10n.text('Complete your profile'),
                        style: textTheme.labelLarge?.copyWith(
                          color: tokens.onEnergyContainer,
                          fontWeight: FontWeight.w700,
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
    );
  }
}
