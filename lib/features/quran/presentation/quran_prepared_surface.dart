import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/localization/app_localization.dart';

/// Serialize expensive offscreen raster work and stop starting it during a drag.
class QuranSheetRasterQueue {
  QuranSheetRasterQueue(this.controller, {this.firstPage = 1});
  final PageController controller;
  final int firstPage;
  final _pending = <Object, ({int page, Future<void> Function() capture})>{};
  bool _busy = false, _scheduled = false, _disposed = false;

  void enqueue(Object owner, int page, Future<void> Function() capture) {
    if (_disposed) return;
    _pending[owner] = (page: page, capture: capture);
    resume();
  }

  void cancel(Object owner) => _pending.remove(owner);

  void resume() {
    if (_disposed || _busy || _scheduled || _pending.isEmpty) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _next();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _next() async {
    if (_disposed ||
        _busy ||
        _pending.isEmpty ||
        !controller.hasClients ||
        controller.position.isScrollingNotifier.value) {
      return;
    }
    final page = (controller.page ?? controller.initialPage) + firstPage;
    final owners = _pending.keys.toList()
      ..sort(
        (a, b) => (_pending[a]!.page - page).abs().compareTo(
          (_pending[b]!.page - page).abs(),
        ),
      );
    final job = _pending.remove(owners.first)!;
    _busy = true;
    try {
      await job.capture();
    } finally {
      _busy = false;
      resume();
    }
  }

  void dispose() {
    _disposed = true;
    _pending.clear();
  }
}

/// Keep the real layout, gestures and semantics; move a prepared pixel surface
/// while turning pages. Zoom returns to vector text, preserving sharpness.
class QuranPreparedSurface extends StatefulWidget {
  const QuranPreparedSurface({
    super.key,
    required this.queue,
    required this.page,
    required this.enabled,
    required this.child,
  });
  final QuranSheetRasterQueue queue;
  final int page;
  final bool enabled;
  final Widget child;
  @override
  State<QuranPreparedSurface> createState() => _QuranPreparedSurfaceState();
}

class _QuranPreparedSurfaceState extends State<QuranPreparedSurface> {
  final boundaryKey = GlobalKey();
  ui.Image? image;
  int generation = 0;
  double pixelRatio = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    pixelRatio = MediaQuery.devicePixelRatioOf(context);
    Directionality.of(context);
    LocalizationScope.maybeOf(context);
    Theme.of(context);
    _invalidate();
  }

  @override
  void didUpdateWidget(covariant QuranPreparedSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.child, oldWidget.child) ||
        widget.enabled != oldWidget.enabled) {
      _invalidate();
    }
  }

  void _invalidate() {
    generation++;
    widget.queue.cancel(this);
    image?.dispose();
    image = null;
    if (!widget.enabled) return;
    final requested = generation;
    widget.queue.enqueue(this, widget.page, () => _capture(requested));
  }

  Future<void> _capture(int requested) async {
    if (!mounted || requested != generation || !widget.enabled) return;
    final boundary = boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary ||
        !boundary.attached ||
        !boundary.hasSize ||
        boundary.size.isEmpty) {
      return;
    }
    ui.Image? prepared;
    try {
      // Cached sliver children have layout but may never have painted. Record
      // their real display list before rasterizing it, without showing them.
      boundary.markNeedsPaint();
      PaintingContext.repaintCompositedChild(
        boundary,
        debugAlsoPaintedParent: true,
      );
      // Seven nearby surfaces at most, each bounded to 3MP (about 12MB).
      final ratio = math.min(
        pixelRatio,
        math.sqrt(3000000 / (boundary.size.width * boundary.size.height)),
      );
      prepared = await boundary.toImage(pixelRatio: ratio);
      if (!mounted || requested != generation || !widget.enabled) return;
      setState(() {
        image = prepared;
        prepared = null;
      });
      if (const bool.fromEnvironment('HAQ_FRAME_DIAGNOSTICS')) {
        debugPrint('HAQ_QURAN_SURFACE ready ${widget.page}');
      }
    } catch (error) {
      // Keep the interactive vector page if a device cannot prepare a surface.
      if (const bool.fromEnvironment('HAQ_FRAME_DIAGNOSTICS')) {
        debugPrint(
          'HAQ_QURAN_SURFACE fallback ${widget.page} ${error.runtimeType}',
        );
      }
    } finally {
      prepared?.dispose();
    }
  }

  @override
  void dispose() {
    generation++;
    widget.queue.cancel(this);
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Opacity(
        opacity: image == null ? 1 : 0,
        alwaysIncludeSemantics: true,
        child: RepaintBoundary(key: boundaryKey, child: widget.child),
      ),
      if (image != null)
        IgnorePointer(
          child: RawImage(image: image, fit: BoxFit.contain),
        ),
    ],
  );
}
