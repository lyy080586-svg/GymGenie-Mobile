import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Standardized modal bottom sheet helper and reusable surface.
abstract final class GgBottomSheet {
  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required Widget child,
    String? subtitle,
    Widget? footer,
    bool isScrollControlled = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: true,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: GgBottomSheetSurface(
            title: title,
            subtitle: subtitle,
            onClose: () => Navigator.of(sheetContext).pop(),
            footer: footer,
            child: child,
          ),
        );
      },
    );
  }
}

/// Reusable bottom sheet layout surface (also used for gallery preview).
class GgBottomSheetSurface extends StatelessWidget {
  const GgBottomSheetSurface({
    required this.title,
    required this.child,
    super.key,
    this.subtitle,
    this.onClose,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final VoidCallback? onClose;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusXl),
        ),
        border: Border.all(color: tokens.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: tokens.spacingSm),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: tokens.outlineStrong,
                borderRadius: BorderRadius.circular(tokens.radiusFull),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              tokens.spacingMd,
              tokens.spacingSm,
              tokens.spacingSm,
              tokens.spacingSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleLarge?.copyWith(
                          color: tokens.onSurface,
                        ),
                      ),
                      if (subtitle != null) ...[
                        SizedBox(height: tokens.spacingXs / 2),
                        Text(
                          subtitle!,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.onSurfaceMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    tooltip: context.l10n.text('Close'),
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),
          const Divider(),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              child: child,
            ),
          ),
          if (footer != null) ...[
            const Divider(),
            Padding(
              padding: EdgeInsetsDirectional.all(tokens.spacingMd),
              child: footer,
            ),
          ],
        ],
      ),
    );
  }
}
