/// GymGenie application theme and design tokens.
///
/// Material 3 light and dark theme system backed by [GymGenieTokens]
/// (a [ThemeExtension]) with bundled offline Inter and Noto Sans Arabic fonts,
/// brand blue (#2563EB), energy orange (#F97316), and slate neutrals.
library;

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Brand and neutral palette aligned with GymGenie Web's Tailwind tokens.
abstract final class GymGeniePalette {
  static const primary50 = Color(0xFFEFF6FF);
  static const primary100 = Color(0xFFDBEAFE);
  static const primary200 = Color(0xFFBFDBFE);
  static const primary300 = Color(0xFF93C5FD);
  static const primary400 = Color(0xFF60A5FA);
  static const primary500 = Color(0xFF3B82F6);
  static const primary600 = Color(0xFF2563EB);
  static const primary700 = Color(0xFF1D4ED8);
  static const primary800 = Color(0xFF1E40AF);
  static const primary900 = Color(0xFF1E3A5A);
  static const primary950 = Color(0xFF172554);

  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent50 = Color(0xFFFDF4FF);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent100 = Color(0xFFFAE8FF);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent200 = Color(0xFFF5D0FE);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent300 = Color(0xFFF0ABFC);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent400 = Color(0xFFE879F9);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent500 = Color(0xFFD946EF);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent600 = Color(0xFFC026D3);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent700 = Color(0xFFA21CAF);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent800 = Color(0xFF86198F);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent900 = Color(0xFF701A75);
  @Deprecated('Removed from primary UI in Phase 2; use primary or energy tokens.')
  static const accent950 = Color(0xFF4A044E);

  static const energy50 = Color(0xFFFFF7ED);
  static const energy100 = Color(0xFFFFEDD5);
  static const energy200 = Color(0xFFFED7AA);
  static const energy300 = Color(0xFFFDBA74);
  static const energy400 = Color(0xFFFB923C);
  static const energy500 = Color(0xFFF97316);
  static const energy600 = Color(0xFFEA580C);
  static const energy700 = Color(0xFFC2410C);
  static const energy800 = Color(0xFF9A3412);
  static const energy900 = Color(0xFF7C2D12);
  static const energy950 = Color(0xFF431407);

  static const success50 = Color(0xFFF0FDF4);
  static const success100 = Color(0xFFDCFCE7);
  static const success200 = Color(0xFFBBF7D0);
  static const success400 = Color(0xFF4ADE80);
  static const success500 = Color(0xFF22C55E);
  static const success600 = Color(0xFF16A34A);
  static const success700 = Color(0xFF15803D);
  static const success800 = Color(0xFF166534);
  static const success950 = Color(0xFF052E16);

  static const warning50 = Color(0xFFFFFBEB);
  static const warning100 = Color(0xFFFEF3C7);
  static const warning200 = Color(0xFFFDE68A);
  static const warning400 = Color(0xFFFBBF24);
  static const warning500 = Color(0xFFF59E0B);
  static const warning600 = Color(0xFFD97706);
  static const warning800 = Color(0xFF92400E);
  static const warning950 = Color(0xFF451A03);

  static const danger50 = Color(0xFFFEF2F2);
  static const danger100 = Color(0xFFFEE2E2);
  static const danger200 = Color(0xFFFECACA);
  static const danger400 = Color(0xFFF87171);
  static const danger500 = Color(0xFFEF4444);
  static const danger600 = Color(0xFFDC2626);
  static const danger700 = Color(0xFFB91C1C);
  static const danger800 = Color(0xFF991B1B);
  static const danger950 = Color(0xFF450A0A);

  static const info50 = Color(0xFFF0F9FF);
  static const info200 = Color(0xFFBAE6FD);
  static const info400 = Color(0xFF38BDF8);
  static const info700 = Color(0xFF0369A1);
  static const info950 = Color(0xFF082F49);

  static const surface50 = Color(0xFFF8FAFC);
  static const surface100 = Color(0xFFF1F5F9);
  static const surface200 = Color(0xFFE2E8F0);
  static const surface300 = Color(0xFFCBD5E1);
  static const surface400 = Color(0xFF94A3B8);
  static const surface500 = Color(0xFF64748B);
  static const surface600 = Color(0xFF475569);
  static const surface700 = Color(0xFF334155);
  static const surface800 = Color(0xFF1E293B);
  static const surface900 = Color(0xFF0F172A);
  static const surface950 = Color(0xFF020617);
}

