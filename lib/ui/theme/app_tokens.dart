import 'dart:ui';

import 'package:flutter/material.dart';

/// ============================================================================
/// EXALERE CENTRAL DESIGN SYSTEM & STYLE TOKENS
/// ============================================================================
/// All visual variables (Colors, Spacing, Radii, Typography, Shadows, Motion)
/// are declared here in ONE central location.
///
/// If you want to change the overall look, feel, card roundness, padding,
/// or color schemes in the future, change these tokens here without needing
/// to modify hundreds of separate screen files!
/// ============================================================================

/// ----------------------------------------------------------------------------
/// 1. SPACING & LAYOUT TOKENS
/// ----------------------------------------------------------------------------
class AppSpacing {
  AppSpacing._();

  static const double none = 0.0;
  static const double xxs = 2.0;
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 48.0;

  // Convenient SizedBox gaps for Row / Column
  static const SizedBox gapXxs = SizedBox(width: xxs, height: xxs);
  static const SizedBox gapXs = SizedBox(width: xs, height: xs);
  static const SizedBox gapSm = SizedBox(width: sm, height: sm);
  static const SizedBox gapMd = SizedBox(width: md, height: md);
  static const SizedBox gapLg = SizedBox(width: lg, height: lg);
  static const SizedBox gapXl = SizedBox(width: xl, height: xl);
  static const SizedBox gapXxl = SizedBox(width: xxl, height: xxl);
  static const SizedBox gapXxxl = SizedBox(width: xxxl, height: xxxl);

  // Standard Edge Insets
  static const EdgeInsets paddingXs = EdgeInsets.all(xs);
  static const EdgeInsets paddingSm = EdgeInsets.all(sm);
  static const EdgeInsets paddingMd = EdgeInsets.all(md);
  static const EdgeInsets paddingLg = EdgeInsets.all(lg);
  static const EdgeInsets paddingXl = EdgeInsets.all(xl);
  static const EdgeInsets paddingXxl = EdgeInsets.all(xxl);

  // Screen Padding Helpers
  static const EdgeInsets screenMobile = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );
  static const EdgeInsets screenTv = EdgeInsets.symmetric(
    horizontal: 40,
    vertical: 24,
  );
  static const EdgeInsets screenDesktop = EdgeInsets.symmetric(
    horizontal: 32,
    vertical: 20,
  );

  static EdgeInsets screen(bool isTv) => isTv ? screenTv : screenMobile;
}

/// ----------------------------------------------------------------------------
/// 2. BORDER RADII & CORNER TOKENS
/// ----------------------------------------------------------------------------
class AppRadius {
  AppRadius._();

  static const double none = 0.0;
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 28.0;
  static const double pill = 999.0;

  // Radius objects
  static const Radius rXs = Radius.circular(xs);
  static const Radius rSm = Radius.circular(sm);
  static const Radius rMd = Radius.circular(md);
  static const Radius rLg = Radius.circular(lg);
  static const Radius rXl = Radius.circular(xl);
  static const Radius rXxl = Radius.circular(xxl);
  static const Radius rPill = Radius.circular(pill);

  // BorderRadius objects
  static const BorderRadius borderNone = BorderRadius.zero;
  static const BorderRadius borderXs = BorderRadius.all(rXs);
  static const BorderRadius borderSm = BorderRadius.all(rSm);
  static const BorderRadius borderMd = BorderRadius.all(rMd);
  static const BorderRadius borderLg = BorderRadius.all(rLg);
  static const BorderRadius borderXl = BorderRadius.all(rXl);
  static const BorderRadius borderXxl = BorderRadius.all(rXxl);
  static const BorderRadius borderPill = BorderRadius.all(rPill);
}

/// ----------------------------------------------------------------------------
/// CORNER STYLE GEOMETRY ENUM
/// ----------------------------------------------------------------------------
/// Controls the corner geometry globally (smooth rounded, crisp sharp 90-deg,
/// or angled cut/beveled corners).
/// ----------------------------------------------------------------------------
enum CornerStyle {
  /// Smooth rounded corners (default modern streaming UI)
  rounded,

  /// Crisp 90-degree squared corners (minimalist / architectural)
  sharp,

  /// Angled beveled/chamfered corners (sci-fi / cyberpunk / tactical)
  cut,
}

