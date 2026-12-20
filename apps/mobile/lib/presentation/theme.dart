import 'package:flutter/material.dart';

/// Design tokens of the Penny Wise look: blue gradient and glass surfaces.
@immutable
class PwPalette extends ThemeExtension<PwPalette> {
  const PwPalette({
    required this.ink,
    required this.dim,
    required this.muted,
    required this.faded,
    required this.accent,
    required this.hero,
    required this.up,
    required this.over,
    required this.glass,
    required this.glassLine,
    required this.panel,
    required this.panelLine,
    required this.navBar,
    required this.background,
  });

  final Color ink, dim, muted, faded, accent, hero, up, over;
  final Color glass, glassLine, panel, panelLine, navBar;
  final List<Color> background;

  static const dark = PwPalette(
    ink: Color(0xFFFFFFFF),
    dim: Color(0xFFC3D2F0),
    muted: Color(0xFF93A7CF),
    faded: Color(0xFFA9C4F5),
    accent: Color(0xFF5CC2FF),
    hero: Color(0xFFBFE6FF),
    up: Color(0xFF4FE0A0),
    over: Color(0xFFFF8A8A),
    glass: Color(0x12FFFFFF),
    glassLine: Color(0x1FFFFFFF),
    panel: Color(0xA8060E22),
    panelLine: Color(0x248CB4FF),
    navBar: Color(0xE014244A),
    background: [
      Color(0xFF2F8CFF),
      Color(0xFF0E4FD1),
      Color(0xFF08245F),
      Color(0xFF040B1F),
      Color(0xFF02060F),
    ],
  );

  static const light = PwPalette(
    ink: Color(0xFF0A1A3F),
    dim: Color(0xFF2C3E66),
    muted: Color(0xFF4A5B82),
    faded: Color(0xFF45639C),
    accent: Color(0xFF0A55C4),
    hero: Color(0xFF0A3D91),
    up: Color(0xFF0B7A4B),
    over: Color(0xFFB3261E),
    glass: Color(0xB3FFFFFF),
    glassLine: Color(0x330A49B8),
    panel: Color(0xD9FFFFFF),
    panelLine: Color(0x290A49B8),
    navBar: Color(0xF2FFFFFF),
    background: [
      Color(0xFF9ACBFF),
      Color(0xFFC4E0FF),
      Color(0xFFE2EFFF),
      Color(0xFFF2F7FF),
      Color(0xFFF7FAFF),
    ],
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

/// Blue used for the selected state and main actions, with white text.
const pwActiveGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF0F7FE0), Color(0xFF0B63E6), Color(0xFF0A49B8)],
  stops: [0, 0.55, 1],
);

ThemeData pwTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark
      ? PwPalette.dark
      : PwPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1C9BFF),
    brightness: brightness,
  ).copyWith(surface: palette.background[3]);
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: color),
  );
  return ThemeData(
    colorScheme: scheme,
    extensions: [palette],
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
