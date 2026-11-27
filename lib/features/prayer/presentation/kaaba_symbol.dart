import 'package:flutter/material.dart';

/// A small perspective drawing of the Kaaba, shared by both compass views.
class KaabaSymbol extends StatelessWidget {
  const KaabaSymbol({super.key, this.size = 30, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: KaabaSymbolPainter(
        color ?? Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );
}

class KaabaSymbolPainter extends CustomPainter {
  const KaabaSymbolPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 40, size.height / 40);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(20, 3)
        ..lineTo(37, 10)
        ..lineTo(37, 30)
        ..lineTo(20, 37)
        ..lineTo(3, 30)
        ..lineTo(3, 10)
        ..close()
        ..moveTo(3, 10)
        ..lineTo(20, 17)
        ..lineTo(37, 10)
        ..moveTo(20, 17)
        ..lineTo(20, 37),
      pen,
    );
    for (final y in [16.0, 20.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(3, y)
          ..lineTo(20, y + 7)
          ..lineTo(37, y),
        pen,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(25, 23)
        ..lineTo(30, 21)
        ..lineTo(30, 31)
        ..lineTo(25, 33)
        ..close(),
      pen,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(KaabaSymbolPainter old) => color != old.color;
}
