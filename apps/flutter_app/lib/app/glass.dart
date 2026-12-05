import 'dart:ui';

import 'package:flutter/material.dart';

/// Shared frosted-glass design tokens.
///
/// The app keeps Material widgets for behavior, but paints its own translucent
/// surfaces instead of relying on stock Material elevation.
abstract final class GlassTokens {
  /// Impeller on Windows currently erases content behind a BackdropFilter on
  /// some GPUs (flutter/flutter#192918), so the shipped default is the
  /// translucent "frosted" surface without the live backdrop blur. The blur
  /// path can be re-enabled with `--dart-define=GLASS_BLUR=true` once the
  /// renderer bug is fixed.
  static const bool enableBlur = bool.fromEnvironment(
    'GLASS_BLUR',
    defaultValue: false,
  );

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color tint(
    BuildContext context, {
    double light = 0.40,
    double dark = 0.07,
  }) {
    return isDark(context)
        ? Colors.white.withValues(alpha: dark)
        : Colors.white.withValues(alpha: light);
  }

  static Color border(BuildContext context) {
    return isDark(context)
        ? Colors.white.withValues(alpha: 0.13)
        : Colors.white.withValues(alpha: 0.72);
  }

  static Color highlight(BuildContext context) {
    return isDark(context)
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.55);
  }

  static List<BoxShadow> shadow(BuildContext context) {
    return isDark(context)
        ? const <BoxShadow>[
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 34,
              offset: Offset(0, 16),
            ),
          ]
        : const <BoxShadow>[
            BoxShadow(
              color: Color(0x2B3B1E78),
              blurRadius: 30,
              offset: Offset(0, 14),
            ),
          ];
  }
}

/// A clipped backdrop blur with a translucent fill, hairline border and soft
/// shadow. Used for the sidebar, inspector, toolbars, table and editor panels.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 24,
    this.blur = 26,
    this.tint,
    this.borderColor,
    this.shadow = true,
    this.gradient = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blur;
  final Color? tint;
  final Color? borderColor;
  final bool shadow;
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final dark = GlassTokens.isDark(context);
    final fill = tint ?? GlassTokens.tint(context);
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: shadow ? GlassTokens.shadow(context) : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: _surface(context, radius, fill, dark),
        ),
      ),
    );
  }

  Widget _surface(
    BuildContext context,
    BorderRadius radius,
    Color fill,
    bool dark,
  ) {
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: fill,
        border: Border.all(
          color: borderColor ?? GlassTokens.border(context),
          width: 1,
        ),
        gradient: gradient
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Colors.white.withValues(alpha: dark ? 0.10 : 0.34),
                  Colors.white.withValues(alpha: dark ? 0.015 : 0.10),
                ],
              )
            : null,
      ),
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
    if (!GlassTokens.enableBlur || blur <= 0) return surface;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      child: surface,
    );
  }
}

/// Ambient gradient and coloured light blobs behind the whole application.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const <Color>[
                      Color(0xFF070A12),
                      Color(0xFF0D1020),
                      Color(0xFF120C1C),
                    ]
                  : const <Color>[
                      Color(0xFFE9E3FF),
                      Color(0xFFF4ECFF),
                      Color(0xFFFFE8F2),
                    ],
            ),
          ),
        ),
        Positioned(
          top: -180,
          left: -120,
          child: _Blob(
            color: dark
                ? const Color(0xFF2563EB).withValues(alpha: 0.34)
                : const Color(0xFF6D5BFF).withValues(alpha: 0.30),
            size: 520,
          ),
        ),
        Positioned(
          top: 80,
          right: -160,
          child: _Blob(
            color: dark
                ? const Color(0xFF8B5CF6).withValues(alpha: 0.30)
                : const Color(0xFFF472B6).withValues(alpha: 0.28),
            size: 560,
          ),
        ),
        Positioned(
          bottom: -220,
          left: 220,
          child: _Blob(
            color: dark
                ? const Color(0xFF06B6D4).withValues(alpha: 0.20)
                : const Color(0xFF38BDF8).withValues(alpha: 0.30),
            size: 620,
          ),
        ),
        child,
      ],
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 90, sigmaY: 90),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[color, color.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
