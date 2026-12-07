library;

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:gym_genie/core/theme/app_theme.dart';

abstract final class AiTrainerTextStyles {
  static const _fallback = ['Roboto', 'Helvetica', 'Arial', 'sans-serif'];

  static const title = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    fontFamilyFallback: _fallback,
  );

  static const subtitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    fontFamilyFallback: _fallback,
  );

  static const body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    fontFamilyFallback: _fallback,
  );
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(16),
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: context.tokens.glassFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: context.tokens.glassStroke,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class NeonButton extends StatelessWidget {
  const NeonButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;

  bool get _isDisabled => isLoading || onPressed == null;

  @override
  Widget build(BuildContext context) {
    final glowOpacity = _isDisabled ? 0.08 : 0.35;
    final contentOpacity = _isDisabled ? 0.55 : 1.0;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: contentOpacity,
      child: GestureDetector(
        onTap: _isDisabled ? null : onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.tokens.primary,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: context.tokens.primary.withOpacity(glowOpacity),
                blurRadius: _isDisabled ? 8 : 18,
                spreadRadius: _isDisabled ? 0 : 1,
              ),
            ],
          ),
          child: isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      context.tokens.onPrimary,
                    ),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        color: context.tokens.onPrimary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AiTrainerTextStyles.subtitle.copyWith(
                          color: context.tokens.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
