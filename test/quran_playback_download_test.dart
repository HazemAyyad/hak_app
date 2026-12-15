import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/quran/data/quran_downloads.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/presentation/quran_playback_download.dart';

class ManualDownloads extends QuranDownloads {
  @override
  Future<void> enqueueAll(Iterable<QuranAudioTrack> tracks) async {
    for (final t in tracks) {
      entries[t.id] = QuranDownload(
        t,
        state: QuranDownloadState.downloading,
        received: 50,
        total: 100,
      );
    }
  }

  void finish() {
    entries.values.single.state = QuranDownloadState.complete;
    notifyListeners();
  }
}

void main() {
  for (final hidden in [true, false]) {
    testWidgets('download completes with progress hidden=$hidden', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: key, home: const Scaffold()),
      );
      final downloads = ManualDownloads();
      final result = requestPlaybackDownload(key.currentState!, downloads, [
        QuranAudioTrack(
          id: '1',
          recitation: 'test',
          reciter: 'قارئ',
          title: 'يونس',
          surah: 10,
          url: 'https://example.test/10.mp3',
          version: '1',
          quality: '128',
        ),
      ], () => true);
      await tester.pumpAndSettle();
      expect(downloads.entries, isEmpty);
      await tester.tap(find.text('تحميل'));
      await tester.pumpAndSettle();
      expect(find.text('50٪'), findsOneWidget);
      if (hidden) {
        await tester.tap(find.text('إخفاء ومتابعة التحميل'));
        await tester.pumpAndSettle();
      }
      downloads.finish();
      await tester.pumpAndSettle();
      expect(find.text('استماع'), hidden ? findsOneWidget : findsNothing);
      if (hidden) {
        await tester.tap(find.text('ليس الآن'));
        await tester.pumpAndSettle();
      }
      expect(await result, !hidden);
    });
  }
}
