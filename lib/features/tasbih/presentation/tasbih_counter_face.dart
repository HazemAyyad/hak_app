part of 'tasbih_page.dart';

class _CounterFace extends StatelessWidget {
  const _CounterFace({
    required this.counter,
    this.movingBeads = false,
    this.completed = false,
    required this.increment,
    required this.undo,
    required this.onHold,
    required this.onRelease,
    required this.onReset,
  });
  final TasbihController counter;
  final bool movingBeads, completed;
  final VoidCallback increment, undo, onHold, onRelease, onReset;
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context), style = counter.definition.style;
    final visibleCount = movingBeads && completed
        ? counter.definition.goal
        : counter.current;
    final number = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        _tasbihNumber(context, counter.current),
        key: const ValueKey('tasbih-current'),
        style: TextStyle(
          fontSize: style == TasbihStyle.fullscreen ? 128 : 64,
          fontWeight: FontWeight.w700,
          color: p.tealHeading,
        ),
      ),
    );
    final dial = SizedBox(
      width: 180,
      height: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CircularProgressIndicator(
              value: counter.current / counter.definition.goal,
              strokeWidth: 7,
              color: appAccent(context, const Color(0xFF2A8C82)),
              backgroundColor: p.border,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 95, width: 130, child: number),
              Text(
                context.tr(
                  'tasbih.ofGoal',
                  args: {
                    'goal': _tasbihNumber(context, counter.definition.goal),
                  },
                ),
                style: TextStyle(color: p.muted),
              ),
            ],
          ),
        ],
      ),
    );
    Widget face = switch (style) {
      _ when movingBeads => _BeadCounter(
        total: counter.total,
        count: visibleCount,
        goal: counter.definition.goal,
      ),
      TasbihStyle.classic => dial,
      TasbihStyle.fullscreen => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.touch_app_outlined, color: p.gold, size: 40),
          const SizedBox(height: 8),
          Flexible(
            fit: FlexFit.loose,
            child: SizedBox(width: 270, height: 200, child: number),
          ),
        ],
      ),
      TasbihStyle.buttons => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            onPressed: undo,
            icon: const Icon(Icons.remove),
            tooltip: context.tasbihLabel('نقصان'),
          ),
          const SizedBox(width: 12),
          Flexible(child: SizedBox(width: 130, height: 120, child: number)),
          const SizedBox(width: 12),
          IconButton.filled(
            onPressed: increment,
            icon: const Icon(Icons.add),
            tooltip: context.tasbihLabel('زيادة'),
          ),
        ],
      ),
      TasbihStyle.circular => SizedBox(
        width: 250,
        height: 250,
        child: CustomPaint(
          painter: _BeadsPainter(p.gold, false, counter.current),
          child: Center(
            child: SizedBox(width: 110, height: 100, child: number),
          ),
        ),
      ),
      TasbihStyle.horizontal => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(width: 150, height: 100, child: number),
          SizedBox(
            height: 70,
            width: double.infinity,
            child: CustomPaint(
              painter: _BeadsPainter(p.gold, true, counter.current),
            ),
          ),
        ],
      ),
      TasbihStyle.digital => Container(
        width: 208,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.gold,
          borderRadius: BorderRadius.circular(38),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              height: 88,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.background,
                border: Border.all(color: const Color(0xFFA48640), width: 3),
                borderRadius: BorderRadius.circular(17),
              ),
              child: number,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                IconButton(
                  onPressed: onReset,
                  icon: const Icon(Icons.restart_alt),
                  tooltip: context.tasbihLabel('تصفير الحالي'),
                ),
                Container(
                  padding: const EdgeInsets.all(17),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.notice,
                  ),
                  child: Icon(
                    Icons.touch_app_outlined,
                    color: p.tealHeading,
                    size: 30,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    };
    // One interaction surface for every skin. Child buttons win their gesture
    // arena, so pressing + or the digital reset cannot also increment the face.
    face = Semantics(
      label: context.tr(
        'tasbih.semantics',
        args: {
          'count': _tasbihNumber(context, visibleCount),
          'goal': _tasbihNumber(context, counter.definition.goal),
        },
      ),
      button: true,
      child: Listener(
        onPointerUp: (_) => onRelease(),
        onPointerCancel: (_) => onRelease(),
        child: GestureDetector(
          key: const ValueKey('tasbih-face'),
          behavior: HitTestBehavior.opaque,
          onTap: increment,
          onLongPress: onHold,
          onHorizontalDragEnd:
              !movingBeads &&
                  (style == TasbihStyle.circular ||
                      style == TasbihStyle.horizontal)
              ? (details) {
                  if (details.primaryVelocity! > 100) {
                    increment();
                  } else if (details.primaryVelocity! < -100) {
                    undo();
                  }
                }
              : null,
          child: SizedBox(
            height: !movingBeads && style == TasbihStyle.fullscreen
                ? math.max(320, MediaQuery.sizeOf(context).height * .5)
                : 270,
            width: double.infinity,
            child: Center(
              child: Padding(padding: const EdgeInsets.all(12), child: face),
            ),
          ),
        ),
      ),
    );
    if (movingBeads) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(24)),
          gradient: RadialGradient(
            center: Alignment(0, .4),
            radius: 1,
            colors: [Color(0xFF214941), Color(0xFF0C2224)],
          ),
        ),
        child: face,
      );
    }
    return _card(context, face);
  }
}

