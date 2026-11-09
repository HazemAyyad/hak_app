import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/localization/ui_text.dart';
import '../../../app_appearance.dart';
import '../data/prayer_models.dart';

/// Continuous angles keep 359 -> 0 on the one-degree path. A missing or stale
/// sensor removes the pointer immediately instead of animating a fake result.
class QiblaDial extends StatefulWidget {
  const QiblaDial({
    super.key,
    required this.angle,
    this.aligned = false,
    this.guidance,
  });
  final String? guidance;
  final double? angle;
  final bool aligned;
  @override
  State<QiblaDial> createState() => _QiblaDialState();
}

class _QiblaDialState extends State<QiblaDial>
    with SingleTickerProviderStateMixin {
  double _energy = 0;
  double _turn = 0;
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..value = 1;
  @override
  void initState() {
    super.initState();
    _turn = widget.angle ?? 0;
  }

  @override
  void didUpdateWidget(QiblaDial old) {
    super.didUpdateWidget(old);
    final angle = widget.angle;
    if (angle != null) {
      final delta = headingDifference(angle, _turn);
      _turn = old.angle == null ? angle : _turn + delta;
      if (old.angle != null && delta.abs() > .5) {
        _energy = (delta.abs() / 20).clamp(.12, 1);
        _motion.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.angle == null
          ? context.prayerLabel('لا يوجد سهم اتجاه حي')
          : context.prayerLabel('اتجاه القبلة من قراءة الحساس'),
      value: widget.angle != null && widget.aligned
          ? context.prayerLabel('أنت تستقبل القبلة')
          : null,
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: _motion,
              builder: (context, _) => CustomPaint(
                key: const ValueKey('qibla-dial'),
                painter: QiblaDialPainter(
                  angle: widget.angle == null ? null : _turn,
                  aligned: widget.aligned,
                  teal: p.tealHeading,
                  gold: p.gold,
                  motion: reduce || widget.angle == null
                      ? 0
                      : _energy * (1 - _motion.value),
                  ink: p.heading,
                  surface: p.surface,
                ),
              ),
            ),
            if (widget.angle != null && widget.guidance != null)
              FractionallySizedBox(
                alignment: const Alignment(0, .61),
                widthFactor: .66,
                heightFactor: .21,
                child: Center(
                  child: Text(
                    widget.guidance!,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      color: widget.aligned ? p.tealHeading : p.heading,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class QiblaDialPainter extends CustomPainter {
  const QiblaDialPainter({
    required this.angle,
    required this.aligned,
    required this.teal,
    required this.gold,
    required this.ink,
    required this.surface,
    this.motion = 0,
  });
  final double? angle;
  final bool aligned;
  final double motion;
  final Color teal, gold, ink, surface;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * .405;
    final color = aligned ? teal : gold;
    final rect = Rect.fromCircle(center: center, radius: r);
    // Faceted light follows the current bearing. Movement briefly
    // raises the glow; there is no autonomous rotating or pulsing compass.
    if (angle != null) {
      final turn = angle! * math.pi / 180;
      if (aligned) {
        final top = center.dy - r * 1.22;
        final beam = Path()
          ..moveTo(center.dx - r * .32, top)
          ..lineTo(center.dx + r * .32, top)
          ..lineTo(center.dx + r * .10, center.dy)
          ..lineTo(center.dx - r * .10, center.dy)
          ..close();
        canvas.drawPath(
          beam,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                teal.withValues(alpha: .30),
                gold.withValues(alpha: .16),
                teal.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromLTRB(0, top, size.width, center.dy)),
        );
      }
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(turn * .18);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final facet = Path()
          ..moveTo(0, 0)
          ..lineTo(math.sin(a) * r * 1.12, -math.cos(a) * r * 1.12)
          ..lineTo(
            math.sin(a + math.pi / 4) * r * 1.12,
            -math.cos(a + math.pi / 4) * r * 1.12,
          )
          ..close();
        canvas.drawPath(
          facet,
          Paint()
            ..color = (i.isEven ? gold : teal).withValues(
              alpha: .015 + motion * (i.isEven ? .12 : .055),
            ),
        );
      }
      canvas.restore();
      final focus =
          center + Offset(math.sin(turn) * r * .4, -math.cos(turn) * r * .4);
      canvas.drawCircle(
        focus,
        r * .85,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: (aligned ? .18 : .04) + motion * .15),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: focus, radius: r * .85)),
      );
    }
    canvas.drawCircle(
      center,
      r * 1.1,
      Paint()
        ..shader = RadialGradient(
          colors: [teal.withValues(alpha: .10), teal.withValues(alpha: .015)],
        ).createShader(rect),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(center, r, stroke..color = color.withValues(alpha: .35));
    canvas.drawCircle(
      center,
      r * .90,
      stroke..color = color.withValues(alpha: .12),
    );
    for (var i = 0; i < 72; i++) {
      final a = i * math.pi / 36;
      final inner = r - (i % 6 == 0 ? 11 : 4);
      canvas.drawLine(
        center + Offset(math.sin(a) * inner, -math.cos(a) * inner),
        center + Offset(math.sin(a) * r, -math.cos(a) * r),
        stroke..color = color.withValues(alpha: i % 6 == 0 ? .65 : .23),
      );
    }
    final kaaba = center + Offset(0, -r);
    canvas.drawCircle(kaaba, 23, Paint()..color = surface);
    canvas.drawCircle(kaaba, 23, stroke..color = gold.withValues(alpha: .6));
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: kaaba, width: 24, height: 25),
      const Radius.circular(3),
    );
    canvas.drawRRect(box, Paint()..color = ink);
    canvas.drawRect(
      Rect.fromLTWH(kaaba.dx - 12, kaaba.dy - 6, 24, 4),
      Paint()..color = gold,
    );
    canvas.drawRect(
      Rect.fromLTWH(kaaba.dx + 3, kaaba.dy + 2, 5, 10),
      Paint()..color = gold,
    );
    if (angle case final degrees?) {
      final a = degrees * math.pi / 180;
      if (!aligned) {
        canvas.drawArc(
          rect,
          -math.pi / 2,
          headingDifference(degrees, 0) * math.pi / 180,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = color,
        );
        canvas.drawCircle(
          center + Offset(math.sin(a) * r, -math.cos(a) * r),
          6,
          Paint()..color = color,
        );
      }
      canvas.save();
      canvas.translate(center.dx, center.dy - 4);
      canvas.rotate(a);
      canvas.drawPath(
        Path()
          ..moveTo(0, -37)
          ..lineTo(-21, 20)
          ..quadraticBezierTo(-19, 24, -15, 21)
          ..lineTo(0, 11)
          ..lineTo(15, 21)
          ..quadraticBezierTo(19, 24, 21, 20)
          ..close(),
        Paint()..color = teal,
      );
      canvas.restore();
    } else {
      final text = TextPainter(
        text: TextSpan(
          text: '—',
          style: TextStyle(color: gold, fontSize: 42),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, center - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(QiblaDialPainter old) =>
      angle != old.angle ||
      aligned != old.aligned ||
      teal != old.teal ||
      gold != old.gold ||
      ink != old.ink ||
      surface != old.surface ||
      motion != old.motion;
}
