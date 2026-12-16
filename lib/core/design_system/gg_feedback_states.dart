import 'dart:io';

import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/gg_button.dart';
import 'package:gym_genie/core/design_system/gg_card.dart';
import 'package:gym_genie/core/design_system/gg_status_chip.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Heuristic to distinguish offline/transport failures from backend errors.
bool isLikelyOfflineError(Object error) {
  if (error is SocketException) return true;
  final text = error.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('network is unreachable') ||
      text.contains('connection refused') ||
      text.contains('clientexception') ||
      text.contains('offline');
}

class _GgStatePanel extends StatelessWidget {
  const _GgStatePanel({
    required this.icon,
    required this.tone,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.compact = false,
  });

  final IconData icon;
  final GgStatusTone tone;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (Color badgeBg, Color badgeFg) = ggStatusColors(tokens, tone);

    return GgCard(
      padding: EdgeInsetsDirectional.all(
        compact ? tokens.spacingMd : tokens.spacingLg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 44 : 56,
            height: compact ? 44 : 56,
            decoration: BoxDecoration(
              color: badgeBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: compact ? 22 : 28, color: badgeFg),
          ),
          SizedBox(height: tokens.spacingMd),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(color: tokens.onSurface),
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: tokens.onSurfaceMuted,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            SizedBox(height: tokens.spacingMd),
            GgButton(
              label: actionLabel!,
              onPressed: onAction,
              variant: tone == GgStatusTone.danger
                  ? GgButtonVariant.primary
                  : GgButtonVariant.secondary,
              icon: tone == GgStatusTone.danger || tone == GgStatusTone.warning
                  ? Icons.refresh_rounded
                  : null,
            ),
          ],
          if (secondaryActionLabel != null && onSecondaryAction != null) ...[
            SizedBox(height: tokens.spacingSm),
            GgButton(
              label: secondaryActionLabel!,
              onPressed: onSecondaryAction,
              variant: GgButtonVariant.ghost,
            ),
          ],
        ],
      ),
    );
  }
}

/// Honest empty state for lists and unavailable sections.
class GgEmptyState extends StatelessWidget {
  const GgEmptyState({
    required this.title,
    required this.message,
    super.key,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _GgStatePanel(
      icon: icon,
      tone: GgStatusTone.info,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      compact: compact,
    );
  }
}

/// Recoverable error state with a clear retry action.
class GgErrorState extends StatelessWidget {
  const GgErrorState({
    required this.title,
    required this.message,
    super.key,
    this.actionLabel,
    this.onRetry,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.compact = false,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onRetry;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _GgStatePanel(
      icon: Icons.error_outline_rounded,
      tone: GgStatusTone.danger,
      title: title,
      message: message,
      actionLabel: actionLabel ?? context.l10n.text('Try again'),
      onAction: onRetry,
      secondaryActionLabel: secondaryActionLabel,
      onSecondaryAction: onSecondaryAction,
      compact: compact,
    );
  }
}

/// Dedicated offline state when the network is unreachable.
class GgOfflineState extends StatelessWidget {
  const GgOfflineState({
    super.key,
    this.title,
    this.message,
    this.actionLabel,
    this.onRetry,
    this.compact = false,
  });

  final String? title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _GgStatePanel(
      icon: Icons.wifi_off_rounded,
      tone: GgStatusTone.warning,
      title: title ?? context.l10n.text('You are offline'),
      message: message ??
          context.l10n.text('Check your internet connection and try again.'),
      actionLabel: actionLabel ?? context.l10n.text('Try again'),
      onAction: onRetry,
      compact: compact,
    );
  }
}
