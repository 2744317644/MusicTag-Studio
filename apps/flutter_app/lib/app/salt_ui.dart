import 'package:flutter/material.dart';

/// SaltUI-inspired design tokens.
///
/// The values mirror SaltUI's desktop palette and geometry: a neutral canvas,
/// flat sub-surfaces, a single blue highlight, 4/6/10 dp shapes and compact
/// 14 sp typography. The visual language is deliberately quieter than the
/// previous glass theme.
abstract final class SaltPalette {
  static const Color highlight = Color(0xFF0470E6);
  static const Color highlightDark = Color(0xFF0088FF);
  static const Color textLight = Color(0xFF1E1715);
  static const Color textDark = Color(0xFFEBEEF1);
  static const Color subTextLight = Color(0xFF8C8C8C);
  static const Color subTextDark = Color(0xFFAEB5BD);
  static const Color canvasLight = Color(0xFFF3F3F3);
  static const Color canvasDark = Color(0xFF202020);
  static const Color popupLight = Colors.white;
  static const Color popupDark = Color(0xFF303030);
}

/// A flat SaltUI surface: one background, one hairline stroke, no gradients.
class SaltPanel extends StatelessWidget {
  const SaltPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
    this.radius = 10,
    this.color,
    this.borderColor,
    this.border = true,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final bool border;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final resolved = color ?? scheme.surfaceContainer;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: resolved,
        borderRadius: BorderRadius.circular(radius),
        border: border
            ? Border.all(color: borderColor ?? scheme.outlineVariant, width: 1)
            : null,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Compact section label used above grouped settings, matching SaltUI's
/// 12 sp secondary caption.
class SaltSectionLabel extends StatelessWidget {
  const SaltSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
