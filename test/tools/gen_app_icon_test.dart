@Tags(['tool'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Draws the CareSaath heart (same geometry as the web app's icon.svg).
void _drawHeart(Canvas canvas, double unit) {
  canvas.save();
  canvas.scale(unit / 48.0);
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final left = Path()
    ..moveTo(24, 38)
    ..cubicTo(16.5, 32.5, 11, 27.8, 11, 22.4)
    ..cubicTo(11, 18.6, 13.8, 16.2, 17, 16.2)
    ..cubicTo(20, 16.2, 22.6, 18, 24, 20.8);
  final right = Path()
    ..moveTo(24, 38)
    ..cubicTo(31.5, 32.5, 37, 27.8, 37, 22.4)
    ..cubicTo(37, 18.6, 34.2, 16.2, 31, 16.2)
    ..cubicTo(28, 16.2, 25.4, 18, 24, 20.8);
  canvas.drawPath(left, Paint.from(stroke)..color = const Color(0xFFFFFFFF));
  canvas.drawPath(right, Paint.from(stroke)..color = const Color(0xFFF5B544));
  canvas.drawCircle(const Offset(17, 9.6), 3.3, Paint()..color = const Color(0xFFFFFFFF));
  canvas.drawCircle(const Offset(31, 9.6), 3.3, Paint()..color = const Color(0xFFF5B544));
  canvas.restore();
}

Future<Uint8List> _render(int size, void Function(Canvas, double) paint) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  paint(canvas, size.toDouble());
  final image = await recorder.endRecording().toImage(size, size);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

void main() {
  testWidgets('generate app launcher icons from the CareSaath logo',
      (tester) async {
    await tester.runAsync(() async {
      const size = 1024;

      // Full icon: teal gradient squircle + heart (web icon.svg).
      final full = await _render(size, (canvas, s) {
        final rect = Rect.fromLTWH(0, 0, s, s);
        final bg = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF238C7F), Color(0xFF123E3A)],
        ).createShader(rect);
        final r = Radius.circular(s * 14 / 48);
        canvas.drawRRect(
            RRect.fromRectAndRadius(rect, r), Paint()..shader = bg);
        _drawHeart(canvas, s);
      });

      // Adaptive foreground: heart only, padded, transparent bg.
      final fg = await _render(size, (canvas, s) {
        canvas.save();
        canvas.translate(s * 12 / 72, s * 12 / 72);
        _drawHeart(canvas, s * 48 / 72);
        canvas.restore();
      });

      Directory('assets/icon').createSync(recursive: true);
      File('assets/icon/icon_full.png').writeAsBytesSync(full);
      File('assets/icon/icon_fg.png').writeAsBytesSync(fg);
      expect(File('assets/icon/icon_full.png').lengthSync(), greaterThan(0));
    });
  });
}
