import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// A single finger turns pages at normal scale.
/// Pinch zoom and panning a magnified sheet stay inside the page.
class QuranPageViewport extends StatefulWidget {
  const QuranPageViewport({
    super.key,
    required this.page,
    required this.child,
    required this.pageController,
    this.onZoomChanged,
    this.vertical = false,
  });

  final int page;
  final bool vertical;
  final Widget child;
  final PageController pageController;
  final ValueChanged<bool>? onZoomChanged;

  @override
  State<QuranPageViewport> createState() => _QuranPageViewportState();
}

class _QuranPageViewportState extends State<QuranPageViewport> {
  final transform = TransformationController();
  final pointers = <int>{};
  Drag? pageDrag;
  ScrollHoldController? pageHold;
  Offset travel = Offset.zero;
  int? startingPage;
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
    setState(() => zoomed = value);
    widget.onZoomChanged?.call(value);
  }

  void _pointerDown(PointerDownEvent event) {
    if (pointers.isEmpty) {
      pinching = false;
      startedAtNormalScale = !zoomed;
      travel = Offset.zero;
      if (widget.pageController.hasClients) {
        startingPage = widget.pageController.page!.round();
        if (startedAtNormalScale) {
          // A new touch immediately catches a page that is still settling.
          pageHold = widget.pageController.position.hold(() => pageHold = null);
        }
      }
    }
    pointers.add(event.pointer);
    if (pointers.length > 1) {
      pinching = true;
      _cancelPageDrag(restorePage: true);
    }
  }

  void _pointerEnd(PointerEvent event) {
    pointers.remove(event.pointer);
    if (event is PointerCancelEvent) _cancelPageDrag(restorePage: true);
    if (pointers.isEmpty && pageDrag == null) {
      pageHold?.cancel();
      pageHold = null;
    }
    // Keep `pinching` until the next sequence: ScaleGestureRecognizer can
    // restart after one of two fingers lifts, even at the original scale.
  }

  void _start(ScaleStartDetails details) {
    pinching |= details.pointerCount > 1;
    if (pinching) _cancelPageDrag(restorePage: true);
  }

  void _update(ScaleUpdateDetails details) {
    pinching |= details.pointerCount > 1 || (details.scale - 1).abs() > .01;
    if (pinching) {
      _cancelPageDrag(restorePage: true);
      return;
    }
    if (!startedAtNormalScale || zoomed || !widget.pageController.hasClients) {
      return;
    }
    travel += details.focalPointDelta;
    var delta = widget.vertical
        ? details.focalPointDelta.dy
        : details.focalPointDelta.dx;
    if (pageDrag == null) {
      final primary = widget.vertical ? travel.dy : travel.dx;
      final cross = widget.vertical ? travel.dx : travel.dy;
      if (primary.abs() <= cross.abs()) return;
      final position =
          widget.pageController.position as ScrollPositionWithSingleContext;
      final activeDrag = ScrollDragController(
        delegate: position,
        details: DragStartDetails(
          sourceTimeStamp: details.sourceTimeStamp,
          globalPosition: details.focalPoint,
          localPosition: details.localFocalPoint,
          kind: PointerDeviceKind.touch,
        ),
        onDragCanceled: () => pageDrag = null,
      );
      position.beginActivity(_PageDragActivity(position, activeDrag));
      pageDrag = activeDrag;
      delta = primary;
    }
    pageDrag?.update(
      DragUpdateDetails(
        sourceTimeStamp: details.sourceTimeStamp,
        delta: widget.vertical ? Offset(0, delta) : Offset(delta, 0),
        primaryDelta: delta,
        globalPosition: details.focalPoint,
        localPosition: details.localFocalPoint,
      ),
    );
  }

  void _end(ScaleEndDetails details) {
    if (!startedAtNormalScale || pinching || zoomed) {
      _cancelPageDrag(restorePage: true);
      return;
    }
    final activeDrag = pageDrag;
    pageDrag = null;
    if (activeDrag == null) return;
    final velocity = details.velocity.pixelsPerSecond;
    var speed = widget.vertical ? velocity.dy : velocity.dx;
    final position = widget.pageController.position;
    final physics = position.physics;
    // A deliberate short drag should commit even when the finger pauses before
    // lifting. The stock pager otherwise requires half a screen at low speed.
    final origin = startingPage;
    if (origin != null && speed.abs() < physics.minFlingVelocity) {
      final distance =
          (widget.pageController.page! - origin) * position.viewportDimension;
      final threshold = (position.viewportDimension * .12).clamp(32.0, 64.0);
      if (distance.abs() >= threshold) {
        final reversed =
            position.axisDirection == AxisDirection.left ||
            position.axisDirection == AxisDirection.up;
        speed =
            distance.sign *
            (reversed ? 1 : -1) *
            (physics.minFlingVelocity + 1);
      }
    }
    speed = speed.abs() < physics.minFlingVelocity
        ? 0
        : speed.clamp(-physics.maxFlingVelocity, physics.maxFlingVelocity);
    // Critical damping alone does not prevent overshoot when a fast finger
    // releases close to the destination. Bound the incoming spring velocity
    // by the remaining distance so it never passes the sheet and recoils.
    if (speed != 0 && !position.outOfRange) {
      final reversed =
          position.axisDirection == AxisDirection.left ||
          position.axisDirection == AxisDirection.up;
      final logicalSpeed = reversed ? speed : -speed;
      final page = widget.pageController.page!;
      final tolerance = physics.toleranceFor(position);
      final target =
          (page +
                  (logicalSpeed > tolerance.velocity
                      ? .5
                      : logicalSpeed < -tolerance.velocity
                      ? -.5
                      : 0))
              .roundToDouble();
      final remaining = (target - page) * position.viewportDimension;
      if (remaining * logicalSpeed > 0) {
        final spring = physics.spring;
        final limit =
            remaining.abs() * math.sqrt(spring.stiffness / spring.mass);
        speed = speed.clamp(-limit, limit);
      }
    }
    activeDrag.end(
      DragEndDetails(
        velocity: Velocity(
          pixelsPerSecond: widget.vertical
              ? Offset(0, speed)
              : Offset(speed, 0),
        ),
        primaryVelocity: speed,
      ),
    );
  }

  void _cancelPageDrag({required bool restorePage}) {
    final hadActivity = pageDrag != null || pageHold != null;
    final activeDrag = pageDrag;
    pageDrag = null;
    activeDrag?.cancel();
    pageHold?.cancel();
    pageHold = null;
    if (restorePage &&
        hadActivity &&
        startingPage != null &&
        widget.pageController.hasClients) {
      widget.pageController.jumpToPage(startingPage!);
    }
  }

  @override
  void dispose() {
    final controller = widget.pageController;
    final activeDrag = pageDrag;
    final activeHold = pageHold;
    if ((activeDrag != null || activeHold != null) && controller.hasClients) {
      // Cancelling scroll activity dispatches notifications. Wait until the
      // deactivated sheet is gone, and never cancel a newer gesture's activity.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!controller.hasClients) return;
        // Disposing/replacing an activity clears its handle through its
        // cancellation callback, so these checks also avoid stale controllers.
        if (activeDrag != null && identical(pageDrag, activeDrag)) {
          activeDrag.cancel();
        }
        if (activeHold != null && identical(pageHold, activeHold)) {
          activeHold.cancel();
        }
      });
    }
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.clamp(0.0, 900.0);
      final media = MediaQuery.of(context);
      return Center(
        child: Listener(
          onPointerDown: _pointerDown,
          onPointerUp: _pointerEnd,
          onPointerCancel: _pointerEnd,
          child: MediaQuery(
            // Scale recognition doubles touch slop for panning. Match the
            // ordinary page-drag threshold so short swipes respond as readily.
            data: media.copyWith(
              gestureSettings: DeviceGestureSettings(
                touchSlop: (media.gestureSettings.touchSlop ?? kTouchSlop) / 2,
              ),
            ),
            child: InteractiveViewer(
              transformationController: transform,
              panEnabled: zoomed,
              minScale: 1,
              maxScale: 5,
              onInteractionStart: _start,
              onInteractionUpdate: _update,
              onInteractionEnd: _end,
              child: MediaQuery(
                // Ayah tap/long-press recognizers retain their original settings.
                data: media,
                child: SizedBox(
                  width: width,
                  height: constraints.maxHeight,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Keep the sheet hit-testable so a second finger can join an active swipe
/// and a new swipe can catch the following settling animation.
class _PageDragActivity extends DragScrollActivity {
  _PageDragActivity(ScrollActivityDelegate delegate, this.drag)
    : super(delegate, drag);

  final ScrollDragController drag;

  @override
  bool get shouldIgnorePointer => false;

  @override
  void dispose() {
    drag.dispose();
    super.dispose();
  }
}
