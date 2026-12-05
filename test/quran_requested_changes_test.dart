import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/quran/data/quran_audio.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_cached_search.dart';
import 'package:haq_app/features/quran/data/quran_downloads.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_tafsir_text.dart';
import 'package:haq_app/features/prayer/data/prayer_controller.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:haq_app/features/settings/data/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'quran_media_test.dart' show StubHttp;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('haq-quran-request-');
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test(
    'Mukhtasar is first, Muyassar second, provider text is preserved and mismatched verses fail',
    () async {
      expect(availableTafsirSources(mukhtasarTafsirSource).keys.take(2), [
        -1,
        16,
      ]);
      var ayah = '31';
      const sourceText = 'وجعلني كثير النفع للعباد أينما كنت.';
      final dio = Dio()
        ..httpClientAdapter = StubHttp((options) {
          return ResponseBody.fromString(
            jsonEncode({
              'result': {'sura': '19', 'aya': ayah, 'translation': sourceText},
            }),
            200,
            headers: {
              'content-type': ['application/json'],
            },
          );
        });
      final content = QuranContent(dio: dio, directory: directory);
      final text = await content.tafsir('19:31', mukhtasarTafsirSource);
      expect(text.originalHtml, sourceText);
      expect(text.keys, ['19:31']);
      final repository = QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final matches = await searchQuranCache(content, repository, 'كثير النفع');
      expect(matches.single.verse.key, '19:31');
      expect(matches.single.source, tafsirSources[mukhtasarTafsirSource]);
      ayah = '33';
      await expectLater(
        content.tafsir('19:32', mukhtasarTafsirSource),
        throwsFormatException,
      );
    },
  );

  test(
    'tafsir quotations retain their exact wording while explanation stays in the base color',
    () {
      final span = quranTafsirSpan(
        'شرح ﴿رَبِّ زِدْنِي عِلْمًا﴾ ثم '
        '<span class="quran">وَقُل رَّبِّ</span> تفسير {الْحَمْدُ لِلَّهِ}<script>hidden</script>',
        const TextStyle(color: Colors.black),
        Colors.teal,
      );
      expect(
        span.toPlainText(),
        'شرح ﴿رَبِّ زِدْنِي عِلْمًا﴾ ثم وَقُل رَّبِّ تفسير {الْحَمْدُ لِلَّهِ}',
      );
      final children = span.children!.cast<TextSpan>();
      expect(
        children
            .where((child) => child.style?.color == Colors.teal)
            .map((child) => child.text),
        ['﴿رَبِّ زِدْنِي عِلْمًا﴾', 'وَقُل رَّبِّ', '{الْحَمْدُ لِلَّهِ}'],
      );
      expect(children.first.style?.color, isNull);
    },
  );

  test(
    'the approved readers replace removed selections with Husary and preserve favorites',
    () async {
      final repository = QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final catalog = await QuranAudioCatalog.load();
      expect(
        catalog.approvedRecitations
            .where((row) => !row.verseAudio)
            .map((row) => row.id),
        QuranAudioCatalog.approvedChapterIds,
      );
      expect(
        catalog.approvedRecitations
            .where((row) => row.verseAudio)
            .map((row) => row.id),
        QuranAudioCatalog.approvedVerseIds,
      );
      final recordings = {
        for (final row in catalog.approvedRecitations) row.id: row,
      };
      expect(
        recordings.values.where((row) => row.id.startsWith('ayah:')).length,
        37,
      );
      expect(
        recordings.values
            .where((row) => row.id.startsWith('quranicaudio:'))
            .length,
        21,
      );
      expect(
        recordings['ayah:dosari']!.track(repository, 17).url,
        'https://audio.ayah.app/dosari/017-2.mp3',
      );
      expect(
        recordings['quranicaudio:168']!.track(repository, 2).url,
        'https://download.quranicaudio.com/qdc/siddiq_minshawi/kids_repeat/2.mp3',
      );
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        'quran.audio.v1',
        jsonEncode({
          'chapter': 'mp3quran:123',
          'verse': 'everyayah:fares-abbad',
          'favorites': ['mp3quran:102'],
        }),
      );
      final media = QuranMedia(
        repository: () => repository,
        preferences: () => preferences,
        downloads: QuranDownloads(directory: directory),
      );
      await media.initialize();
      expect(media.selectedChapter, 'mp3quran:118');
      expect(media.selectedVerse, 'everyayah:husary');
      expect(media.favorites, contains('mp3quran:102'));
      expect(
        jsonDecode(preferences.getString('quran.audio.v1')!)['chapter'],
        'mp3quran:123',
      );
      media.dispose();
    },
  );

  test(
    'Hijri and Gregorian dates follow the prayer zone at midnight and apply the saved correction',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final config = PrayerConfig(
        location: PrayerLocation(
          latitude: 31.53,
          longitude: 35.1,
          zone: 'Asia/Hebron',
          label: 'الخليل',
        ),
      );
      await preferences.setString(
        'prayer.config.v1.guest',
        jsonEncode(config.toJson()),
      );
      final settings = AppSettings(preferences, 'guest');
      await settings.set('hijriOffset', 1);
      final controller = PrayerController(
        preferences,
        scopeOf: () => 'guest',
        autoTick: false,
        clock: () => DateTime.utc(2026, 11, 19, 23, 30),
      );
      expect(controller.localNow.day, 20);
      expect(controller.hijriParts, (day: 11, month: 6, year: 1448));
      await settings.set('correctHijri', false);
      expect(controller.hijriParts, (day: 10, month: 6, year: 1448));
      controller.dispose();
      settings.dispose();
    },
  );

  test(
    'new and legacy AI reminder choices resolve to Haq current recordings',
    () {
      final defaultConfig = PrayerConfig();
      expect(defaultConfig.reminderSound, PrayerReminderSound.prayerNow);
      final legacy = defaultConfig.toJson()..['reminderSound'] = 'defaultVoice';
      expect(
        PrayerConfig.fromJson(legacy).reminderSound,
        PrayerReminderSound.prayerNow,
      );
      expect(
        PrayerConfig(
          reminderSound: PrayerReminderSound.defaultVoice,
        ).reminderSound,
        PrayerReminderSound.prayerNow,
      );
      expect(
        defaultConfig
            .copyWith(reminderSound: PrayerReminderSound.prayerNowOld)
            .reminderSound,
        PrayerReminderSound.prayerNowOld,
      );
    },
  );
}
