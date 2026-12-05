import 'dart:async';
import 'package:flutter/material.dart';
import '../localization/app_localization.dart';

String readingDurationTime(Duration elapsed) =>
    '${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}';

String sessionDurationMessage(BuildContext context, Duration elapsed) => context
    .tr('session.elapsed', args: {'duration': readingDurationTime(elapsed)});

/// Counts only time spent in the visible, resumed reader. Audio duration is
/// deliberately separate. The ticker rebuilds this small label, not the page.
class ReadingDurationBadge extends StatefulWidget {
  const ReadingDurationBadge({super.key, this.active = true, this.stopwatch});
  final bool active;
  final Stopwatch? stopwatch;
  @override
  State<ReadingDurationBadge> createState() => _ReadingDurationBadgeState();
}

class _ReadingDurationBadgeState extends State<ReadingDurationBadge>
    with WidgetsBindingObserver {
  late final _watch = widget.stopwatch ?? Stopwatch();
  Timer? _ticker;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _update();
      if (mounted) setState(() {});
    });
  }

  void _update() {
    final visible =
        widget.active &&
        _resumed &&
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        TickerMode.valuesOf(context).enabled;
    if (visible) {
      _watch.start();
    } else {
      _watch.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(covariant ReadingDurationBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _update();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _watch.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: context.tr('reading.duration', fallback: 'مدة القراءة'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.timer_outlined, size: 15),
          const SizedBox(width: 4),
          Text(
            readingDurationTime(_watch.elapsed),
            key: const ValueKey('reading-duration'),
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}