@immutable
class GymGenieTokens extends ThemeExtension<GymGenieTokens> {
  const GymGenieTokens({
    required this.primary,
    required this.secondary,
    required this.energy,
    required this.info,
    required this.surface,
    required this.surfaceVariant,
    required this.background,
    required this.error,
    required this.success,
    required this.warning,
    required this.onPrimary,
    required this.onSecondary,
    required this.onEnergy,
    required this.onSurface,
    required this.onSurfaceMuted,
    required this.onError,
    required this.onSuccess,
    required this.onWarning,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.energyContainer,
    required this.onEnergyContainer,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.outline,
    required this.outlineStrong,
    required this.glassFill,
    required this.glassStroke,
    required this.scrim,
    required this.imageOverlayTop,
    required this.imageOverlayBottom,
    required this.primaryGradient,
    required this.accentGradient,
    required this.surfaceGradient,
    required this.heroGradient,
    required this.imageScrimGradient,
    required this.softShadow,
    required this.liftedShadow,
    required this.elevationLow,
    required this.elevationMedium,
    required this.elevationHigh,
    required this.glassBlur,
    required this.radiusXs,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.radiusFull,
    required this.spacingXs,
    required this.spacingSm,
    required this.spacingSmMd,
    required this.spacingMd,
    required this.spacingLg,
    required this.spacingXl,
    required this.spacing2xl,
    required this.spacing3xl,
    required this.tapTarget,
    required this.animationFast,
    required this.animationMedium,
    required this.animationSlow,
  });

  final Color primary;
  final Color secondary;
  final Color energy;
  final Color info;
  final Color surface;
  final Color surfaceVariant;
  final Color background;
  final Color error;
  final Color success;
  final Color warning;
  final Color onPrimary;
  final Color onSecondary;
  final Color onEnergy;
  final Color onSurface;
  final Color onSurfaceMuted;
  final Color onError;
  final Color onSuccess;
  final Color onWarning;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color energyContainer;
  final Color onEnergyContainer;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color outline;
  final Color outlineStrong;
  final Color glassFill;
  final Color glassStroke;
  final Color scrim;
  final Color imageOverlayTop;
  final Color imageOverlayBottom;
  final LinearGradient primaryGradient;
  final LinearGradient accentGradient;
  final LinearGradient surfaceGradient;
  final LinearGradient heroGradient;
  final LinearGradient imageScrimGradient;
  final List<BoxShadow> softShadow;
  final List<BoxShadow> liftedShadow;
  final double elevationLow;
  final double elevationMedium;
  final double elevationHigh;
  final double glassBlur;
  final double radiusXs;
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusXl;
  final double radiusFull;
  final double spacingXs;
  final double spacingSm;
  final double spacingSmMd;
  final double spacingMd;
  final double spacingLg;
  final double spacingXl;
  final double spacing2xl;
  final double spacing3xl;
  final double tapTarget;
  final Duration animationFast;
  final Duration animationMedium;
  final Duration animationSlow;

