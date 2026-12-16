import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/gg_button.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Standardized confirmation dialog supporting primary and destructive flows.
class GgConfirmDialog extends StatelessWidget {
  const GgConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    super.key,
    this.cancelLabel,
    this.isDestructive = false,
    this.icon,
    this.onCancel,
    this.onConfirm,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String? cancelLabel;
  final bool isDestructive;
  final IconData? icon;
  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;

  static Future<bool> show({
    required BuildContext context,
    required String title,
    required String message,
    required String confirmLabel,
    String? cancelLabel,
    bool isDestructive = false,
    IconData? icon,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: GgConfirmDialog(
          title: title,
          message: message,
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          isDestructive: isDestructive,
          icon: icon,
          onCancel: () => Navigator.of(dialogContext).pop(false),
          onConfirm: () => Navigator.of(dialogContext).pop(true),
        ),
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final resolvedCancel = cancelLabel ?? context.l10n.text('Cancel');
    final accentBg =
        isDestructive ? tokens.errorContainer : tokens.primaryContainer;
    final accentFg =
        isDestructive ? tokens.onErrorContainer : tokens.onPrimaryContainer;

    return Container(
      padding: EdgeInsetsDirectional.all(tokens.spacingLg),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(color: tokens.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentBg,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
              ),
              child: Icon(icon, size: 22, color: accentFg),
            ),
            SizedBox(height: tokens.spacingMd),
          ],
          Text(
            title,
            style: textTheme.titleLarge?.copyWith(color: tokens.onSurface),
          ),
          SizedBox(height: tokens.spacingSm),
          Text(
            message,
            style: textTheme.bodyMedium?.copyWith(color: tokens.onSurfaceMuted),
          ),
          SizedBox(height: tokens.spacingLg),
          Row(
            children: [
              Expanded(
                child: GgButton(
                  label: resolvedCancel,
                  variant: GgButtonVariant.outlined,
                  onPressed: onCancel,
                ),
              ),
              SizedBox(width: tokens.spacingSmMd),
              Expanded(
                child: GgButton(
                  label: confirmLabel,
                  variant: isDestructive
                      ? GgButtonVariant.danger
                      : GgButtonVariant.primary,
                  onPressed: onConfirm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
