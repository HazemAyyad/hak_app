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
    final alignedBeamColor = AppAccent(
      AppColor.emerald,
      Theme.of(context).brightness,
    ).primary;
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
                  alignedBeamColor: alignedBeamColor,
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
    required this.alignedBeamColor,
    required this.ink,
    required this.surface,
    this.motion = 0,
  });
  final double? angle;
  final bool aligned;
  final double motion;
  final Color teal, gold, alignedBeamColor, ink, surface;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final pointerOrigin = center - const Offset(0, 4);
    final r = size.shortestSide * .405;
    final turn = (angle ?? 0) * math.pi / 180;
    final color = aligned ? teal : gold;
    final rect = Rect.fromCircle(center: center, radius: r);
    final beamColor = aligned ? alignedBeamColor : gold;
    final top = -r * 1.18;
    final beam = Path()
      ..moveTo(-r * .32, top)
      ..lineTo(r * .32, top)
      ..lineTo(r * .10, 0)
      ..lineTo(-r * .10, 0)
      ..close();
    canvas.save();
    canvas.translate(pointerOrigin.dx, pointerOrigin.dy);
    canvas.rotate(turn);
    canvas.drawPath(
      beam,
      Paint()
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .065)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            beamColor.withValues(alpha: .30),
            beamColor.withValues(alpha: .16),
            beamColor.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTRB(-r * .32, top, r * .32, 0)),
    );
    canvas.restore();

    if (angle != null) {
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
    if (angle case final degrees? when !aligned) {
      _paintDeviation(canvas, center, r, degrees);
    }
    final kaaba = center + Offset(0, -r);
    canvas.drawCircle(kaaba, 23, Paint()..color = surface);
    canvas.drawCircle(kaaba, 23, stroke..color = gold.withValues(alpha: .6));
    canvas.drawPath(
      Path()
        ..moveTo(kaaba.dx, kaaba.dy - 14)
        ..lineTo(kaaba.dx - 9, kaaba.dy + 10)
        ..lineTo(kaaba.dx, kaaba.dy + 5)
        ..lineTo(kaaba.dx + 9, kaaba.dy + 10)
        ..close(),
      Paint()..color = gold,
    );
    canvas.save();
    canvas.translate(pointerOrigin.dx, pointerOrigin.dy);
    canvas.rotate(turn);
    canvas.drawLine(
      Offset(0, top - 7),
      const Offset(0, -22),
      Paint()
        ..color = beamColor.withValues(alpha: .65)
        ..strokeWidth = 1,
    );
    canvas.restore();
    for (final label in [
      ('N', Offset(0, -r * .72)),
      ('S', Offset(0, r * .72)),
      ('E', Offset(r * .72, 0)),
      ('W', Offset(-r * .72, 0)),
    ]) {
      final painter = TextPainter(
        text: TextSpan(
          text: label.$1,
          style: TextStyle(color: ink.withValues(alpha: .65), fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        center + label.$2 - Offset(painter.width / 2, painter.height / 2),
      );
    }
    if (angle != null) {
      canvas.save();
      canvas.translate(pointerOrigin.dx, pointerOrigin.dy);
      canvas.rotate(turn);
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

  void _paintDeviation(Canvas canvas, Offset center, double r, double degrees) {
    final sweep = headingDifference(degrees, 0) * math.pi / 180;
    const startWidth = 2.0;
    const endWidth = 12.0;
    final segments = math.max(2, (sweep.abs() * 18).ceil());

    Offset edge(int index, double side) {
      final fraction = index / segments;
      final angle = sweep * fraction;
      final width = startWidth + (endWidth - startWidth) * fraction;
      final radius = r + side * width / 2;
      return center +
          Offset(math.sin(angle) * radius, -math.cos(angle) * radius);
    }

    final arc = Path()
      ..addPolygon([
        for (var i = 0; i <= segments; i++) edge(i, 1),
        for (var i = segments; i >= 0; i--) edge(i, -1),
      ], true);
    final paint = Paint()..color = gold;
    canvas.drawPath(arc, paint);
    canvas.drawCircle(edge(segments, 0), endWidth / 2, paint);
  }

  @override
  bool shouldRepaint(QiblaDialPainter old) =>
      angle != old.angle ||
      aligned != old.aligned ||
      teal != old.teal ||
      gold != old.gold ||
      alignedBeamColor != old.alignedBeamColor ||
      ink != old.ink ||
      surface != old.surface ||
      motion != old.motion;
}