/// ----------------------------------------------------------------------------
/// SURFACE MORPHISM & CARD MATERIAL AESTHETICS ENUM
/// ----------------------------------------------------------------------------
/// Controls the material effect rendered by cards, containers, and dialogs.
/// ----------------------------------------------------------------------------
enum SurfaceMorphism {
  /// Sleek dark elevated surface with subtle border (default cinema luxury)
  standard,

  /// Apple VisionOS inspired frosted glass: translucent blur, specular highlight
  glass,

  /// Soft extruded dual-directional shadows (top-left highlight + bottom-right shadow)
  neomorphic,

  /// 3D puffy pillowy depth, inner glow/sheen, and plush diffused drop shadows
  clay,
}

/// ----------------------------------------------------------------------------
/// FONT SIZES REFERENCE TOKENS
/// ----------------------------------------------------------------------------
class AppFontSize {
  AppFontSize._();

  static const double hero = 32.0;
  static const double sectionHeading = 20.0;
  static const double title = 16.0;
  static const double subtitle = 14.0;
  static const double body = 14.0;
  static const double caption = 12.0;
  static const double badge = 11.0;
  static const double button = 15.0;
  static const double tiny = 9.0;
}

/// ----------------------------------------------------------------------------
/// 3. MOTION & ANIMATION TOKENS
/// ----------------------------------------------------------------------------
class AppMotion {
  AppMotion._();

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration backdropCrossfade = Duration(milliseconds: 500);

  static const Curve curveDefault = Curves.easeInOutCubic;
  static const Curve curveEaseOut = Curves.easeOutCubic;
  static const Curve curveBounce = Curves.easeOutBack;

  // Interactive Scales
  static const double tvFocusScale = 1.06;
  static const double desktopHoverScale = 1.02;
  static const double buttonPressScale = 0.96;
}

/// ----------------------------------------------------------------------------
/// 4. TYPOGRAPHY HIERARCHY
/// ----------------------------------------------------------------------------
class AppTypography {
  AppTypography._();

  static const TextStyle heroTitle = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.2,
    color: Colors.white,
  );

  static const TextStyle sectionHeading = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: Colors.white,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    overflow: TextOverflow.ellipsis,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: Color(0xFFC9D1D9),
    height: 1.4,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: Color(0xFF8B949E),
  );

  static const TextStyle badge = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    color: Colors.white,
  );

  static const TextStyle button = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );
}

