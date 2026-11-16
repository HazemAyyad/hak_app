import 'package:flutter/material.dart';

/// A single finger turns pages at normal scale.
/// Pinch zoom and panning a magnified sheet stay inside the page.
class QuranPageViewport extends StatefulWidget {
  const QuranPageViewport({
    super.key,
    required this.page,
    required this.child,
    required this.onSwipe,
    this.onZoomChanged,
    this.vertical = false,
  });

  final int page;
  final bool vertical;
  final Widget child;
  final ValueChanged<int> onSwipe;
  final ValueChanged<bool>? onZoomChanged;

  @override
  State<QuranPageViewport> createState() => _QuranPageViewportState();
}

class _QuranPageViewportState extends State<QuranPageViewport> {
  final transform = TransformationController();
  Offset drag = Offset.zero;
  bool pinching = false;
  bool startedAtNormalScale = true;
  bool zoomed = false;

  @override
  void initState() {
    super.initState();
    transform.addListener(_onTransform);
  }

  void _onTransform() {
    final value = transform.value.getMaxScaleOnAxis() > 1.01;
    if (value == zoomed) return;
    zoomed = value;
    widget.onZoomChanged?.call(value);
  }

  void _start(ScaleStartDetails details) {
    drag = Offset.zero;
    pinching = details.pointerCount > 1;
    startedAtNormalScale = !zoomed;
  }

  void _update(ScaleUpdateDetails details) {
    pinching |= details.pointerCount > 1 || (details.scale - 1).abs() > .01;
    if (!startedAtNormalScale || pinching) return;
    drag += details.focalPointDelta;
  }

  void _end(ScaleEndDetails details) {
    if (!startedAtNormalScale || pinching || zoomed) return;
    final velocity = details.velocity.pixelsPerSecond;
    final travel = widget.vertical ? drag.dy : drag.dx;
    final crossTravel = widget.vertical ? drag.dx : drag.dy;
    final speed = widget.vertical ? velocity.dy : velocity.dx;
    if (travel.abs() <= crossTravel.abs()) return;
    if (travel.abs() < 48 && (travel.abs() < 18 || speed.abs() < 350)) return;
    final advances =
        widget.vertical || Directionality.of(context) == TextDirection.ltr
        ? travel < 0
        : travel > 0;
    widget.onSwipe(advances ? 1 : -1);
  }

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.clamp(0.0, 900.0);
      return Center(
        child: InteractiveViewer(
          transformationController: transform,
          panEnabled: zoomed,
          minScale: 1,
          maxScale: 5,
          onInteractionStart: _start,
          onInteractionUpdate: _update,
          onInteractionEnd: _end,
          child: SizedBox(
            width: width,
            height: constraints.maxHeight,
            child: widget.child,
          ),
        ),
      );
    },
  );
}