class _BeadsPainter extends CustomPainter {
  _BeadsPainter(this.color, this.horizontal, this.current);
  final Color color;
  final bool horizontal;
  final int current;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < 12; i++) {
      final angle = i * math.pi * 2 / 12;
      final center = horizontal
          ? Offset(20 + (size.width - 40) * i / 11, size.height / 2)
          : Offset(
              size.width / 2 + math.cos(angle) * (size.width / 2 - 23),
              size.height / 2 + math.sin(angle) * (size.height / 2 - 23),
            );
      final radius = horizontal ? math.min(11.0, size.width / 27) : 12.0;
      final active = i == current % 12;
      final beadRadius = active ? radius * 1.65 : radius;
      if (active) {
        canvas.drawCircle(
          center,
          beadRadius + 3,
          Paint()..color = color.withValues(alpha: .22),
        );
      }
      paint.shader = RadialGradient(
        colors: [Colors.white, color, const Color(0xFF795522)],
        stops: const [0, .4, 1],
        center: const Alignment(-.4, -.5),
      ).createShader(Rect.fromCircle(center: center, radius: beadRadius));
      canvas.drawCircle(center, beadRadius, paint);
    }
  }

  @override
  bool shouldRepaint(_BeadsPainter oldDelegate) =>
      color != oldDelegate.color ||
      horizontal != oldDelegate.horizontal ||
      current != oldDelegate.current;
}

class _BeadCounter extends StatelessWidget {
  const _BeadCounter({
    required this.total,
    required this.count,
    required this.goal,
  });

  final int total, count, goal;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const mint = Color(0xFF80DECA);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          height: 102,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            tween: Tween(begin: total.toDouble(), end: total.toDouble()),
            builder: (context, position, _) => CustomPaint(
              painter: _BeadArc(
                position: position,
                total: total,
                count: count,
                goal: goal,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox.square(
          dimension: 86,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CircularProgressIndicator(
                  value: count / goal,
                  strokeWidth: 3,
                  color: mint,
                  backgroundColor: const Color(0xFF395D58),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(9),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _tasbihNumber(context, count),
                        key: const ValueKey('tasbih-current'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 29,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        context.tr(
                          'tasbih.ofGoal',
                          args: {'goal': _tasbihNumber(context, goal)},
                        ),
                        style: const TextStyle(color: mint, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BeadArc extends CustomPainter {
  const _BeadArc({
    required this.position,
    required this.total,
    required this.count,
    required this.goal,
  });

  final double position;
  final int total, count, goal;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final step = math.min(size.width / 10, 42.0);
    final radius = step * .38;
    final center = size.width / 2;
    Offset onArc(double x) {
      final normalized = (x - center) / center;
      return Offset(
        x,
        size.height * .69 - normalized * normalized * size.height * .49,
      );
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final path = Path()
      ..moveTo(0, onArc(0).dy)
      ..quadraticBezierTo(
        center,
        size.height * 1.18,
        size.width,
        onArc(size.width).dy,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF65998C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final first = (position - center / step).floor() - 1;
    final last = (position + center / step).ceil() + 1;
    for (var bead = first; bead <= last; bead++) {
      final offset = bead - position;
      final point = onArc(center + offset * step);
      final focus = (1 - offset.abs()).clamp(0.0, 1.0);
      final size = radius * (1 + .19 * focus);
      final index = (count + bead - total - 1) % goal + 1;
      final marker = index % 33 == 0;
      final color = marker ? const Color(0xFFFFA260) : const Color(0xFF65CBB1);
      if (focus > 0) {
        canvas.drawCircle(
          point,
          size * (1.45 + focus * .24),
          Paint()
            ..color = color.withValues(alpha: .45 * focus)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        canvas.drawCircle(
          point,
          size * 1.65,
          Paint()
            ..color = color.withValues(alpha: .6 * focus)
            ..style = PaintingStyle.stroke,
        );
      }
      canvas.drawCircle(
        point,
        size,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.36, -.44),
            colors: [
              marker ? const Color(0xFFFFE6B6) : const Color(0xFFE3FFF0),
              color,
              marker ? const Color(0xFFB6461D) : const Color(0xFF19635D),
            ],
            stops: const [0, .48, 1],
          ).createShader(Rect.fromCircle(center: point, radius: size)),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BeadArc oldDelegate) =>
      position != oldDelegate.position ||
      total != oldDelegate.total ||
      count != oldDelegate.count ||
      goal != oldDelegate.goal;
}
