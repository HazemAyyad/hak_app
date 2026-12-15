import 'dart:async';
import 'package:flutter/material.dart';
import '../data/quran_audio_models.dart';
import '../data/quran_downloads.dart';

Future<bool> requestPlaybackDownload(
  NavigatorState navigator,
  QuranDownloads downloads,
  List<QuranAudioTrack> tracks,
  bool Function() current,
) async {
  Future<bool> ask(String title, String button) async {
    if (!current() || !navigator.mounted) return false;
    return await showDialog<bool>(
          context: navigator.overlay!.context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(
              '${tracks.first.reciter}\n${tracks.first.title}'
              '${tracks.length > 1 ? " • ${tracks.length} ملفات" : ""}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('ليس الآن'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(button),
              ),
            ],
          ),
        ) ??
        false;
  }

  if (!await ask('تحميل التلاوة قبل الاستماع؟', 'تحميل') || !current()) {
    return false;
  }
  await downloads.enqueueAll(tracks);
  if (!current() || !navigator.mounted) return false;
  final done = Completer<bool>();
  Iterable<QuranDownload?> entries() =>
      tracks.map((t) => downloads.entries[t.downloadId]);
  void check() {
    if (done.isCompleted) return;
    if (!current() ||
        entries().any(
          (e) =>
              e == null ||
              e.state == QuranDownloadState.failed ||
              e.state == QuranDownloadState.paused,
        )) {
      done.complete(false);
    } else if (entries().every(
      (e) => e!.state == QuranDownloadState.complete,
    )) {
      done.complete(true);
    }
  }

  final progress = DialogRoute<void>(
    context: navigator.overlay!.context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('جارٍ تحميل التلاوة'),
      content: ListenableBuilder(
        listenable: downloads,
        builder: (context, _) {
          var fraction = 0.0;
          for (final e in entries()) {
            if (e == null) continue;
            if (e.state == QuranDownloadState.complete) {
              fraction++;
            } else if (e.total > 0) {
              fraction += (e.received / e.total).clamp(0, 1);
            }
          }
          fraction /= tracks.length;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tracks.first.reciter),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: fraction == 0 ? null : fraction),
              Text('${(fraction * 100).floor()}٪'),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إخفاء ومتابعة التحميل'),
        ),
      ],
    ),
  );
  unawaited(navigator.push(progress));
  downloads.addListener(check);
  check();
  final success = await done.future;
  downloads.removeListener(check);
  final visible =
      progress.isCurrent &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  if (progress.isActive) navigator.removeRoute(progress);
  if (!current() || !navigator.mounted) return false;
  if (!success) {
    throw StateError('لم يكتمل تحميل التلاوة. راجع التنزيلات وأعد المحاولة.');
  }
  return visible ||
      await ask('تم تحميل التلاوة. هل تريد الاستماع الآن؟', 'استماع');
}