  @override
  GymGenieTokens copyWith({
    Color? primary,
    Color? secondary,
    Color? energy,
    Color? info,
    Color? surface,
    Color? surfaceVariant,
    Color? background,
    Color? error,
    Color? success,
    Color? warning,
    Color? onPrimary,
    Color? onSecondary,
    Color? onEnergy,
    Color? onSurface,
    Color? onSurfaceMuted,
    Color? onError,
    Color? onSuccess,
    Color? onWarning,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? energyContainer,
    Color? onEnergyContainer,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? outline,
    Color? outlineStrong,
    Color? glassFill,
    Color? glassStroke,
    Color? scrim,
    Color? imageOverlayTop,
    Color? imageOverlayBottom,
    LinearGradient? primaryGradient,
    LinearGradient? accentGradient,
    LinearGradient? surfaceGradient,
    LinearGradient? heroGradient,
    LinearGradient? imageScrimGradient,
    List<BoxShadow>? softShadow,
    List<BoxShadow>? liftedShadow,
    double? elevationLow,
    double? elevationMedium,
    double? elevationHigh,
    double? glassBlur,
    double? radiusXs,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXl,
    double? radiusFull,
    double? spacingXs,
    double? spacingSm,
    double? spacingSmMd,
    double? spacingMd,
    double? spacingLg,
    double? spacingXl,
    double? spacing2xl,
    double? spacing3xl,
    double? tapTarget,
    Duration? animationFast,
    Duration? animationMedium,
    Duration? animationSlow,
  }) {
    return GymGenieTokens(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      energy: energy ?? this.energy,
      info: info ?? this.info,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      background: background ?? this.background,
      error: error ?? this.error,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      onPrimary: onPrimary ?? this.onPrimary,
      onSecondary: onSecondary ?? this.onSecondary,
      onEnergy: onEnergy ?? this.onEnergy,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceMuted: onSurfaceMuted ?? this.onSurfaceMuted,
      onError: onError ?? this.onError,
      onSuccess: onSuccess ?? this.onSuccess,
      onWarning: onWarning ?? this.onWarning,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      energyContainer: energyContainer ?? this.energyContainer,
      onEnergyContainer: onEnergyContainer ?? this.onEnergyContainer,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      outline: outline ?? this.outline,
      outlineStrong: outlineStrong ?? this.outlineStrong,
      glassFill: glassFill ?? this.glassFill,
      glassStroke: glassStroke ?? this.glassStroke,
      scrim: scrim ?? this.scrim,
      imageOverlayTop: imageOverlayTop ?? this.imageOverlayTop,
      imageOverlayBottom: imageOverlayBottom ?? this.imageOverlayBottom,
      primaryGradient: primaryGradient ?? this.primaryGradient,
      accentGradient: accentGradient ?? this.accentGradient,
      surfaceGradient: surfaceGradient ?? this.surfaceGradient,
      heroGradient: heroGradient ?? this.heroGradient,
      imageScrimGradient: imageScrimGradient ?? this.imageScrimGradient,
      softShadow: softShadow ?? this.softShadow,
      liftedShadow: liftedShadow ?? this.liftedShadow,
      elevationLow: elevationLow ?? this.elevationLow,
      elevationMedium: elevationMedium ?? this.elevationMedium,
      elevationHigh: elevationHigh ?? this.elevationHigh,
      glassBlur: glassBlur ?? this.glassBlur,
      radiusXs: radiusXs ?? this.radiusXs,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusXl: radiusXl ?? this.radiusXl,
      radiusFull: radiusFull ?? this.radiusFull,
      spacingXs: spacingXs ?? this.spacingXs,
      spacingSm: spacingSm ?? this.spacingSm,
      spacingSmMd: spacingSmMd ?? this.spacingSmMd,
      spacingMd: spacingMd ?? this.spacingMd,
      spacingLg: spacingLg ?? this.spacingLg,
      spacingXl: spacingXl ?? this.spacingXl,
      spacing2xl: spacing2xl ?? this.spacing2xl,
      spacing3xl: spacing3xl ?? this.spacing3xl,
      tapTarget: tapTarget ?? this.tapTarget,
      animationFast: animationFast ?? this.animationFast,
      animationMedium: animationMedium ?? this.animationMedium,
      animationSlow: animationSlow ?? this.animationSlow,
    );
  }

