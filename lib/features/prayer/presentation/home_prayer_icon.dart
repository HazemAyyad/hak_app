import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/prayer_models.dart';

/// Distinct silhouettes for dawn, noon, afternoon, sunset and night.
class HomePrayerIcon extends StatelessWidget {
  const HomePrayerIcon({
    super.key,
    required this.prayer,
    required this.color,
    this.size = 25,
  });
  final PrayerName prayer;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _PrayerIconPainter(prayer, color)),
  );
}

class _PrayerIconPainter extends CustomPainter {
  const _PrayerIconPainter(this.prayer, this.color);
  final PrayerName prayer;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32, size.height / 32);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double x, double y, double x2, double y2) =>
        canvas.drawLine(Offset(x, y), Offset(x2, y2), pen);
    void sun(Offset center, double radius) {
      canvas.drawCircle(center, radius, pen);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final v = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(
          center + v * (radius + 3),
          center + v * (radius + 5),
          pen,
        );
      }
    }

    switch (prayer) {
      case PrayerName.fajr:
        // Rising light and an upward arrow above the horizon.
        canvas.drawArc(
          const Rect.fromLTWH(9, 15, 14, 14),
          math.pi,
          math.pi,
          false,
          pen,
        );
        line(4, 24, 28, 24);
        line(7, 28, 25, 28);
        line(16, 4, 16, 12);
        canvas.drawPath(
          Path()
            ..moveTo(12.5, 7.5)
            ..lineTo(16, 4)
            ..lineTo(19.5, 7.5),
          pen,
        );
        line(5, 16, 7, 17);
        line(25, 17, 27, 16);
      case PrayerName.dhuhr:
        sun(const Offset(16, 16), 6);
      case PrayerName.asr:
        // A sun casting a long diagonal afternoon shadow.
        sun(const Offset(20, 11), 4.5);
        line(17, 20, 9, 27);
        line(5, 28, 28, 28);
      case PrayerName.maghrib:
        canvas.drawArc(
          const Rect.fromLTWH(9, 7, 14, 14),
          math.pi,
          math.pi,
          false,
          pen,
        );
        line(4, 16, 28, 16);
        line(16, 21, 16, 29);
        canvas.drawPath(
          Path()
            ..moveTo(12.5, 25.5)
            ..lineTo(16, 29)
            ..lineTo(19.5, 25.5),
          pen,
        );
        line(5, 8, 7, 10);
        line(25, 10, 27, 8);
      case PrayerName.isha:
        final crescent = Path()
          ..moveTo(21, 4)
          ..cubicTo(5, 2, 0, 24, 16, 28)
          ..cubicTo(22, 29, 27, 25, 29, 20)
          ..cubicTo(16, 24, 11, 10, 21, 4)
          ..close();
        canvas.drawPath(crescent, pen..style = PaintingStyle.fill);
      case PrayerName.sunrise:
        sun(const Offset(16, 15), 5);
        line(4, 27, 28, 27);
    }
  }

  @override
  bool shouldRepaint(_PrayerIconPainter old) =>
      prayer != old.prayer || color != old.color;
}
