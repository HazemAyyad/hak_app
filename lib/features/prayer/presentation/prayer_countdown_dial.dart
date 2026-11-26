import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app_appearance.dart';
import '../../../core/localization/app_localization.dart';
import '../data/prayer_controller.dart';
import 'prayer_labels.dart';

class PrayerCountdownDial extends StatelessWidget {
  const PrayerCountdownDial({super.key, this.controller});
  final PrayerController? controller;
  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.of(context), next = controller?.upcoming;
    final moments = controller?.today?.moments ?? [];
    final previous = moments
        .where((p) => !p.time.isAfter(controller!.now))
        .lastOrNull;
    final span = next != null && previous != null
        ? next.time.difference(previous.time).inSeconds
        : 0;
    final remaining = next == null
        ? 0
        : next.time.difference(controller!.now).inSeconds;
    final fraction = span > 0 ? (1 - remaining / span).clamp(0.0, 1.0) : 0.0;
    final name =
        next?.name.displayLabel(context) ??
        context.tr('prayer.chooseCity', fallback: 'حدد الموقع');
    final countdown = controller?.countdown ?? '--:--:--';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.tr('home.nextPrayer', fallback: 'الصلاة القادمة'),
          style: TextStyle(
            color: colors.heading,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox.square(
          dimension: 126,
          child: CustomPaint(
            painter: _CountdownRing(
              fraction,
              colors.tealHeading,
              colors.border,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        name,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.heading,
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      child: Text(
                        countdown,
                        key: const ValueKey('home-prayer-countdown'),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: colors.tealHeading,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountdownRing extends CustomPainter {
  const _CountdownRing(this.value, this.foreground, this.background);
  final double value;
  final Color foreground, background;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), radius = size.shortestSide / 2 - 5;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, stroke..color = background);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      stroke..color = foreground,
    );
    final angle = -math.pi / 2 + math.pi * 2 * value;
    canvas.drawCircle(
      center + Offset(math.cos(angle), math.sin(angle)) * radius,
      4,
      Paint()..color = foreground,
    );
  }

  @override
  bool shouldRepaint(_CountdownRing old) =>
      value != old.value ||
      foreground != old.foreground ||
      background != old.background;
}
