import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../app_appearance.dart';
import '../../../core/device/haq_vibration.dart';
import '../../../core/localization/ui_text.dart';
import '../../../core/localization/app_localization.dart';
import '../data/heading_controller.dart';
import '../data/prayer_controller.dart';
import '../data/prayer_models.dart';
import 'prayer_page.dart' show prayerRoutes;
import 'prayer_labels.dart';
import '../../../core/localization/locale_formats.dart';
import 'kaaba_symbol.dart';

/// A live compass in both sizes; inactive home tabs release the sensor.
class HomePrayerCompass extends StatefulWidget {
  const HomePrayerCompass({
    super.key,
    this.controller,
    required this.onOpen,
    this.active = true,
    this.heading,
    this.details,
    this.expandedDetails,
  });
  final PrayerController? controller;
  final HeadingController? heading;
  final VoidCallback onOpen;
  final bool active;
  final Widget? details, expandedDetails;

  @override
  State<HomePrayerCompass> createState() => _HomePrayerCompassState();
}

class _HomePrayerCompassState extends State<HomePrayerCompass>
    with WidgetsBindingObserver, RouteAware {
  late final _heading = widget.heading ?? HeadingController();
  PrayerLocation? _place;
  ModalRoute<dynamic>? _route;
  bool _expanded = false, _foreground = true, _visible = true, _aligned = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller?.addListener(_changed);
    _heading.addListener(_direction);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      prayerRoutes.unsubscribe(this);
      _route = route;
      if (route != null) prayerRoutes.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(HomePrayerCompass old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_changed);
      widget.controller?.addListener(_changed);
    }
    _sync();
  }

  void _changed() {
    _sync();
    if (mounted) setState(() {});
  }

  void _direction() {
    final difference = _difference;
    final aligned =
        difference != null && difference.abs() <= (_aligned ? 8 : 5);
    if (!mounted || aligned == _aligned) return;
    setState(() => _aligned = aligned);
    if (aligned && widget.active && _visible && _foreground) {
      unawaited(HaqVibration.medium());
    }
  }

  double? get _difference {
    if (_place == null || !_heading.usable) return null;
    try {
      return headingDifference(qiblaBearing(_place!), _heading.degrees!);
    } on FormatException {
      return null;
    }
  }

  void _sync() {
    final place = widget.controller?.config.location;
    if (!widget.active || !_visible || !_foreground || place == null) {
      _heading.stop();
      _place = null;
      _aligned = false;
    } else if (_place != place) {
      _place = place;
      _aligned = false;
      // Qibla's full page may be releasing the same native EventChannel in
      // this frame. Subscribe after inactive tabs have finished cancelling.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _place == place &&
            widget.active &&
            _visible &&
            _foreground) {
          _heading.start(place);
        }
      });
    }
  }

  @override
  void didPushNext() {
    _visible = false;
    _sync();
  }

  @override
  void didPopNext() {
    _visible = true;
    _changed();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _changed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    prayerRoutes.unsubscribe(this);
    widget.controller?.removeListener(_changed);
    _heading.removeListener(_direction);
    _heading.stop();
    if (widget.heading == null) _heading.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    final controller = widget.controller;
    if (_expanded && controller != null && controller.config.location == null) {
      unawaited(controller.locate());
    }
  }

  String _remaining(BuildContext context) {
    final next = widget.controller?.upcoming;
    if (next == null) return '--:--';
    final total = math.max(
      1,
      (next.time.difference(widget.controller!.now).inSeconds / 60).ceil(),
    );
    final hours = total ~/ 60, minutes = total % 60;
    final code = LocalizationScope.maybeOf(context)?.code ?? 'ar';
    String unit(int count, bool hour) {
      if (code == 'ar') {
        if (count == 1) return hour ? 'ساعة' : 'دقيقة';
        if (count == 2) return hour ? 'ساعتان' : 'دقيقتان';
        return '$count ${hour ? (count <= 10 ? 'ساعات' : 'ساعة') : (count <= 10 ? 'دقائق' : 'دقيقة')}';
      }
      if (code == 'tr') return '$count ${hour ? 'saat' : 'dakika'}';
      return '$count ${hour ? 'hour' : 'minute'}${count == 1 ? '' : 's'}';
    }

    final duration =
        [
          if (hours > 0) unit(hours, true),
          if (minutes > 0) unit(minutes, false),
        ].join(
          code == 'ar'
              ? ' و'
              : code == 'tr'
              ? ' '
              : ' and ',
        );
    return context.tr('prayer.remainingDuration', args: {'duration': duration});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _heading,
    builder: (context, _) {
      final p = AppPalette.of(context), difference = _difference;
      final next = widget.controller?.upcoming;
      final name =
          next?.name.displayLabel(context) ??
          context.tr('prayer.chooseCity', fallback: 'حدد الموقع');
      final clock = next == null
          ? '--:--'
          : LocaleFormats(
              LocalizationScope.maybeOf(context)?.code ?? 'ar',
            ).clock12(next.time);
      final aligned = difference != null && _aligned;
      Widget prayerText({bool compact = false}) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: compact ? 4 : 8,
        children: [
          Text(
            name,
            style: TextStyle(
              color: p.heading,
              fontSize: compact ? 16 : 22,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            clock,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: p.heading,
              fontSize: compact ? 16 : 22,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
      Widget remainingText({bool compact = false}) => Text(
        _remaining(context),
        key: ValueKey(
          compact ? 'home-prayer-countdown' : 'home-prayer-expanded-countdown',
        ),
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: compact ? 10.5 : 13),
      );
      final summary = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Semantics(
            label: context.prayerLabel('القبلة'),
            value: aligned ? context.tr('prayer.qiblaFacing') : null,
            child: GestureDetector(
              onTap: _toggle,
              behavior: HitTestBehavior.opaque,
              child: SizedBox.square(
                dimension: 38,
                child: CustomPaint(
                  key: const ValueKey('home-qibla-live-indicator'),
                  painter: HomeQiblaIndicatorPainter(
                    angle: difference,
                    aligned: aligned,
                    color: p.gold,
                    alignedColor: p.gold,
                    muted: p.muted,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                prayerText(compact: true),
                const SizedBox(height: 3),
                remainingText(compact: true),
              ],
            ),
          ),
        ],
      );
      final expandedDetails = widget.expandedDetails ?? widget.details;
      return Column(
        key: const ValueKey('home-prayer-section'),
        children: [
          AnimatedSize(
            alignment: Alignment.topCenter,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 250),
            child: !_expanded
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      key: const ValueKey('home-prayer-summary'),
                      children: [
                        Expanded(flex: 3, child: summary),
                        if (widget.details != null) ...[
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: widget.details!),
                        ],
                      ],
                    ),
                  )
                : Column(
                    children: [
                      if (expandedDetails != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: expandedDetails,
                        ),
                      const SizedBox(height: 8),
                      if (difference == null && _place != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            context.prayerLabel(
                              _heading.error ??
                                  'الدقة منخفضة — حرّك الجهاز بشكل 8 بعيداً عن المعادن.',
                            ),
                            key: const ValueKey('home-qibla-calibration-hint'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: p.muted, fontSize: 12),
                          ),
                        ),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 330),
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final width = box.maxWidth;
                              return SizedBox(
                                width: width,
                                height:
                                    width * .58 +
                                    32 +
                                    (MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(22) -
                                                22)
                                            .clamp(0, 200) *
                                        4,
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: CustomPaint(
                                        key: const ValueKey(
                                          'home-prayer-expanded-arc',
                                        ),
                                        painter: HomePrayerArcPainter(
                                          angle: difference,
                                          aligned: aligned,
                                          color: p.gold,
                                          stroke: p.border,
                                          surface: p.surface,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 0,
                                      left: (width - 48) / 2,
                                      child: Semantics(
                                        button: true,
                                        label: context.prayerLabel(
                                          'بوصلة القبلة',
                                        ),
                                        child: GestureDetector(
                                          key: const ValueKey(
                                            'home-prayer-kaaba',
                                          ),
                                          onTap: widget.onOpen,
                                          child: Container(
                                            width: 48,
                                            height: 48,
                                            decoration: BoxDecoration(
                                              color: p.surface,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: p.gold.withValues(
                                                  alpha: .65,
                                                ),
                                              ),
                                            ),
                                            alignment: Alignment.center,
                                            child: KaabaSymbol(
                                              size: 32,
                                              color: p.heading,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: width * .22,
                                      left: 10,
                                      right: 10,
                                      child: Column(
                                        children: [
                                          remainingText(),
                                          const SizedBox(height: 10),
                                          prayerText(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          Semantics(
            button: true,
            label: context.tr(
              _expanded
                  ? 'prayer.collapseHomeCompass'
                  : 'prayer.expandHomeCompass',
            ),
            child: GestureDetector(
              key: const ValueKey('home-prayer-expand-handle'),
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              onVerticalDragEnd: (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (velocity.abs() > 30) {
                  setState(() => _expanded = velocity > 0);
                }
              },
              child: SizedBox(
                height: 34,
                width: double.infinity,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.muted.withValues(alpha: .5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 2),
                      _HomeExpandChevron(
                        expanded: _expanded,
                        active: widget.active && _foreground && _visible,
                        color: p.gold,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Home uses a light arc and the next prayer, independently of the full dial.
class HomePrayerArcPainter extends CustomPainter {
  const HomePrayerArcPainter({
    required this.angle,
    required this.aligned,
    required this.color,
    required this.stroke,
    required this.surface,
  });
  final double? angle;
  final bool aligned;
  final Color color, stroke, surface;
  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width * .29;
    final center = Offset(size.width / 2, radius + 24);
    final circle = Rect.fromCircle(center: center, radius: radius);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawArc(
      circle,
      -math.pi,
      math.pi,
      false,
      pen
        ..shader = LinearGradient(
          colors: [
            stroke.withValues(alpha: .15),
            color.withValues(alpha: .65),
            stroke.withValues(alpha: .15),
          ],
        ).createShader(circle),
    );
    final top = center - Offset(0, radius);
    if (angle != null && aligned) {
      canvas.drawCircle(
        top,
        39,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: .55), color.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: top, radius: 39)),
      );
    }
    if (angle == null || aligned) return;
    final turn = angle! * math.pi / 180;
    final segments = math.max(2, (turn.abs() * 20).ceil());
    Offset edge(int index, double side) {
      final fraction = index / segments, a = turn * fraction;
      final width = 1 + (8 * fraction);
      return center +
          Offset(math.sin(a), -math.cos(a)) * (radius + width * side / 2);
    }

    canvas.drawPath(
      Path()..addPolygon([
        for (var i = 0; i <= segments; i++) edge(i, 1),
        for (var i = segments; i >= 0; i--) edge(i, -1),
      ], true),
      Paint()..color = color,
    );
    final end = edge(segments, 0);
    canvas.drawCircle(end, 8, Paint()..color = surface);
    canvas.drawCircle(end, 7, Paint()..color = color);
  }

  @override
  bool shouldRepaint(HomePrayerArcPainter old) =>
      angle != old.angle ||
      aligned != old.aligned ||
      color != old.color ||
      stroke != old.stroke ||
      surface != old.surface;
}

class HomeQiblaIndicatorPainter extends CustomPainter {
  const HomeQiblaIndicatorPainter({
    required this.angle,
    required this.aligned,
    required this.color,
    required this.alignedColor,
    required this.muted,
  });
  final double? angle;
  final bool aligned;
  final Color color, alignedColor, muted;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), r = size.shortestSide * .38;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7;
    final active = aligned ? alignedColor : color;
    if (angle != null && aligned) {
      canvas.drawCircle(
        center,
        r * 1.3,
        Paint()
          ..shader = RadialGradient(
            colors: [active.withValues(alpha: .4), active.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: r * 1.3)),
      );
    }
    canvas.drawCircle(center, r, paint..color = muted.withValues(alpha: .4));
    if (angle != null && aligned) {
      canvas.drawCircle(center, r, Paint()..color = active);
      canvas.save();
      canvas.translate(center.dx - 5, center.dy - r - 6);
      KaabaSymbolPainter(Colors.black87).paint(canvas, const Size.square(10));
      canvas.restore();
    }
    if (angle == null) {
      canvas.drawLine(
        center - const Offset(5, 0),
        center + const Offset(5, 0),
        paint..color = muted,
      );
      return;
    }
    final turn = angle! * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2,
      turn,
      false,
      paint..color = active,
    );
    if (!aligned) {
      final point = center + Offset(math.sin(turn), -math.cos(turn)) * r;
      canvas.drawPath(
        Path()..addPolygon([
          for (var i = 0; i < 6; i++)
            point +
                Offset(math.sin(i * math.pi / 3), -math.cos(i * math.pi / 3)) *
                    5,
        ], true),
        Paint()..color = active,
      );
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.drawPath(
      Path()
        ..moveTo(0, -11)
        ..lineTo(-6, 5)
        ..lineTo(0, 2)
        ..lineTo(6, 5)
        ..close(),
      Paint()..color = aligned ? Colors.white : active,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(HomeQiblaIndicatorPainter old) =>
      angle != old.angle ||
      aligned != old.aligned ||
      color != old.color ||
      alignedColor != old.alignedColor ||
      muted != old.muted;
}

class _HomeExpandChevron extends StatefulWidget {
  const _HomeExpandChevron({
    required this.expanded,
    required this.active,
    required this.color,
  });
  final bool expanded, active;
  final Color color;
  @override
  State<_HomeExpandChevron> createState() => _HomeExpandChevronState();
}

class _HomeExpandChevronState extends State<_HomeExpandChevron>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..addStatusListener(_status);
  Timer? _pause;
  bool _enabled = false;

  void _status(AnimationStatus status) {
    if (!_enabled) return;
    if (status == AnimationStatus.completed) _pulse.reverse();
    if (status == AnimationStatus.dismissed) {
      _pause?.cancel();
      _pause = Timer(const Duration(seconds: 3), () {
        if (mounted && _enabled) _pulse.forward();
      });
    }
  }

  void _sync() {
    final enabled =
        widget.active &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (_enabled == enabled) return;
    _enabled = enabled;
    _pause?.cancel();
    if (enabled) {
      _pulse.forward(from: 0);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_HomeExpandChevron old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _pause?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _pulse,
    builder: (context, _) {
      final value = Curves.easeInOut.transform(_pulse.value);
      return Transform.translate(
        key: const ValueKey('home-prayer-chevron-motion'),
        offset: Offset(0, (widget.expanded ? -1 : 1) * value * 1.2),
        child: Icon(
          widget.expanded
              ? Icons.expand_less_rounded
              : Icons.expand_more_rounded,
          key: const ValueKey('home-prayer-expand-chevron'),
          size: 19,
          color: widget.color,
          shadows: [
            Shadow(
              color: widget.color.withValues(alpha: .15 + value * .5),
              blurRadius: 2 + value * 9,
            ),
          ],
        ),
      );
    },
  );
}
