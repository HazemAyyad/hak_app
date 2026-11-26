import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Opt-in frame evidence for a profile build; absent from normal builds.
class QuranFrameDiagnostics {
  static const enabled = bool.fromEnvironment('HAQ_FRAME_DIAGNOSTICS');
  int _page = 0;
  int _session = 0;
  String _reader = 'quran';
  void start(int page, {String reader = 'quran'}) {
    _page = page;
    _reader = reader;
    _session = DateTime.now().microsecondsSinceEpoch;
    if (enabled && kProfileMode) {
      SchedulerBinding.instance.addTimingsCallback(_frames);
    }
  }

  void page(int value) => _page = value;

  void _frames(List<FrameTiming> timings) {
    for (final timing in timings) {
      final payload = {
        'page': _page,
        'reader': _reader,
        'session': _session,
        'buildUs': timing.buildDuration.inMicroseconds,
        'rasterUs': timing.rasterDuration.inMicroseconds,
        'totalUs': timing.totalSpan.inMicroseconds,
        'atUs': DateTime.now().microsecondsSinceEpoch,
      };
      debugPrint('HAQ_QURAN_FRAME ${jsonEncode(payload)}');
    }
  }

  void stop() {
    if (enabled && kProfileMode) {
      SchedulerBinding.instance.removeTimingsCallback(_frames);
    }
  }
}
