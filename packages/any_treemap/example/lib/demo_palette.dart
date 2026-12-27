import 'package:material_ui/material_ui.dart' show Color, ColorScheme;

abstract final class DemoColors {
  static const blue = Color(0xFF355CDE);
  static const green = Color(0xFF26754F);
  static const gray = Color(0xFF5F6878);
  static const darkBlue = Color(0xFF1A3281);
  static const darkGreen = Color(0xFF12412A);
  static const darkGray = Color(0xFF343943);
  static const background = Color(0xFFFFFFFF);

  static const text = darkGray;
  static const onText = background;
  static const divider = Color(0x295F6878); // Gray at 16%.
  static const blueTint = Color(0x29355CDE); // Blue at 16%.
  static final canvas = tint(blue, .06);

  // Opaque fills keep the same shade when cards and charts overlap.
  static Color tint(Color color, double opacity) => Color.alphaBlend(color.withValues(alpha: opacity), background);

  static final scheme = ColorScheme.fromSeed(
    seedColor: blue,
    primary: blue,
    onPrimary: onText,
    secondary: green,
    onSecondary: onText,
    primaryContainer: tint(blue, .16),
    onPrimaryContainer: text,
    secondaryContainer: tint(green, .16),
    onSecondaryContainer: text,
    surface: background,
    onSurface: text,
    onSurfaceVariant: gray,
    surfaceContainerLow: canvas,
    outline: gray,
    outlineVariant: tint(gray, .16),
  );
}
