import 'package:flutter/material.dart';

enum FaithSymbol { quran, adhkar }

/// Original vector drawings: an open Mushaf on a stand and two praying palms.
class FaithIcon extends StatelessWidget {
  const FaithIcon(
    this.symbol, {
    super.key,
    this.size,
    this.color,
    this.selected = false,
  });
  final FaithSymbol symbol;
  final double? size;
  final Color? color;
  final bool selected;

  static Widget forIcon(
    IconData icon, {
    double? size,
    Color? color,
    bool selected = false,
  }) {
    final symbol = switch (icon) {
      Icons.auto_stories_outlined || Icons.auto_stories => FaithSymbol.quran,
      Icons.spa_outlined || Icons.spa => FaithSymbol.adhkar,
      _ => null,
    };
    return symbol == null
        ? Icon(icon, size: size, color: color)
        : FaithIcon(symbol, size: size, color: color, selected: selected);
  }

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final extent = size ?? theme.size ?? 24;
    return SizedBox.square(
      dimension: extent,
      child: CustomPaint(
        painter: _FaithPainter(
          symbol,
          color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
          selected,
        ),
      ),
    );
  }
}

class _FaithPainter extends CustomPainter {
  const _FaithPainter(this.symbol, this.color, this.selected);
  final FaithSymbol symbol;
  final Color color;
  final bool selected;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 2.25 : 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (symbol == FaithSymbol.quran) {
      final book = Path()
        ..moveTo(3, 7)
        ..lineTo(13, 3)
        ..lineTo(16, 5)
        ..lineTo(19, 3)
        ..lineTo(29, 7)
        ..lineTo(26, 17)
        ..lineTo(16, 20)
        ..lineTo(6, 17)
        ..close();
      if (selected) {
        canvas.drawPath(book, Paint()..color = color.withValues(alpha: .16));
      }
      canvas.drawPath(book, pen);
      canvas.drawPath(
        Path()
          ..moveTo(16, 5)
          ..lineTo(16, 20)
          ..moveTo(8, 9)
          ..lineTo(12, 8)
          ..moveTo(9, 13)
          ..lineTo(12, 12)
          ..moveTo(20, 8)
          ..lineTo(24, 9)
          ..moveTo(20, 12)
          ..lineTo(23, 13),
        pen,
      );
      canvas.drawPath(
        Path()
          ..moveTo(9, 19)
          ..lineTo(24, 28)
          ..lineTo(22, 20)
          ..moveTo(23, 19)
          ..lineTo(8, 28)
          ..lineTo(10, 20),
        pen,
      );
    } else {
      for (final mirror in [false, true]) {
        canvas.save();
        if (mirror) {
          canvas.translate(32, 0);
          canvas.scale(-1, 1);
        }
        final palm = Path()
          ..moveTo(5, 28)
          ..lineTo(3, 21)
          ..quadraticBezierTo(2.5, 18, 4, 14)
          ..lineTo(6, 7)
          ..quadraticBezierTo(6.5, 5.5, 7.6, 6)
          ..quadraticBezierTo(8.7, 6.4, 8.1, 8.2)
          ..lineTo(6.7, 15)
          ..moveTo(8, 8)
          ..lineTo(10, 4.6)
          ..quadraticBezierTo(11, 3.4, 12, 4.5)
          ..quadraticBezierTo(12.6, 5.1, 12, 6.4)
          ..lineTo(9.6, 12.6)
          ..moveTo(12, 6.4)
          ..quadraticBezierTo(13.1, 5.4, 14, 6.3)
          ..quadraticBezierTo(14.6, 7, 14, 8.2)
          ..lineTo(11.3, 14.2)
          ..moveTo(14, 8.8)
          ..quadraticBezierTo(15.4, 8.1, 15.4, 9.8)
          ..lineTo(14, 16)
          ..quadraticBezierTo(13.8, 18.2, 11.5, 20.3)
          ..moveTo(7.7, 21)
          ..quadraticBezierTo(10, 18.9, 10.2, 16.9)
          ..lineTo(9.4, 15.4)
          ..quadraticBezierTo(8.3, 14.4, 8.4, 12.8)
          ..quadraticBezierTo(8.4, 11.5, 9.4, 12.1)
          ..lineTo(12.4, 15.5)
          ..quadraticBezierTo(15.5, 18.4, 14, 22)
          ..lineTo(12.3, 28);
        canvas.drawPath(palm, pen);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FaithPainter old) =>
      old.symbol != symbol || old.color != color || old.selected != selected;
}
