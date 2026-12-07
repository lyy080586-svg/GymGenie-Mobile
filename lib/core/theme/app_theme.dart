/// GymGenie application theme.
///
/// Provides the premium athletic light and dark ThemeData system plus a
/// ThemeExtension-backed token layer for feature widgets.
library;

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Exact color values from GymGenie Web's Tailwind theme in
/// `GymGenie-Web/src/styles/index.css`.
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

  static const accent50 = Color(0xFFFDF4FF);
  static const accent100 = Color(0xFFFAE8FF);
  static const accent200 = Color(0xFFF5D0FE);
  static const accent300 = Color(0xFFF0ABFC);
  static const accent400 = Color(0xFFE879F9);
  static const accent500 = Color(0xFFD946EF);
  static const accent600 = Color(0xFFC026D3);
  static const accent700 = Color(0xFFA21CAF);
  static const accent800 = Color(0xFF86198F);
  static const accent900 = Color(0xFF701A75);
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
  static const success500 = Color(0xFF22C55E);
  static const success600 = Color(0xFF16A34A);
  static const success700 = Color(0xFF15803D);
  static const warning50 = Color(0xFFFFFBEB);
  static const warning500 = Color(0xFFF59E0B);
  static const warning600 = Color(0xFFD97706);
  static const danger50 = Color(0xFFFEF2F2);
  static const danger500 = Color(0xFFEF4444);
  static const danger600 = Color(0xFFDC2626);
  static const danger700 = Color(0xFFB91C1C);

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
    required this.surface,
    required this.surfaceVariant,
    required this.background,
    required this.error,
    required this.success,
    required this.warning,
    required this.onPrimary,
    required this.onSecondary,
    required this.onSurface,
    required this.onSurfaceMuted,
    required this.onError,
    required this.onSuccess,
    required this.onWarning,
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
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.radiusXl,
    required this.spacingXs,
    required this.spacingSm,
    required this.spacingMd,
    required this.spacingLg,
    required this.spacingXl,
    required this.tapTarget,
    required this.animationFast,
    required this.animationMedium,
    required this.animationSlow,
  });

  final Color primary;
  final Color secondary;
  final Color surface;
  final Color surfaceVariant;
  final Color background;
  final Color error;
  final Color success;
  final Color warning;
  final Color onPrimary;
  final Color onSecondary;
  final Color onSurface;
  final Color onSurfaceMuted;
  final Color onError;
  final Color onSuccess;
  final Color onWarning;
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
  final double radiusSm;
  final double radiusMd;
  final double radiusLg;
  final double radiusXl;
  final double spacingXs;
  final double spacingSm;
  final double spacingMd;
  final double spacingLg;
  final double spacingXl;
  final double tapTarget;
  final Duration animationFast;
  final Duration animationMedium;
  final Duration animationSlow;

  @override
  GymGenieTokens copyWith({
    Color? primary,
    Color? secondary,
    Color? surface,
    Color? surfaceVariant,
    Color? background,
    Color? error,
    Color? success,
    Color? warning,
    Color? onPrimary,
    Color? onSecondary,
    Color? onSurface,
    Color? onSurfaceMuted,
    Color? onError,
    Color? onSuccess,
    Color? onWarning,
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
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? radiusXl,
    double? spacingXs,
    double? spacingSm,
    double? spacingMd,
    double? spacingLg,
    double? spacingXl,
    double? tapTarget,
    Duration? animationFast,
    Duration? animationMedium,
    Duration? animationSlow,
  }) {
    return GymGenieTokens(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      background: background ?? this.background,
      error: error ?? this.error,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      onPrimary: onPrimary ?? this.onPrimary,
      onSecondary: onSecondary ?? this.onSecondary,
      onSurface: onSurface ?? this.onSurface,
      onSurfaceMuted: onSurfaceMuted ?? this.onSurfaceMuted,
      onError: onError ?? this.onError,
      onSuccess: onSuccess ?? this.onSuccess,
      onWarning: onWarning ?? this.onWarning,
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
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      radiusXl: radiusXl ?? this.radiusXl,
      spacingXs: spacingXs ?? this.spacingXs,
      spacingSm: spacingSm ?? this.spacingSm,
      spacingMd: spacingMd ?? this.spacingMd,
      spacingLg: spacingLg ?? this.spacingLg,
      spacingXl: spacingXl ?? this.spacingXl,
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
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      background: Color.lerp(background, other.background, t)!,
      error: Color.lerp(error, other.error, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceMuted: Color.lerp(
        onSurfaceMuted,
        other.onSurfaceMuted,
        t,
      )!,
      onError: Color.lerp(onError, other.onError, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineStrong: Color.lerp(outlineStrong, other.outlineStrong, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassStroke: Color.lerp(glassStroke, other.glassStroke, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      imageOverlayTop: Color.lerp(
        imageOverlayTop,
        other.imageOverlayTop,
        t,
      )!,
      imageOverlayBottom: Color.lerp(
        imageOverlayBottom,
        other.imageOverlayBottom,
        t,
      )!,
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
      radiusSm: _lerpDouble(radiusSm, other.radiusSm, t),
      radiusMd: _lerpDouble(radiusMd, other.radiusMd, t),
      radiusLg: _lerpDouble(radiusLg, other.radiusLg, t),
      radiusXl: _lerpDouble(radiusXl, other.radiusXl, t),
      spacingXs: _lerpDouble(spacingXs, other.spacingXs, t),
      spacingSm: _lerpDouble(spacingSm, other.spacingSm, t),
      spacingMd: _lerpDouble(spacingMd, other.spacingMd, t),
      spacingLg: _lerpDouble(spacingLg, other.spacingLg, t),
      spacingXl: _lerpDouble(spacingXl, other.spacingXl, t),
      tapTarget: _lerpDouble(tapTarget, other.tapTarget, t),
      animationFast: _lerpDuration(animationFast, other.animationFast, t),
      animationMedium: _lerpDuration(animationMedium, other.animationMedium, t),
      animationSlow: _lerpDuration(animationSlow, other.animationSlow, t),
    );
  }

  static double _lerpDouble(double a, double b, double t) {
    return lerpDouble(a, b, t)!;
  }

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
  GymGenieTokens get tokens => Theme.of(this).extension<GymGenieTokens>()!;
}

abstract final class AppTheme {
  static const Color primary = GymGeniePalette.primary600;
  static const Color secondary = GymGeniePalette.accent500;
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
    colors: [GymGeniePalette.primary600, GymGeniePalette.energy500],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [GymGeniePalette.accent600, GymGeniePalette.accent500],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 24.0;

  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;

  static const GymGenieTokens darkTokens = GymGenieTokens(
    primary: GymGeniePalette.primary600,
    secondary: GymGeniePalette.accent500,
    surface: GymGeniePalette.surface900,
    surfaceVariant: GymGeniePalette.surface800,
    background: GymGeniePalette.surface950,
    error: GymGeniePalette.danger600,
    success: GymGeniePalette.success500,
    warning: GymGeniePalette.warning500,
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onSurface: GymGeniePalette.surface100,
    onSurfaceMuted: GymGeniePalette.surface400,
    onError: Colors.white,
    onSuccess: GymGeniePalette.surface950,
    onWarning: GymGeniePalette.surface950,
    outline: GymGeniePalette.surface700,
    outlineStrong: GymGeniePalette.surface600,
    glassFill: Color(0xB31E293B),
    glassStroke: Color(0x3360A5FA),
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
        GymGeniePalette.surface950,
        GymGeniePalette.primary900,
        GymGeniePalette.primary800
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
        color: Color(0x66000000),
        blurRadius: 24,
        offset: Offset(0, 10),
      ),
    ],
    liftedShadow: [
      BoxShadow(
        color: Color(0x99000000),
        blurRadius: 36,
        offset: Offset(0, 18),
      ),
    ],
    elevationLow: 0,
    elevationMedium: 2,
    elevationHigh: 6,
    glassBlur: 14,
    radiusSm: radiusSm,
    radiusMd: radiusMd,
    radiusLg: radiusLg,
    radiusXl: radiusXl,
    spacingXs: spacingXs,
    spacingSm: spacingSm,
    spacingMd: spacingMd,
    spacingLg: spacingLg,
    spacingXl: spacingXl,
    tapTarget: 48,
    animationFast: Duration(milliseconds: 140),
    animationMedium: Duration(milliseconds: 240),
    animationSlow: Duration(milliseconds: 360),
  );

  static const GymGenieTokens lightTokens = GymGenieTokens(
    primary: GymGeniePalette.primary600,
    secondary: GymGeniePalette.accent600,
    surface: Colors.white,
    surfaceVariant: GymGeniePalette.surface100,
    background: GymGeniePalette.surface50,
    error: GymGeniePalette.danger600,
    success: GymGeniePalette.success700,
    warning: GymGeniePalette.warning600,
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onSurface: GymGeniePalette.surface900,
    onSurfaceMuted: GymGeniePalette.surface600,
    onError: Colors.white,
    onSuccess: Colors.white,
    onWarning: GymGeniePalette.surface950,
    outline: GymGeniePalette.surface200,
    outlineStrong: GymGeniePalette.surface400,
    glassFill: Color(0xD9FFFFFF),
    glassStroke: Color(0x332563EB),
    scrim: Color(0x66000000),
    imageOverlayTop: Color(0x4D000000),
    imageOverlayBottom: Color(0xB3000000),
    primaryGradient: LinearGradient(
      colors: [GymGeniePalette.primary600, GymGeniePalette.energy500],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    accentGradient: LinearGradient(
      colors: [GymGeniePalette.accent600, GymGeniePalette.accent500],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    surfaceGradient: LinearGradient(
      colors: [Colors.white, GymGeniePalette.surface50],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    heroGradient: LinearGradient(
      colors: [
        Colors.white,
        GymGeniePalette.primary50,
        GymGeniePalette.accent50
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
        color: Color(0x1F11170A),
        blurRadius: 18,
        offset: Offset(0, 8),
      ),
    ],
    liftedShadow: [
      BoxShadow(
        color: Color(0x2911170A),
        blurRadius: 32,
        offset: Offset(0, 16),
      ),
    ],
    elevationLow: 1,
    elevationMedium: 3,
    elevationHigh: 8,
    glassBlur: 12,
    radiusSm: radiusSm,
    radiusMd: radiusMd,
    radiusLg: radiusLg,
    radiusXl: radiusXl,
    spacingXs: spacingXs,
    spacingSm: spacingSm,
    spacingMd: spacingMd,
    spacingLg: spacingLg,
    spacingXl: spacingXl,
    tapTarget: 48,
    animationFast: Duration(milliseconds: 140),
    animationMedium: Duration(milliseconds: 240),
    animationSlow: Duration(milliseconds: 360),
  );

  static ThemeData get darkTheme => _themeData(darkTokens, Brightness.dark);

  static ThemeData get lightTheme => _themeData(lightTokens, Brightness.light);

  static GymGenieTokens tokensOf(BuildContext context) {
    return Theme.of(context).extension<GymGenieTokens>()!;
  }

  static BoxDecoration glassDecoration(
    GymGenieTokens tokens, {
    BorderRadius? borderRadius,
  }) {
    return BoxDecoration(
      color: tokens.glassFill,
      borderRadius: borderRadius ?? BorderRadius.circular(tokens.radiusLg),
      border: Border.all(color: tokens.glassStroke),
      boxShadow: tokens.softShadow,
    );
  }

  static ThemeData _themeData(GymGenieTokens tokens, Brightness brightness) {
    final textTheme = _textTheme(tokens, brightness);
    final colorScheme = _colorScheme(tokens, brightness);
    final foregroundAccent = tokens.primary;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.background,
      canvasColor: tokens.background,
      fontFamily: GoogleFonts.inter().fontFamily,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashColor: tokens.primary.withOpacity(0.12),
      highlightColor: tokens.primary.withOpacity(0.08),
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
        centerTitle: true,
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
        elevation: tokens.elevationHigh,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: tokens.glassFill,
        indicatorColor: tokens.primary.withOpacity(0.18),
        shadowColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return textTheme.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? foregroundAccent
                : tokens.onSurfaceMuted,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            color: states.contains(WidgetState.selected)
                ? foregroundAccent
                : tokens.onSurfaceMuted,
            size: 22,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: tokens.softShadow.first.color,
        elevation: tokens.elevationLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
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
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          side: BorderSide(color: tokens.outlineStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          textStyle: textTheme.labelLarge,
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            tokens.primary.withOpacity(0.1),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: foregroundAccent,
          minimumSize: Size(tokens.tapTarget, tokens.tapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
            tokens.primary.withOpacity(0.1),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surfaceVariant,
        iconColor: tokens.onSurfaceMuted,
        prefixIconColor: tokens.onSurfaceMuted,
        suffixIconColor: tokens.onSurfaceMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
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
          borderSide: BorderSide(color: tokens.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(color: tokens.error, width: 1.4),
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
        actionTextColor: tokens.primary,
        elevation: tokens.elevationMedium,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: tokens.surfaceVariant,
        selectedColor: tokens.primary.withOpacity(0.18),
        disabledColor: tokens.surfaceVariant.withOpacity(0.58),
        labelStyle: textTheme.labelMedium?.copyWith(color: tokens.onSurface),
        secondaryLabelStyle:
            textTheme.labelMedium?.copyWith(color: tokens.onPrimary),
        side: BorderSide(color: tokens.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusSm),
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 12,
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
            return tokens.onSurfaceMuted.withOpacity(0.28);
          }
          if (states.contains(WidgetState.selected)) return tokens.primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(tokens.onPrimary),
        side: BorderSide(color: tokens.outlineStrong),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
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
        overlayColor: tokens.primary.withOpacity(0.14),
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
            secondary: tokens.secondary,
            tertiary: tokens.success,
            surface: tokens.surface,
            error: tokens.error,
            onPrimary: tokens.onPrimary,
            onSecondary: tokens.onSecondary,
            onTertiary: tokens.onSuccess,
            onSurface: tokens.onSurface,
            onError: tokens.onError,
          )
        : ColorScheme.light(
            primary: tokens.primary,
            secondary: tokens.secondary,
            tertiary: tokens.success,
            surface: tokens.surface,
            error: tokens.error,
            onPrimary: tokens.onPrimary,
            onSecondary: tokens.onSecondary,
            onTertiary: tokens.onSuccess,
            onSurface: tokens.onSurface,
            onError: tokens.onError,
          );
  }

  static TextTheme _textTheme(
    GymGenieTokens tokens,
    Brightness brightness,
  ) {
    final baseTheme = brightness == Brightness.dark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);
    final base = GoogleFonts.interTextTheme(baseTheme.textTheme);

    TextStyle heading(TextStyle? style) {
      return GoogleFonts.montserrat(
        textStyle: style,
        color: tokens.onSurface,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      );
    }

    TextStyle body(TextStyle? style, {FontWeight? weight}) {
      return GoogleFonts.inter(
        textStyle: style,
        color: tokens.onSurface,
        fontWeight: weight ?? style?.fontWeight,
        letterSpacing: 0,
      );
    }

    return base.copyWith(
      displayLarge: heading(base.displayLarge),
      displayMedium: heading(base.displayMedium),
      displaySmall: heading(base.displaySmall),
      headlineLarge: heading(base.headlineLarge),
      headlineMedium: heading(base.headlineMedium),
      headlineSmall: heading(base.headlineSmall),
      titleLarge: heading(base.titleLarge),
      titleMedium: heading(base.titleMedium).copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleSmall: heading(base.titleSmall).copyWith(
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: body(base.bodyLarge),
      bodyMedium: body(base.bodyMedium),
      bodySmall: body(base.bodySmall).copyWith(
        color: tokens.onSurfaceMuted,
      ),
      labelLarge: body(base.labelLarge, weight: FontWeight.w700),
      labelMedium: body(base.labelMedium, weight: FontWeight.w600),
      labelSmall: body(base.labelSmall, weight: FontWeight.w600),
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
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      elevation: tokens.elevationMedium,
      shadowColor: tokens.primary.withOpacity(0.24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      textStyle: textTheme.labelLarge,
    ).copyWith(
      overlayColor: WidgetStateProperty.all(tokens.onPrimary.withOpacity(0.08)),
      elevation: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return 0;
        if (states.contains(WidgetState.pressed)) return tokens.elevationLow;
        return tokens.elevationMedium;
      }),
    );
  }
}
