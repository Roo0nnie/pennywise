import 'package:flutter/material.dart';

import 'theme.dart';

/// What a toast reports; it picks the icon and its colour.
enum PwTone { info, success, error }

/// The app's short message: an icon and text on a floating dark pill. Its
/// shape and colour come from the snack bar theme.
SnackBar pwToast(String text, {PwTone tone = PwTone.info}) {
  // The pill is dark in both themes, so these are the dark theme's colours.
  const palette = PwPalette.dark;
  final (icon, color) = switch (tone) {
    PwTone.info => (Icons.info_outline_rounded, palette.ink),
    PwTone.success => (Icons.check_circle_rounded, palette.accentFill),
    PwTone.error => (Icons.error_rounded, palette.over),
  };
  return SnackBar(
    content: Row(
      spacing: 12,
      children: [
        ExcludeSemantics(child: Icon(icon, color: color, size: 22)),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: palette.ink, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}
