// Draws the launcher icons. Run it again after changing the artwork:
//
//   flutter test tool/generate_icons_test.dart
//
// It writes the Android mipmaps and `docs/play/icon-512.png`.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _res = 'android/app/src/main/res';

/// The peso sign, as strokes, centred on a square of side [size].
void _glyph(Canvas canvas, double size, double scale) {
  final paint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = size * 0.075 * scale;
  Offset p(double x, double y) => Offset(
    size / 2 + (x - 0.5) * size * scale,
    size / 2 + (y - 0.5) * size * scale,
  );
  final bowl = Path()
    ..moveTo(p(0.40, 0.27).dx, p(0.40, 0.27).dy)
    ..lineTo(p(0.55, 0.27).dx, p(0.55, 0.27).dy)
    ..arcToPoint(
      p(0.55, 0.55),
      radius: Radius.circular(size * 0.14 * scale),
      clockwise: true,
    )
    ..lineTo(p(0.40, 0.55).dx, p(0.40, 0.55).dy);
  canvas
    ..drawLine(p(0.40, 0.27), p(0.40, 0.75), paint)
    ..drawPath(bowl, paint)
    ..drawLine(p(0.29, 0.375), p(0.68, 0.375), paint)
    ..drawLine(p(0.29, 0.455), p(0.68, 0.455), paint);
}

void _background(Canvas canvas, double size, double radius) {
  final rect = Rect.fromLTWH(0, 0, size, size);
  final shader = const RadialGradient(
    center: Alignment(0, -0.9),
    radius: 1.5,
    colors: [Color(0xFF2F8CFF), Color(0xFF0E4FD1), Color(0xFF08245F)],
    stops: [0, 0.45, 1],
  ).createShader(rect);
  canvas.drawRRect(
    RRect.fromRectAndRadius(rect, Radius.circular(radius)),
    Paint()..shader = shader,
  );
}

Future<void> _png(
  WidgetTester tester,
  String path,
  int size,
  void Function(Canvas, double) draw,
) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder), size.toDouble());
  final image = await tester.runAsync(
    () => recorder.endRecording().toImage(size, size),
  );
  final data = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  testWidgets('writes the icons', (tester) async {
    // Legacy icon: the full picture on a rounded square.
    const legacy = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final MapEntry(:key, :value) in legacy.entries) {
      await _png(tester, '$_res/mipmap-$key/ic_launcher.png', value, (c, s) {
        _background(c, s, s * 0.22);
        _glyph(c, s, 0.95);
      });
    }
    // Adaptive icon: 108 dp, the artwork inside the central 66 dp.
    const adaptive = {
      'mdpi': 108,
      'hdpi': 162,
      'xhdpi': 216,
      'xxhdpi': 324,
      'xxxhdpi': 432,
    };
    for (final MapEntry(:key, :value) in adaptive.entries) {
      await _png(
        tester,
        '$_res/mipmap-$key/ic_launcher_foreground.png',
        value,
        (c, s) => _glyph(c, s, 0.78),
      );
      await _png(
        tester,
        '$_res/mipmap-$key/ic_launcher_background.png',
        value,
        (c, s) => _background(c, s, 0),
      );
    }
    // Play Console: 512 x 512, square corners (Play rounds them itself).
    await _png(tester, '../../docs/play/icon-512.png', 512, (c, s) {
      _background(c, s, 0);
      _glyph(c, s, 0.95);
    });
  });
}