  @override
  GymGenieTokens lerp(ThemeExtension<GymGenieTokens>? other, double t) {
    if (other is! GymGenieTokens) return this;

    return GymGenieTokens(
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      energy: Color.lerp(energy, other.energy, t)!,
      info: Color.lerp(info, other.info, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      background: Color.lerp(background, other.background, t)!,
      error: Color.lerp(error, other.error, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      onEnergy: Color.lerp(onEnergy, other.onEnergy, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceMuted: Color.lerp(onSurfaceMuted, other.onSurfaceMuted, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      primaryContainer:
          Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimaryContainer:
          Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      energyContainer: Color.lerp(energyContainer, other.energyContainer, t)!,
      onEnergyContainer:
          Color.lerp(onEnergyContainer, other.onEnergyContainer, t)!,
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer:
          Color.lerp(onErrorContainer, other.onErrorContainer, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      onInfoContainer: Color.lerp(onInfoContainer, other.onInfoContainer, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineStrong: Color.lerp(outlineStrong, other.outlineStrong, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassStroke: Color.lerp(glassStroke, other.glassStroke, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      imageOverlayTop: Color.lerp(imageOverlayTop, other.imageOverlayTop, t)!,
      imageOverlayBottom:
          Color.lerp(imageOverlayBottom, other.imageOverlayBottom, t)!,
      primaryGradient: _lerpGradient(primaryGradient, other.primaryGradient, t),
      accentGradient: _lerpGradient(accentGradient, other.accentGradient, t),
      surfaceGradient: _lerpGradient(surfaceGradient, other.surfaceGradient, t),
      heroGradient: _lerpGradient(heroGradient, other.heroGradient, t),
      imageScrimGradient:
          _lerpGradient(imageScrimGradient, other.imageScrimGradient, t),
      softShadow: BoxShadow.lerpList(softShadow, other.softShadow, t) ??
          other.softShadow,
      liftedShadow: BoxShadow.lerpList(liftedShadow, other.liftedShadow, t) ??
          other.liftedShadow,
      elevationLow: _lerpDouble(elevationLow, other.elevationLow, t),
      elevationMedium: _lerpDouble(elevationMedium, other.elevationMedium, t),
      elevationHigh: _lerpDouble(elevationHigh, other.elevationHigh, t),
      glassBlur: _lerpDouble(glassBlur, other.glassBlur, t),
      radiusXs: _lerpDouble(radiusXs, other.radiusXs, t),
      radiusSm: _lerpDouble(radiusSm, other.radiusSm, t),
      radiusMd: _lerpDouble(radiusMd, other.radiusMd, t),
      radiusLg: _lerpDouble(radiusLg, other.radiusLg, t),
      radiusXl: _lerpDouble(radiusXl, other.radiusXl, t),
      radiusFull: _lerpDouble(radiusFull, other.radiusFull, t),
      spacingXs: _lerpDouble(spacingXs, other.spacingXs, t),
      spacingSm: _lerpDouble(spacingSm, other.spacingSm, t),
      spacingSmMd: _lerpDouble(spacingSmMd, other.spacingSmMd, t),
      spacingMd: _lerpDouble(spacingMd, other.spacingMd, t),
      spacingLg: _lerpDouble(spacingLg, other.spacingLg, t),
      spacingXl: _lerpDouble(spacingXl, other.spacingXl, t),
      spacing2xl: _lerpDouble(spacing2xl, other.spacing2xl, t),
      spacing3xl: _lerpDouble(spacing3xl, other.spacing3xl, t),
      tapTarget: _lerpDouble(tapTarget, other.tapTarget, t),
      animationFast: _lerpDuration(animationFast, other.animationFast, t),
      animationMedium: _lerpDuration(animationMedium, other.animationMedium, t),
      animationSlow: _lerpDuration(animationSlow, other.animationSlow, t),
    );
  }

  static double _lerpDouble(double a, double b, double t) =>
      lerpDouble(a, b, t)!;

  static Duration _lerpDuration(Duration a, Duration b, double t) {
    return Duration(
      microseconds: lerpDouble(
        a.inMicroseconds.toDouble(),
        b.inMicroseconds.toDouble(),
        t,
      )!
          .round(),
    );
  }

  static LinearGradient _lerpGradient(
    LinearGradient a,
    LinearGradient b,
    double t,
  ) {
    final gradient = Gradient.lerp(a, b, t);
    return gradient is LinearGradient ? gradient : (t < 0.5 ? a : b);
  }
}

extension GymGenieThemeX on BuildContext {
  GymGenieTokens get tokens => AppTheme.tokensOf(this);
}

abstract final class AppTheme {
  static const String fontFamilyLatin = 'Inter';
  static const String fontFamilyArabic = 'NotoSansArabic';

  static const Color primary = GymGeniePalette.primary600;
  static const Color secondary = GymGeniePalette.energy500;
  static const Color tertiary = GymGeniePalette.success500;
  static const Color success = GymGeniePalette.success500;
  static const Color background = GymGeniePalette.surface950;
  static const Color surface = GymGeniePalette.surface900;
  static const Color surfaceVariant = GymGeniePalette.surface800;
  static const Color onSurface = GymGeniePalette.surface100;
  static const Color onSurfaceMuted = GymGeniePalette.surface400;
  static const Color error = GymGeniePalette.danger500;
  static const Color warning = GymGeniePalette.warning500;

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [GymGeniePalette.primary600, GymGeniePalette.primary700],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [GymGeniePalette.energy600, GymGeniePalette.energy500],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const double radiusXs = 4.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 24.0;
  static const double radiusFull = 999.0;

  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingSmMd = 12.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;
  static const double spacing2xl = 40.0;
  static const double spacing3xl = 48.0;

  static const GymGenieTokens darkTokens = GymGenieTokens(
    primary: GymGeniePalette.primary600,
    secondary: GymGeniePalette.energy400,
    energy: GymGeniePalette.energy500,
    info: GymGeniePalette.info400,
    surface: GymGeniePalette.surface900,
    surfaceVariant: GymGeniePalette.surface800,
    background: GymGeniePalette.surface950,
    error: GymGeniePalette.danger400,
    success: GymGeniePalette.success400,
    warning: GymGeniePalette.warning400,
    onPrimary: Colors.white,
    onSecondary: GymGeniePalette.surface950,
    onEnergy: GymGeniePalette.surface950,
    onSurface: GymGeniePalette.surface100,
    onSurfaceMuted: GymGeniePalette.surface400,
    onError: GymGeniePalette.surface950,
    onSuccess: GymGeniePalette.surface950,
    onWarning: GymGeniePalette.surface950,
    primaryContainer: GymGeniePalette.primary950,
    onPrimaryContainer: GymGeniePalette.primary200,
    energyContainer: GymGeniePalette.energy950,
    onEnergyContainer: GymGeniePalette.energy200,
    successContainer: GymGeniePalette.success950,
    onSuccessContainer: GymGeniePalette.success200,
    warningContainer: GymGeniePalette.warning950,
    onWarningContainer: GymGeniePalette.warning200,
    errorContainer: GymGeniePalette.danger950,
    onErrorContainer: GymGeniePalette.danger200,
    infoContainer: GymGeniePalette.info950,
    onInfoContainer: GymGeniePalette.info200,
    outline: GymGeniePalette.surface700,
    outlineStrong: GymGeniePalette.surface600,
    glassFill: Color(0xF00F172A),
    glassStroke: Color(0xFF334155),
    scrim: Color(0x99000000),
    imageOverlayTop: Color(0x4D000000),
    imageOverlayBottom: Color(0xCC000000),
    primaryGradient: primaryGradient,
    accentGradient: accentGradient,
    surfaceGradient: LinearGradient(
      colors: [GymGeniePalette.surface900, GymGeniePalette.surface950],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    heroGradient: LinearGradient(
      colors: [
        GymGeniePalette.surface900,
        GymGeniePalette.primary950,
        GymGeniePalette.primary900,
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    imageScrimGradient: LinearGradient(
      colors: [Color(0x00000000), Color(0xCC000000)],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    ),
    softShadow: [
      BoxShadow(
        color: Color(0x33000000),
        blurRadius: 12,
        offset: Offset(0, 4),
      ),
    ],
    liftedShadow: [
      BoxShadow(
        color: Color(0x52000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
    elevationLow: 0,
    elevationMedium: 1,
    elevationHigh: 3,
    glassBlur: 0,
    radiusXs: radiusXs,
    radiusSm: radiusSm,
    radiusMd: radiusMd,
    radiusLg: radiusLg,
    radiusXl: radiusXl,
    radiusFull: radiusFull,
    spacingXs: spacingXs,
    spacingSm: spacingSm,
    spacingSmMd: spacingSmMd,
    spacingMd: spacingMd,
    spacingLg: spacingLg,
    spacingXl: spacingXl,
    spacing2xl: spacing2xl,
    spacing3xl: spacing3xl,
    tapTarget: 48,
    animationFast: Duration(milliseconds: 140),
    animationMedium: Duration(milliseconds: 220),
    animationSlow: Duration(milliseconds: 320),
  );

  static const GymGenieTokens lightTokens = GymGenieTokens(
    primary: GymGeniePalette.primary600,
    secondary: GymGeniePalette.energy700,
    energy: GymGeniePalette.energy500,
    info: GymGeniePalette.info700,
    surface: Colors.white,
    surfaceVariant: GymGeniePalette.surface100,
    background: GymGeniePalette.surface50,
    error: GymGeniePalette.danger700,
    success: GymGeniePalette.success700,
    warning: GymGeniePalette.warning800,
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onEnergy: GymGeniePalette.surface950,
    onSurface: GymGeniePalette.surface900,
    onSurfaceMuted: GymGeniePalette.surface600,
    onError: Colors.white,
    onSuccess: Colors.white,
    onWarning: Colors.white,
    primaryContainer: GymGeniePalette.primary50,
    onPrimaryContainer: GymGeniePalette.primary800,
    energyContainer: GymGeniePalette.energy50,
    onEnergyContainer: GymGeniePalette.energy800,
    successContainer: GymGeniePalette.success50,
    onSuccessContainer: GymGeniePalette.success800,
    warningContainer: GymGeniePalette.warning50,
    onWarningContainer: GymGeniePalette.warning800,
    errorContainer: GymGeniePalette.danger50,
    onErrorContainer: GymGeniePalette.danger800,
    infoContainer: GymGeniePalette.info50,
    onInfoContainer: GymGeniePalette.info700,
    outline: GymGeniePalette.surface200,
    outlineStrong: GymGeniePalette.surface300,
    glassFill: Color(0xF5FFFFFF),
    glassStroke: Color(0xFFE2E8F0),
    scrim: Color(0x66000000),
    imageOverlayTop: Color(0x4D000000),
    imageOverlayBottom: Color(0xB3000000),
    primaryGradient: primaryGradient,
    accentGradient: accentGradient,
    surfaceGradient: LinearGradient(
      colors: [Colors.white, GymGeniePalette.surface50],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    heroGradient: LinearGradient(
      colors: [
        Colors.white,
        GymGeniePalette.primary50,
        GymGeniePalette.energy50,
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    imageScrimGradient: LinearGradient(
      colors: [Color(0x00000000), Color(0xB3000000)],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    ),
    softShadow: [
      BoxShadow(
        color: Color(0x140F172A),
        blurRadius: 12,
        offset: Offset(0, 4),
      ),
    ],
    liftedShadow: [
      BoxShadow(
        color: Color(0x1F0F172A),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
    elevationLow: 0,
    elevationMedium: 1,
    elevationHigh: 4,
    glassBlur: 0,
    radiusXs: radiusXs,
    radiusSm: radiusSm,
    radiusMd: radiusMd,
    radiusLg: radiusLg,
    radiusXl: radiusXl,
    radiusFull: radiusFull,
    spacingXs: spacingXs,
    spacingSm: spacingSm,
    spacingSmMd: spacingSmMd,
    spacingMd: spacingMd,
    spacingLg: spacingLg,
    spacingXl: spacingXl,
    spacing2xl: spacing2xl,
    spacing3xl: spacing3xl,
    tapTarget: 48,
    animationFast: Duration(milliseconds: 140),
    animationMedium: Duration(milliseconds: 220),
    animationSlow: Duration(milliseconds: 320),
  );

  static ThemeData get darkTheme => darkThemeFor(null);

  static ThemeData get lightTheme => lightThemeFor(null);

  static ThemeData darkThemeFor(Locale? locale) =>
      _themeData(darkTokens, Brightness.dark, locale: locale);

  static ThemeData lightThemeFor(Locale? locale) =>
      _themeData(lightTokens, Brightness.light, locale: locale);

  static GymGenieTokens tokensOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<GymGenieTokens>() ??
        (theme.brightness == Brightness.dark ? darkTokens : lightTokens);
  }

  /// Accessible floating feedback SnackBar using semantic container/on-container
  /// pairs (>= 6.0:1 contrast in both light and dark themes).
  static SnackBar feedbackSnackBar(
    BuildContext context, {
    required String message,
    bool isError = false,
    Key? key,
  }) {
    final tokens = tokensOf(context);
    return SnackBar(
      key: key,
      behavior: SnackBarBehavior.floating,
      backgroundColor:
          isError ? tokens.errorContainer : tokens.successContainer,
      content: Text(
        message,
        style: TextStyle(
          color: isError ? tokens.onErrorContainer : tokens.onSuccessContainer,
        ),
      ),
    );
  }

  static BoxDecoration glassDecoration(
    GymGenieTokens tokens, {
    BorderRadius? borderRadius,
  }) {
    return BoxDecoration(
      color: tokens.surface,
      borderRadius: borderRadius ?? BorderRadius.circular(tokens.radiusLg),
      border: Border.all(color: tokens.outline),
      boxShadow: tokens.softShadow,
    );
  }

  static String primaryFontFamilyFor(Locale? locale) =>
      locale?.languageCode == 'ar' ? fontFamilyArabic : fontFamilyLatin;

  static List<String> fontFallbackFor(Locale? locale) =>
      locale?.languageCode == 'ar'
          ? const [fontFamilyLatin]
          : const [fontFamilyArabic];

  static ThemeData _themeData(
    GymGenieTokens tokens,
    Brightness brightness, {
    Locale? locale,
  }) {
    final fontFamily = primaryFontFamilyFor(locale);
    final fontFallback = fontFallbackFor(locale);
    final textTheme = _textTheme(
      tokens,
      brightness,
      fontFamily: fontFamily,
      fontFallback: fontFallback,
    );
    final colorScheme = _colorScheme(tokens, brightness);
    final foregroundAccent = brightness == Brightness.dark
        ? GymGeniePalette.primary400
        : tokens.primary;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.background,
      canvasColor: tokens.background,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashColor: tokens.primary.withValues(alpha: 0.12),
      highlightColor: tokens.primary.withValues(alpha: 0.08),
      extensions: <ThemeExtension<dynamic>>[tokens],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: ZoomPageTransitionsBuilder(),
          TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.background,
        foregroundColor: tokens.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: tokens.onSurface,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: tokens.onSurface),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: tokens.surface,
        selectedItemColor: foregroundAccent,
        unselectedItemColor: tokens.onSurfaceMuted,
        selectedLabelStyle: textTheme.labelSmall,
        unselectedLabelStyle: textTheme.labelSmall,
        type: BottomNavigationBarType.fixed,
        elevation: tokens.elevationLow,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: tokens.primaryContainer,
        shadowColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            color: isSelected ? foregroundAccent : tokens.onSurfaceMuted,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected ? foregroundAccent : tokens.onSurfaceMuted,
            size: 22,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(color: tokens.outline),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: _filledButtonStyle(tokens, textTheme),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: _filledButtonStyle(tokens, textTheme),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: foregroundAccent,
          minimumSize: Size(tokens.tapTarget, tokens.tapTarget),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spacingLg,
            vertical: tokens.spacingSmMd,
          ),
          side: BorderSide(color: tokens.outlineStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            tokens.primary.withValues(alpha: 0.1),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: foregroundAccent,
          minimumSize: Size(tokens.tapTarget, tokens.tapTarget),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingSmMd,
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: tokens.onSurface,
          minimumSize: Size(tokens.tapTarget, tokens.tapTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            tokens.primary.withValues(alpha: 0.1),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceVariant,
        iconColor: tokens.onSurfaceMuted,
        prefixIconColor: tokens.onSurfaceMuted,
        suffixIconColor: tokens.onSurfaceMuted,
        contentPadding: EdgeInsets.symmetric(
          horizontal: tokens.spacingMd,
          vertical: tokens.spacingMd,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.onSurfaceMuted,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.onSurfaceMuted,
        ),
        errorStyle: textTheme.bodySmall?.copyWith(color: tokens.error),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.error, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: brightness == Brightness.light
            ? GymGeniePalette.surface900
            : tokens.surfaceVariant,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color:
              brightness == Brightness.light ? Colors.white : tokens.onSurface,
        ),
        actionTextColor: GymGeniePalette.primary300,
        elevation: tokens.elevationMedium,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
      ),
      bannerTheme: MaterialBannerThemeData(
        backgroundColor: tokens.warningContainer,
        surfaceTintColor: Colors.transparent,
        dividerColor: tokens.outline,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.onWarningContainer,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceVariant,
        selectedColor: tokens.primaryContainer,
        disabledColor: tokens.surfaceVariant.withValues(alpha: 0.58),
        labelStyle: textTheme.labelMedium?.copyWith(color: tokens.onSurface),
        secondaryLabelStyle:
            textTheme.labelMedium?.copyWith(color: tokens.onPrimaryContainer),
        side: BorderSide(color: tokens.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusFull),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: tokens.outline,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: foregroundAccent,
        linearTrackColor: tokens.surfaceVariant,
        circularTrackColor: tokens.surfaceVariant,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tokens.primary,
        foregroundColor: tokens.onPrimary,
        elevation: tokens.elevationMedium,
        focusElevation: tokens.elevationHigh,
        hoverElevation: tokens.elevationHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: tokens.onSurfaceMuted,
        textColor: tokens.onSurface,
        contentPadding: EdgeInsets.symmetric(horizontal: tokens.spacingMd),
        minVerticalPadding: tokens.spacingSmMd,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        elevation: tokens.elevationHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(color: tokens.outline),
        ),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: tokens.onSurface,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: tokens.onSurfaceMuted,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: tokens.surface,
        elevation: tokens.elevationHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusXl),
          ),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return tokens.onSurfaceMuted.withValues(alpha: 0.28);
          }
          if (states.contains(WidgetState.selected)) return tokens.primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(tokens.onPrimary),
        side: BorderSide(color: tokens.outlineStrong),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusXs),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? tokens.onPrimary
              : tokens.onSurfaceMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? tokens.primary
              : tokens.surfaceVariant;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: foregroundAccent,
        inactiveTrackColor: tokens.surfaceVariant,
        thumbColor: foregroundAccent,
        overlayColor: tokens.primary.withValues(alpha: 0.14),
        valueIndicatorColor: tokens.surface,
        valueIndicatorTextStyle:
            textTheme.labelMedium?.copyWith(color: tokens.onSurface),
      ),
    );
  }

  static ColorScheme _colorScheme(
    GymGenieTokens tokens,
    Brightness brightness,
  ) {
    return brightness == Brightness.dark
        ? ColorScheme.dark(
            primary: tokens.primary,
            onPrimary: tokens.onPrimary,
            primaryContainer: tokens.primaryContainer,
            onPrimaryContainer: tokens.onPrimaryContainer,
            secondary: tokens.secondary,
            onSecondary: tokens.onSecondary,
            secondaryContainer: tokens.energyContainer,
            onSecondaryContainer: tokens.onEnergyContainer,
            tertiary: tokens.success,
            onTertiary: tokens.onSuccess,
            tertiaryContainer: tokens.successContainer,
            onTertiaryContainer: tokens.onSuccessContainer,
            surface: tokens.surface,
            onSurface: tokens.onSurface,
            surfaceContainerHighest: tokens.surfaceVariant,
            outline: tokens.outline,
            outlineVariant: tokens.outlineStrong,
            error: tokens.error,
            onError: tokens.onError,
            errorContainer: tokens.errorContainer,
            onErrorContainer: tokens.onErrorContainer,
          )
        : ColorScheme.light(
            primary: tokens.primary,
            onPrimary: tokens.onPrimary,
            primaryContainer: tokens.primaryContainer,
            onPrimaryContainer: tokens.onPrimaryContainer,
            secondary: tokens.secondary,
            onSecondary: tokens.onSecondary,
            secondaryContainer: tokens.energyContainer,
            onSecondaryContainer: tokens.onEnergyContainer,
            tertiary: tokens.success,
            onTertiary: tokens.onSuccess,
            tertiaryContainer: tokens.successContainer,
            onTertiaryContainer: tokens.onSuccessContainer,
            surface: tokens.surface,
            onSurface: tokens.onSurface,
            surfaceContainerHighest: tokens.surfaceVariant,
            outline: tokens.outline,
            outlineVariant: tokens.outlineStrong,
            error: tokens.error,
            onError: tokens.onError,
            errorContainer: tokens.errorContainer,
            onErrorContainer: tokens.onErrorContainer,
          );
  }

  static TextTheme _textTheme(
    GymGenieTokens tokens,
    Brightness brightness, {
    required String fontFamily,
    required List<String> fontFallback,
  }) {
    TextStyle style({
      required double size,
      required double height,
      required FontWeight weight,
      Color? color,
    }) {
      return TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFallback,
        fontSize: size,
        height: height,
        fontWeight: weight,
        color: color ?? tokens.onSurface,
        letterSpacing: 0,
      );
    }

    return TextTheme(
      displayLarge: style(size: 36, height: 1.2, weight: FontWeight.w700),
      displayMedium: style(size: 32, height: 1.22, weight: FontWeight.w700),
      displaySmall: style(size: 28, height: 1.25, weight: FontWeight.w700),
      headlineLarge: style(size: 26, height: 1.28, weight: FontWeight.w700),
      headlineMedium: style(size: 22, height: 1.3, weight: FontWeight.w700),
      headlineSmall: style(size: 20, height: 1.32, weight: FontWeight.w700),
      titleLarge: style(size: 18, height: 1.35, weight: FontWeight.w700),
      titleMedium: style(size: 16, height: 1.38, weight: FontWeight.w600),
      titleSmall: style(size: 14, height: 1.4, weight: FontWeight.w600),
      bodyLarge: style(size: 16, height: 1.5, weight: FontWeight.w400),
      bodyMedium: style(size: 14, height: 1.48, weight: FontWeight.w400),
      bodySmall: style(
        size: 12,
        height: 1.45,
        weight: FontWeight.w400,
        color: tokens.onSurfaceMuted,
      ),
      labelLarge: style(size: 14, height: 1.35, weight: FontWeight.w600),
      labelMedium: style(size: 12, height: 1.35, weight: FontWeight.w600),
      labelSmall: style(size: 11, height: 1.35, weight: FontWeight.w500),
    );
  }

  static ButtonStyle _filledButtonStyle(
    GymGenieTokens tokens,
    TextTheme textTheme,
  ) {
    return ElevatedButton.styleFrom(
      backgroundColor: tokens.primary,
      disabledBackgroundColor: tokens.surfaceVariant,
      foregroundColor: tokens.onPrimary,
      disabledForegroundColor: tokens.onSurfaceMuted,
      minimumSize: Size(tokens.tapTarget, tokens.tapTarget),
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spacingLg,
        vertical: tokens.spacingSmMd,
      ),
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      textStyle: textTheme.labelLarge,
    ).copyWith(
      overlayColor: WidgetStateProperty.all(
        tokens.onPrimary.withValues(alpha: 0.1),
      ),
    );
  }
}
