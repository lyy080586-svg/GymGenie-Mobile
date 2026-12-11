import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

/// Standard Material 3 page scaffold for GymGenie screens.
///
/// Enforces responsive horizontal padding, tablet max-width centering,
/// directional layout, and an optional bottom primary action slot.
class GgScaffold extends StatelessWidget {
  const GgScaffold({
    required this.body,
    super.key,
    this.title,
    this.subtitle,
    this.leading,
    this.actions,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.bottomAction,
    this.onRefresh,
    this.padding,
    this.maxContentWidth = 840,
    this.showAppBar = true,
  });

  final Widget body;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final Widget? bottomAction;
  final RefreshCallback? onRefresh;
  final EdgeInsetsGeometry? padding;
  final double maxContentWidth;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding =
        screenWidth >= 600 ? tokens.spacingLg : tokens.spacingMd;

    Widget content = Align(
      alignment: AlignmentDirectional.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth),
        child: Padding(
          padding: padding ??
              EdgeInsetsDirectional.symmetric(horizontal: horizontalPadding),
          child: body,
        ),
      ),
    );

    if (onRefresh != null) {
      content = RefreshIndicator(
        onRefresh: onRefresh!,
        child: content,
      );
    }

    return Scaffold(
      appBar: showAppBar && (title != null || actions != null || leading != null)
          ? AppBar(
              leading: leading,
              title: title == null
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.onSurfaceMuted,
                            ),
                          ),
                      ],
                    ),
              actions: actions == null
                  ? null
                  : [
                      ...actions!,
                      SizedBox(width: tokens.spacingSm),
                    ],
            )
          : null,
      body: SafeArea(child: content),
      bottomNavigationBar: bottomNavigationBar ??
          (bottomAction == null
              ? null
              : SafeArea(
                  top: false,
                  child: Container(
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      border: Border(top: BorderSide(color: tokens.outline)),
                    ),
                    padding: EdgeInsetsDirectional.fromSTEB(
                      horizontalPadding,
                      tokens.spacingSmMd,
                      horizontalPadding,
                      tokens.spacingSmMd,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.center,
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxContentWidth),
                        child: bottomAction,
                      ),
                    ),
                  ),
                )),
      floatingActionButton: floatingActionButton,
    );
  }
}
