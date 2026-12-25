import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/data/quran_downloads.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';

class StubHttp implements HttpClientAdapter {
  StubHttp(this.reply);
  final FutureOr<ResponseBody> Function(RequestOptions) reply;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async => reply(options);
  @override
  void close({bool force = false}) {}
}

Future<void> waitState(
  QuranDownloads store,
  String id,
  QuranDownloadState state,
) async {
  final limit = DateTime.now().add(const Duration(seconds: 5));
  while (store.entries[id]?.state != state) {
    if (DateTime.now().isAfter(limit)) {
      throw StateError(
        'Expected $state, got ${store.entries[id]?.state}: ${store.entries[id]?.error}',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

QuranAudioTrack track({String id = 'test:1', String version = 'v1'}) =>
    QuranAudioTrack(
      id: id,
      recitation: 'test',
      reciter: 'قارئ',
      title: 'الفاتحة',
      surah: 1,
      url: 'https://example.test/$id.mp3',
      version: version,
      quality: '128 kbps',
    );
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late QuranDownloads downloads;
  final audio = Uint8List.fromList([0xff, 0xfb, ...List.filled(1022, 42)]);
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('quran_download_test_');
  });
  tearDown(() async {
    downloads.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test(
    'catalog validates availability and distinguishes chapter/verse versions',
    () async {
      downloads = QuranDownloads(directory: directory);
      final repo = QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final catalog = QuranAudioCatalog.fromJson(
        jsonDecode(File('assets/quran/audio_catalog.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      expect(catalog.recitations.length, greaterThan(200));
      final verse = catalog.recitations.firstWhere(
        (r) => r.id == 'everyayah:alafasy',
      );
      final chapter = catalog.recitations.firstWhere(
        (r) => r.id == 'mp3quran:123',
      );
      expect(verse.track(repo, 2, ayah: 3).url, endsWith('002003.mp3'));
      expect(chapter.track(repo, 2).url, endsWith('/002.mp3'));
      expect(() => verse.track(repo, 1, ayah: 8), throwsArgumentError);
      expect(
        verse.track(repo, 1, ayah: 1).storageKey,
        isNot(chapter.track(repo, 1).storageKey),
      );
      expect(track().storageKey, isNot(track(version: 'v2').storageKey));
      for (final id in ['everyayah:luhaydan', 'everyayah:juhany']) {
        final reciter = catalog.approvedRecitations.singleWhere(
          (r) => r.id == id,
        );
        var verseCount = 0;
        for (final surah in repo.surahs) {
          expect(reciter.surahClips[surah.id]!.length, surah.ayahCount);
          verseCount += reciter.surahClips[surah.id]!.length;
          final first = reciter.track(repo, surah.id, ayah: 1);
          final last = reciter.track(repo, surah.id, ayah: surah.ayahCount);
          expect(first.isClipped, isTrue);
          expect(first.storageKey, last.storageKey);
          expect(first.id, isNot(last.id));
          expect(first.storageKey, first.downloadTrack.storageKey);
          expect(
            QuranAudioTrack.fromJson(first.toJson()).clipStartMs,
            first.clipStartMs,
          );
        }
        expect(verseCount, 6236);
      }
      expect(
        catalog.recitations
            .singleWhere((r) => r.id == 'everyayah:juhany')
            .track(repo, 2, ayah: 1)
            .url,
        'https://audio.ayah.app/juhany/002-2.mp3',
      );
      final juhany = catalog.recitations.singleWhere(
        (r) => r.id == 'everyayah:juhany',
      );
      expect(juhany.updated, 'juhany-ayah-v2');
      final timings =
          jsonDecode(
                File('tool/data/juhany_ayah_timings.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      for (final surah in repo.surahs) {
        final bounds = (timings['${surah.id}'] as List).cast<int>();
        final filename = surah.id.toString().padLeft(3, '0');
        for (var ayah = 1; ayah <= surah.ayahCount; ayah++) {
          final track = juhany.track(repo, surah.id, ayah: ayah);
          expect(track.url, 'https://audio.ayah.app/juhany/$filename-2.mp3');
          expect(track.clipStartMs, bounds[ayah - 1]);
          expect(track.clipEndMs, bounds[ayah]);
          expect(track.downloadId, 'everyayah:juhany:${surah.id}:source');
        }
      }
      expect(juhany.track(repo, 2, ayah: 25).clipStartMs, 302510);
      expect(juhany.track(repo, 2, ayah: 26).clipStartMs, 331249);

      final tunaiji = catalog.recitations.singleWhere(
        (r) => r.id == 'everyayah:tunaiji',
      );
      expect(tunaiji.surahClips.keys, orderedEquals([14]));
      expect(tunaiji.surahClips[14], hasLength(repo.surah(14).ayahCount));
      final ibrahim = [
        for (var ayah = 1; ayah <= repo.surah(14).ayahCount; ayah++)
          tunaiji.track(repo, 14, ayah: ayah),
      ];
      for (final (index, track) in ibrahim.indexed) {
        expect(track.ayah, index + 1);
        expect(
          track.url,
          'https://cdn.mp3quran.net/audio/khalifa-tunaiji/r1/014.mp3',
        );
        expect(track.downloadId, 'everyayah:tunaiji:14:source');
        expect(track.clipEndMs, greaterThan(track.clipStartMs!));
        if (index > 0) {
          expect(
            track.clipStartMs,
            greaterThanOrEqualTo(ibrahim[index - 1].clipEndMs!),
          );
        }
      }
      expect(ibrahim.first.clipStartMs, 6120);
      expect(ibrahim[1].clipStartMs, 27750);
      expect(ibrahim.last.clipEndMs, 1056726);
      expect(tunaiji.track(repo, 15, ayah: 1).url, endsWith('/015001.mp3'));
    },
  );
  test(
    'segmented ayahs share one download, restart, verification and removal',
    () async {
      var calls = 0;
      final dio = Dio()
        ..httpClientAdapter = StubHttp((_) {
          calls++;
          return ResponseBody.fromBytes(
            audio,
            200,
            headers: {
              'content-length': ['${audio.length}'],
            },
          );
        });
      QuranAudioTrack verse(int ayah) => QuranAudioTrack.fromJson({
        ...track(id: 'everyayah:luhaydan:1:$ayah').toJson(),
        'recitation': 'everyayah:luhaydan',
        'ayah': ayah,
        'clipStartMs': (ayah - 1) * 1000,
        'clipEndMs': ayah * 1000,
      });
      downloads = QuranDownloads(directory: directory, dio: dio);
      await downloads.enqueueAll([verse(1), verse(2), verse(1)]);
      await waitState(
        downloads,
        verse(1).downloadId,
        QuranDownloadState.complete,
      );
      await downloads.flush();
      expect(calls, 1);
      expect(downloads.entries.length, 1);
      expect(await downloads.localFile(verse(2), verify: true), isNotNull);
      expect(await downloads.diskUsage(), audio.length);
      final restored = QuranDownloads(directory: directory);
      await restored.initialize();
      expect(await restored.localFile(verse(2), verify: true), isNotNull);
      final updated = QuranAudioTrack.fromJson({
        ...verse(2).toJson(),
        'version': 'new-source',
      });
      expect(await restored.localFile(updated), isNull);
      await restored.remove(verse(2).downloadId);
      expect(await restored.localFile(verse(1)), isNull);
      expect(await restored.diskUsage(), 0);
      restored.dispose();
      await restored.flush();
    },
  );
  test(
    'completed file survives restart, verifies digest and updates real disk size after delete',
    () async {
      final dio = Dio()
        ..httpClientAdapter = StubHttp(
          (_) => ResponseBody.fromBytes(
            audio,
            200,
            headers: {
              'content-length': ['${audio.length}'],
            },
          ),
        );
      downloads = QuranDownloads(directory: directory, dio: dio);
      await downloads.enqueue(track());
      await waitState(downloads, track().id, QuranDownloadState.complete);
      final file = await downloads.localFile(track(), verify: true);
      expect(file, isNotNull);
      expect(await file!.readAsBytes(), audio);
      expect(await downloads.diskUsage(), audio.length);
      // Wait for the atomic completion manifest before emulating a restart.
      while (!File('${directory.path}/index.json').existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final restored = QuranDownloads(directory: directory);
      await restored.initialize();
      expect(await restored.localFile(track(), verify: true), isNotNull);
      await file.writeAsBytes([0xff, 0xfb, ...List.filled(1022, 11)]);
      expect(await restored.localFile(track(), verify: true), isNull);
      expect(restored.entries[track().id]!.state, QuranDownloadState.failed);
      await restored.remove(track().id);
      expect(await restored.diskUsage(), 0);
      restored.dispose();
    },
  );
  test(
    'range resumes only from the acknowledged offset; ignored range restarts',
    () async {
      final partial = File('${directory.path}/${track().storageKey}.mp3.part');
      await partial.writeAsBytes(audio.take(200).toList());
      var call = 0;
      final dio = Dio()
        ..httpClientAdapter = StubHttp((options) {
          expect(options.headers['Range'], 'bytes=200-');
          call++;
          return ResponseBody.fromBytes(
            audio.skip(200).toList(),
            206,
            headers: {
              'content-length': ['824'],
              'content-range': ['bytes 200-1023/1024'],
            },
          );
        });
      downloads = QuranDownloads(directory: directory, dio: dio);
      await downloads.enqueue(track());
      await waitState(downloads, track().id, QuranDownloadState.complete);
      expect(await (await downloads.localFile(track()))!.readAsBytes(), audio);
      expect(call, 1);
      await downloads.remove(track().id);
      await partial.writeAsBytes(audio.take(200).toList());
      dio.httpClientAdapter = StubHttp(
        (_) => ResponseBody.fromBytes(
          audio,
          200,
          headers: {
            'content-length': ['1024'],
          },
        ),
      );
      await downloads.enqueue(track());
      await waitState(downloads, track().id, QuranDownloadState.complete);
      expect(await (await downloads.localFile(track()))!.readAsBytes(), audio);
    },
  );
  test(
    'partial or HTML responses cannot become playable; retry succeeds',
    () async {
      var valid = false;
      final dio = Dio()
        ..httpClientAdapter = StubHttp(
          (_) => ResponseBody.fromBytes(
            valid ? audio : List.filled(1024, 60),
            200,
            headers: {
              'content-length': ['1024'],
            },
          ),
        );
      downloads = QuranDownloads(directory: directory, dio: dio);
      await downloads.enqueue(track());
      await waitState(downloads, track().id, QuranDownloadState.failed);
      expect(await downloads.localFile(track()), isNull);
      expect(await downloads.diskUsage(), 0);
      valid = true;
      await downloads.enqueue(track());
      await waitState(downloads, track().id, QuranDownloadState.complete);
      expect(await downloads.localFile(track()), isNotNull);
    },
  );
  test(
    'pause/remove an active task leaves other queued downloads intact',
    () async {
      final chunks = StreamController<Uint8List>();
      final dio = Dio()
        ..httpClientAdapter = StubHttp(
          (options) => options.uri.path.contains('test:1')
              ? ResponseBody(
                  chunks.stream,
                  200,
                  headers: {
                    'content-length': ['1024'],
                  },
                )
              : ResponseBody.fromBytes(
                  audio,
                  200,
                  headers: {
                    'content-length': ['1024'],
                  },
                ),
        );
      downloads = QuranDownloads(directory: directory, dio: dio);
      await downloads.enqueueAll([track(), track(id: 'test:2')]);
      await waitState(downloads, track().id, QuranDownloadState.downloading);
      chunks.add(Uint8List.fromList(audio.take(200).toList()));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final removed = downloads.remove(track().id);
      await chunks.close();
      await removed;
      await waitState(downloads, 'test:2', QuranDownloadState.complete);
      expect(downloads.entries.containsKey(track().id), isFalse);
      expect(await downloads.diskUsage(), 1024);
    },
  );
}
