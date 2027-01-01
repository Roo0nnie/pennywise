import 'package:flutter/material.dart';

/// Design tokens of the Tipidly look: black and white glass with a single
/// lime accent.
@immutable
class PwPalette extends ThemeExtension<PwPalette> {
  const PwPalette({
    required this.ink,
    required this.dim,
    required this.muted,
    required this.faded,
    required this.accent,
    required this.accentFill,
    required this.onAccent,
    required this.hero,
    required this.up,
    required this.over,
    required this.warn,
    required this.glass,
    required this.glassLine,
    required this.panel,
    required this.panelLine,
    required this.navBar,
    required this.background,
    required this.blobs,
  });

  /// [accent] is the accent as text or an icon on the page background: lime on
  /// black, a deep olive on white. [accentFill] is the lime itself, for fills,
  /// with [onAccent] on top of it.
  final Color ink, dim, muted, faded, accent, accentFill, onAccent, hero;
  final Color up, over, warn, glass, glassLine, panel, panelLine, navBar;
  final List<Color> background;

  /// Soft glows behind the page; they give the glass something to blur.
  final List<Color> blobs;

  static const dark = PwPalette(
    ink: Color(0xFFFFFFFF),
    dim: Color(0xFFE8E8EA),
    muted: Color(0xFFB4B4BB),
    faded: Color(0xFF9A9AA2),
    accent: Color(0xFFD4F54A),
    accentFill: Color(0xFFD4F54A),
    onAccent: Color(0xFF0B0B0D),
    hero: Color(0xFFFFFFFF),
    up: Color(0xFF4FE0A0),
    over: Color(0xFFFF9C9C),
    warn: Color(0xFFFFC46B),
    glass: Color(0x14FFFFFF),
    glassLine: Color(0x29FFFFFF),
    panel: Color(0x17FFFFFF),
    panelLine: Color(0x26FFFFFF),
    navBar: Color(0x99161618),
    background: [
      Color(0xFF17171A),
      Color(0xFF111113),
      Color(0xFF0B0B0D),
      Color(0xFF070708),
      Color(0xFF050506),
    ],
    blobs: [Color(0x38D4F54A), Color(0x24FFFFFF), Color(0x1FB6C2FF)],
  );

  static const light = PwPalette(
    ink: Color(0xFF0B0B0D),
    dim: Color(0xFF2B2B30),
    muted: Color(0xFF4F4F56),
    faded: Color(0xFF66666E),
    accent: Color(0xFF4A5E00),
    accentFill: Color(0xFFC8EC3A),
    onAccent: Color(0xFF0B0B0D),
    hero: Color(0xFF0B0B0D),
    up: Color(0xFF0B6B3F),
    over: Color(0xFFA3201A),
    warn: Color(0xFF7A4B00),
    glass: Color(0x99FFFFFF),
    glassLine: Color(0x1F000000),
    panel: Color(0xA6FFFFFF),
    panelLine: Color(0x1A000000),
    navBar: Color(0xCCFFFFFF),
    background: [
      Color(0xFFFFFFFF),
      Color(0xFFF7F7F9),
      Color(0xFFEFEFF2),
      Color(0xFFEAEAEE),
      Color(0xFFE5E5EA),
    ],
    blobs: [Color(0x80C8EC3A), Color(0x33000000), Color(0x40B6C2FF)],
  );

  RadialGradient get gradient => RadialGradient(
    center: const Alignment(0, -1.16),
    radius: 1.6,
    colors: background,
    stops: const [0, 0.26, 0.52, 0.76, 1],
  );

  @override
  PwPalette copyWith() => this;

  @override
  PwPalette lerp(PwPalette? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension PwPaletteContext on BuildContext {
  PwPalette get pw => Theme.of(this).extension<PwPalette>()!;
}

/// Lime used for the selected state and main actions, with dark text
/// ([PwPalette.onAccent]).
const pwActiveGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFDDF85F), Color(0xFFD2F443), Color(0xFFC3E52E)],
  stops: [0, 0.55, 1],
);

ThemeData pwTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark
      ? PwPalette.dark
      : PwPalette.light;
  final dark = brightness == Brightness.dark;
  // Monochrome keeps every Material surface grey; only the accent has colour.
  final scheme =
      ColorScheme.fromSeed(
        seedColor: palette.accentFill,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        primary: palette.accent,
        onPrimary: dark ? palette.onAccent : Colors.white,
        surface: palette.background[3],
      );
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: color),
  );
  return ThemeData(
    colorScheme: scheme,
    extensions: [palette],
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xF21C1C20),
      elevation: 8,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: PwPalette.dark.glassLine),
      ),
    ),
    scaffoldBackgroundColor: Colors.transparent,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.glass,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: border(palette.glassLine),
      enabledBorder: border(palette.glassLine),
      focusedBorder: border(palette.accent),
    ),
  );
}