/// ----------------------------------------------------------------------------
/// 5. SHADOWS, ELEVATION & GLOW TOKENS
/// ----------------------------------------------------------------------------
class AppShadows {
  AppShadows._();

  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4)),
  ];

  static List<BoxShadow> tvFocusGlow(Color glowColor) => [
    BoxShadow(
      color: glowColor.withValues(alpha: 0.5),
      blurRadius: 20,
      spreadRadius: 2,
      offset: const Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> modal = [
    BoxShadow(
      color: Color(0x80000000),
      blurRadius: 30,
      spreadRadius: 4,
      offset: Offset(0, 10),
    ),
  ];
}

/// ----------------------------------------------------------------------------
/// 6. DYNAMIC THEME EXTENSION (APP DESIGN TOKENS)
/// ----------------------------------------------------------------------------
/// Allows complete theme switching dynamically at runtime.
/// Access anywhere in widget tree with: `context.tokens.<property>`
/// ----------------------------------------------------------------------------
@immutable
/// Shared stroke widths so cards, rows, chips and dialogs use one border
/// thickness instead of 0.6-1.6 px scattered across widgets.
abstract final class AppStroke {
  /// Default border for cards, rows, chips, dialogs and toggles.
  static const double border = 1.0;

  /// Focus ring / selected outline. One step heavier, never arbitrary.
  static const double focus = 2.5;
}

class AppDesignTokens extends ThemeExtension<AppDesignTokens> {
  final Color canvasBackground;
  final Color surfaceCard;
  final Color surfaceElevated;
  final Color surfaceGlass;
  final Color borderSubtle;

  /// Border colour that marks a *persistently active* surface, such as the
  /// selected tab or the chosen option in a picker.
  final Color borderFocus;

  /// Colour of the transient cursor ring drawn around the element that
  /// currently holds D-Pad / keyboard focus.
  ///
  /// Deliberately distinct from [primaryAccent] and [borderFocus]: a focused
  /// item and a selected item must never read as the same thing. Focus is a
  /// bright neutral ring, selection is an accent fill.
  final Color focusRing;
  final Color primaryAccent;
  final Color secondaryAccent;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color liveColor;
  final Color vipColor;
  final Color errorColor;
  final LinearGradient heroGradient;
  final LinearGradient scrimGradient;
  final double cardRadius;
  final CornerStyle cornerStyle;
  final SurfaceMorphism surfaceMorphism;
  final String? fontFamily;

  const AppDesignTokens({
    required this.canvasBackground,
    required this.surfaceCard,
    required this.surfaceElevated,
    required this.surfaceGlass,
    required this.borderSubtle,
    required this.borderFocus,
    Color? focusRing,
    required this.primaryAccent,
    required this.secondaryAccent,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.liveColor,
    required this.vipColor,
    required this.errorColor,
    required this.heroGradient,
    required this.scrimGradient,
    this.cardRadius = AppRadius.md,
    this.cornerStyle = CornerStyle.rounded,
    this.surfaceMorphism = SurfaceMorphism.standard,
    this.fontFamily,
  }) : focusRing = focusRing ?? textPrimary;

  /// Dynamic border radii driven by the active theme's cardRadius & cornerStyle:
  BorderRadius get borderRadiusXs => cornerStyle == CornerStyle.sharp
      ? BorderRadius.zero
      : BorderRadius.circular((cardRadius * 0.35).clamp(2.0, 12.0));
  BorderRadius get borderRadiusSm => cornerStyle == CornerStyle.sharp
      ? BorderRadius.zero
      : BorderRadius.circular((cardRadius * 0.65).clamp(4.0, 20.0));
  BorderRadius get borderRadiusMd => cornerStyle == CornerStyle.sharp
      ? BorderRadius.zero
      : BorderRadius.circular(cardRadius);
  BorderRadius get borderRadiusLg => cornerStyle == CornerStyle.sharp
      ? BorderRadius.zero
      : BorderRadius.circular(cardRadius * 1.35);
  BorderRadius get borderRadiusPill => cornerStyle == CornerStyle.sharp
      ? BorderRadius.zero
      : BorderRadius.circular(999.0);

  /// Shadow base color aligned with theme canvas
  Color get shadowColor => canvasBackground;

  /// OutlinedBorder tokens honoring the active CornerStyle (rounded, sharp, or cut/beveled):
  OutlinedBorder get shapeXs =>
      getShapeBorder(radius: (cardRadius * 0.35).clamp(2.0, 12.0));
  OutlinedBorder get shapeSm =>
      getShapeBorder(radius: (cardRadius * 0.65).clamp(4.0, 20.0));
  OutlinedBorder get shapeMd => getShapeBorder(radius: cardRadius);
  OutlinedBorder get shapeLg => getShapeBorder(radius: cardRadius * 1.35);
  OutlinedBorder get shapePill => getShapePill();

  /// OutlinedBorder pill token with optional BorderSide honoring the active CornerStyle
  OutlinedBorder getShapePill({BorderSide? side}) {
    final effSide = side ?? BorderSide.none;
    switch (cornerStyle) {
      case CornerStyle.sharp:
        return RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: effSide,
        );
      case CornerStyle.cut:
        return AdaptiveBevelBorder(
          side: effSide,
          fraction: 0.26,
          maxCut: 1000.0,
        );
      case CornerStyle.rounded:
        return StadiumBorder(side: effSide);
    }
  }

  /// Returns a Widget that clips its child to the active corner geometry (rounded, sharp, or cut/beveled)
  Widget clipShape({
    required Widget child,
    double? radius,
    Clip clipBehavior = Clip.antiAlias,
  }) {
    final shape = getShapeBorder(radius: radius);
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      clipBehavior: clipBehavior,
      child: child,
    );
  }

  /// Returns the appropriate OutlinedBorder honoring the active CornerStyle (rounded, sharp, or cut/beveled)
  OutlinedBorder getShapeBorder({double? radius, BorderSide? side}) {
    final effRadius = radius ?? cardRadius;
    final effSide = side ?? BorderSide.none;
    switch (cornerStyle) {
      case CornerStyle.sharp:
        return RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: effSide,
        );
      case CornerStyle.cut:
        // 999 is the "pill" sentinel: cut half the short side for an
        // eight-corner pill. Other boxes get a chamfer proportional to their
        // size, so chips stay small and cards stay generous.
        if (effRadius >= 500) {
          return AdaptiveBevelBorder(
            side: effSide,
            fraction: 0.26,
            maxCut: 1000.0,
          );
        }
        return AdaptiveBevelBorder(side: effSide);
      case CornerStyle.rounded:
        return RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(effRadius),
          side: effSide,
        );
    }
  }

  /// Returns the dynamic BorderRadiusGeometry honoring the active CornerStyle
  BorderRadiusGeometry getBorderRadiusGeometry({double? radius}) {
    if (cornerStyle == CornerStyle.sharp) {
      return BorderRadius.zero;
    }
    return BorderRadius.circular(radius ?? cardRadius);
  }

  /// Generates a ShapeDecoration capable of rendering sharp, rounded, or cut (beveled) corners with morphism
  ShapeDecoration getShapeDecoration({
    Color? color,
    BorderSide? side,
    double? radius,
    List<BoxShadow>? shadows,
    Gradient? gradient,
  }) {
    final baseColor = color ?? surfaceCard;
    final effShadows = shadows ?? getCardShadows();

    switch (surfaceMorphism) {
      case SurfaceMorphism.glass:
        return ShapeDecoration(
          shape: getShapeBorder(
            radius: radius,
            side:
                side ??
                BorderSide(
                  color: textPrimary.withValues(alpha: 0.18),
                  width: AppStroke.border,
                ),
          ),
          shadows: effShadows,
          gradient:
              gradient ??
              LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  baseColor.withValues(alpha: 0.70),
                  baseColor.withValues(alpha: 0.45),
                ],
              ),
        );
      case SurfaceMorphism.neomorphic:
        return ShapeDecoration(
          color: gradient != null ? null : baseColor,
          shape: getShapeBorder(
            radius: radius,
            side:
                side ??
                BorderSide(
                  color: textPrimary.withValues(alpha: 0.08),
                  width: AppStroke.border,
                ),
          ),
          shadows: effShadows,
          gradient: gradient,
        );
      case SurfaceMorphism.clay:
        return ShapeDecoration(
          color: gradient != null ? null : baseColor,
          shape: getShapeBorder(
            radius: radius,
            side:
                side ??
                BorderSide(
                  color: textPrimary.withValues(alpha: 0.16),
                  width: AppStroke.border,
                ),
          ),
          shadows: effShadows,
          gradient: gradient,
        );
      case SurfaceMorphism.standard:
        return ShapeDecoration(
          color: gradient != null ? null : baseColor,
          shape: getShapeBorder(
            radius: radius,
            side:
                side ??
                BorderSide(color: borderSubtle, width: AppStroke.border),
          ),
          shadows: effShadows,
          gradient: gradient,
        );
    }
  }

  /// Morphism-aware shadow list for cards and surfaces
  List<BoxShadow> getCardShadows({Color? shadowBaseColor}) {
    final sColor = shadowBaseColor ?? shadowColor;
    switch (surfaceMorphism) {
      case SurfaceMorphism.glass:
        return [
          BoxShadow(
            color: sColor.withValues(alpha: 0.45),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ];
      case SurfaceMorphism.neomorphic:
        return [
          // Top-left specular highlight
          BoxShadow(
            color: textPrimary.withValues(alpha: 0.14),
            offset: const Offset(-4, -4),
            blurRadius: 8,
          ),
          // Bottom-right cast shadow
          BoxShadow(
            color: sColor.withValues(alpha: 0.85),
            offset: const Offset(5, 5),
            blurRadius: 12,
          ),
        ];
      case SurfaceMorphism.clay:
        return [
          // Bottom deep drop shadow
          BoxShadow(
            color: sColor.withValues(alpha: 0.80),
            offset: const Offset(0, 10),
            blurRadius: 18,
            spreadRadius: 1,
          ),
          // Top highlight shadow
          BoxShadow(
            color: textPrimary.withValues(alpha: 0.12),
            offset: const Offset(0, -2),
            blurRadius: 4,
          ),
        ];
      case SurfaceMorphism.standard:
        return [
          BoxShadow(
            color: sColor.withValues(alpha: 0.4),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ];
    }
  }

  @override
  AppDesignTokens copyWith({
    Color? canvasBackground,
    Color? surfaceCard,
    Color? surfaceElevated,
    Color? surfaceGlass,
    Color? borderSubtle,
    Color? borderFocus,
    Color? focusRing,
    Color? primaryAccent,
    Color? secondaryAccent,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? liveColor,
    Color? vipColor,
    Color? errorColor,
    LinearGradient? heroGradient,
    LinearGradient? scrimGradient,
    double? cardRadius,
    CornerStyle? cornerStyle,
    SurfaceMorphism? surfaceMorphism,
    String? fontFamily,
  }) {
    return AppDesignTokens(
      canvasBackground: canvasBackground ?? this.canvasBackground,
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceGlass: surfaceGlass ?? this.surfaceGlass,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderFocus: borderFocus ?? this.borderFocus,
      focusRing: focusRing ?? this.focusRing,
      primaryAccent: primaryAccent ?? this.primaryAccent,
      secondaryAccent: secondaryAccent ?? this.secondaryAccent,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      liveColor: liveColor ?? this.liveColor,
      vipColor: vipColor ?? this.vipColor,
      errorColor: errorColor ?? this.errorColor,
      heroGradient: heroGradient ?? this.heroGradient,
      scrimGradient: scrimGradient ?? this.scrimGradient,
      cardRadius: cardRadius ?? this.cardRadius,
      cornerStyle: cornerStyle ?? this.cornerStyle,
      surfaceMorphism: surfaceMorphism ?? this.surfaceMorphism,
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }

  @override
  AppDesignTokens lerp(ThemeExtension<AppDesignTokens>? other, double t) {
    if (other is! AppDesignTokens) return this;
    return AppDesignTokens(
      canvasBackground: Color.lerp(
        canvasBackground,
        other.canvasBackground,
        t,
      )!,
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceGlass: Color.lerp(surfaceGlass, other.surfaceGlass, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderFocus: Color.lerp(borderFocus, other.borderFocus, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
      primaryAccent: Color.lerp(primaryAccent, other.primaryAccent, t)!,
      secondaryAccent: Color.lerp(secondaryAccent, other.secondaryAccent, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      liveColor: Color.lerp(liveColor, other.liveColor, t)!,
      vipColor: Color.lerp(vipColor, other.vipColor, t)!,
      errorColor: Color.lerp(errorColor, other.errorColor, t)!,
      heroGradient: LinearGradient.lerp(heroGradient, other.heroGradient, t)!,
      scrimGradient: LinearGradient.lerp(
        scrimGradient,
        other.scrimGradient,
        t,
      )!,
      cardRadius: lerpDouble(cardRadius, other.cardRadius, t)!,
      cornerStyle: t < 0.5 ? cornerStyle : other.cornerStyle,
      surfaceMorphism: t < 0.5 ? surfaceMorphism : other.surfaceMorphism,
      fontFamily: t < 0.5 ? fontFamily : other.fontFamily,
    );
  }
}

/// ----------------------------------------------------------------------------
/// 7. BUILD CONTEXT EXTENSION HELPER
/// ----------------------------------------------------------------------------
/// Enables writing `context.tokens.primaryAccent` or `context.tokens.surfaceCard`
/// anywhere in your Flutter widget tree cleanly and safely.
/// ----------------------------------------------------------------------------
extension AppThemeContextExtension on BuildContext {
  AppDesignTokens get tokens {
    final themeTokens = Theme.of(this).extension<AppDesignTokens>();
    return themeTokens ?? AppDefaultTokens.value;
  }
}

class AppDefaultTokens {
  AppDefaultTokens._();

  static const AppDesignTokens value = AppDesignTokens(
    canvasBackground: Color(0xFF08090C),
    surfaceCard: Color(0xFF14171E),
    surfaceElevated: Color(0xFF1E232E),
    surfaceGlass: Color(0x9914171E),
    borderSubtle: Color(0xFF222836),
    borderFocus: Color(0xFFE50914),
    focusRing: Color(0xFFFFFFFF),
    primaryAccent: Color(0xFFE50914),
    secondaryAccent: Color(0xFF00D2FF),
    textPrimary: Colors.white,
    textSecondary: Color(0xFFC9D1D9),
    textMuted: Color(0xFF8B949E),
    liveColor: Color(0xFF10B981),
    vipColor: Color(0xFFFFB800),
    errorColor: Color(0xFFE50914),
    heroGradient: LinearGradient(
      colors: [Color(0xFFE50914), Color(0xFFB81D24)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    scrimGradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.transparent, Color(0xCC08090C), Color(0xFF08090C)],
    ),
  );
}

typedef AppTokens = AppDesignTokens;

/// A beveled rectangle whose chamfer scales with the box it paints.
///
/// `BeveledRectangleBorder` needs a fixed radius: 16 px on a 28 px chip clamps
/// to half the height and paints a diamond, while on a 400 px card the same
/// radius is barely visible. This border derives the cut from the shortest side
/// of the paint rect, so small controls get a small chamfer and cards a larger
/// one, and the four cuts can never overlap (fraction <= 0.5).
class AdaptiveBevelBorder extends OutlinedBorder {
  const AdaptiveBevelBorder({
    super.side,
    this.fraction = 0.08,
    this.minCut = 3.0,
    this.maxCut = 10.0,
  });

  /// Fraction of the shortest side cut off at each corner. 0.5 makes a pill
  /// collapse into an eight-corner chamfer.
  final double fraction;
  final double minCut;
  final double maxCut;

  double cutFor(Size size) =>
      (size.shortestSide * fraction).clamp(minCut, maxCut);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final cut = cutFor(rect.size);
    final left = rect.left;
    final top = rect.top;
    final right = rect.right;
    final bottom = rect.bottom;
    return Path()
      ..moveTo(left + cut, top)
      ..lineTo(right - cut, top)
      ..lineTo(right, top + cut)
      ..lineTo(right, bottom - cut)
      ..lineTo(right - cut, bottom)
      ..lineTo(left + cut, bottom)
      ..lineTo(left, bottom - cut)
      ..lineTo(left, top + cut)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect.deflate(side.width / 2));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width <= 0) return;
    canvas.drawPath(
      getOuterPath(rect.deflate(side.width / 2)),
      side.toPaint()..style = PaintingStyle.stroke,
    );
  }

  @override
  ShapeBorder scale(double t) => AdaptiveBevelBorder(
    side: side.scale(t),
    fraction: fraction,
    minCut: minCut,
    maxCut: maxCut,
  );

  @override
  OutlinedBorder copyWith({BorderSide? side}) => AdaptiveBevelBorder(
    side: side ?? this.side,
    fraction: fraction,
    minCut: minCut,
    maxCut: maxCut,
  );

  @override
  bool operator ==(Object other) =>
      other is AdaptiveBevelBorder &&
      other.side == side &&
      other.fraction == fraction &&
      other.minCut == minCut &&
      other.maxCut == maxCut;

  @override
  int get hashCode => Object.hash(side, fraction, minCut, maxCut);
}

/// Curated app-wide accent choices. The first four preserve the original
/// semantic colors (primary, secondary, VIP amber, live green); the rest add
/// vivid streaming-oriented accents that work in both dark and light themes.
class AppAccentPalette {
  AppAccentPalette._();

  static const List<String> names = [
    'Crimson',
    'Cyan',
    'Amber',
    'Emerald',
    'Violet',
    'Pink',
    'Blue',
    'Orange',
    'Teal',
    'Lime',
    'Indigo',
    'Gold',
  ];

  static const List<Color> darkColors = [
    Color(0xFFE50914),
    Color(0xFF00D2FF),
    Color(0xFFFFB800),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF3B82F6),
    Color(0xFFF97316),
    Color(0xFF14B8A6),
    Color(0xFF84CC16),
    Color(0xFF6366F1),
    Color(0xFFEAB308),
  ];

  static const List<Color> lightColors = [
    Color(0xFFE50914),
    Color(0xFF0969DA),
    Color(0xFF9A6700),
    Color(0xFF1A7F37),
    Color(0xFF7C3AED),
    Color(0xFFDB2777),
    Color(0xFF2563EB),
    Color(0xFFEA580C),
    Color(0xFF0D9488),
    Color(0xFF4D7C0F),
    Color(0xFF4F46E5),
    Color(0xFFB45309),
  ];

  static int get count => names.length;

  static String nameAt(int index) => names[index % count];

  static Color colorAt(int index, Brightness brightness) {
    final colors = brightness == Brightness.dark ? darkColors : lightColors;
    return colors[index % colors.length];
  }
}
