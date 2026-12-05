import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../adhkar/data/adhkar_repository.dart';
import '../../quran/data/quran_repository.dart';
import 'managed_audio.dart';
import '../../articles/data/home_article.dart';

/// Validated public snapshot. Drafts and service settings never enter this model.
class ManagedAppContent {
  ManagedAppContent._(
    this.adhkar,
    this.sakinah,
    this.daily,
    this.audio,
    this.tafsirs,
    this.quranReaderOrder,
    this.smartReminderIds,
    this.floatingSnoozeMinutes,
    this.calendarPolicy,
    this.controlsAdhkar,
    this.articles,
  );
  final AdhkarRepository adhkar;
  final Map<String, Map<String, dynamic>> sakinah;
  final List<Map<String, dynamic>> daily, audio;
  final List<Map<String, dynamic>> tafsirs;
  final List<String>? quranReaderOrder, smartReminderIds;
  final int? floatingSnoozeMinutes;
  final CalendarPolicy calendarPolicy;
  final bool controlsAdhkar;
  final List<HomeArticle> articles;
  void activateAudio() {
    ManagedAudioRegistry.entries = audio;
    ManagedReferenceRegistry.tafsirs = tafsirs;
    ManagedAudioRegistry.quranReaderOrder = quranReaderOrder;
  }

  factory ManagedAppContent.parse(String payload, QuranRepository quran) {
    if (utf8.encode(payload).length > 2 * 1024 * 1024) {
      throw const FormatException('Managed snapshot too large');
    }
    final data = jsonDecode(payload) as Map<String, dynamic>;
    if (data['schema_version'] != 1) {
      throw const FormatException('Unknown managed snapshot');
    }
    final adhkar = AdhkarRepository.fromJson(
      Map<String, dynamic>.from(data['adhkar'] as Map),
      quran,
    );
    final paths = <String, Map<String, dynamic>>{};
    for (final row in List<Map<String, dynamic>>.from(
      data['sakinah'] as List,
    )) {
      final id = row['id'] as String;
      if (!['calm', 'peace', 'gratitude', 'repentance', 'trust'].contains(id) ||
          paths.containsKey(id)) {
        throw const FormatException('Invalid Sakinah path');
      }
      for (final key in ['name', 'tagline', 'closing_dua', 'closing_source']) {
        if (row[key] is! String || (row[key] as String).trim().isEmpty) {
          throw const FormatException('Invalid Sakinah content');
        }
      }
      final verses = List<String>.from(row['verses'] as List);
      final words = List<String>.from(row['dhikr'] as List);
      if (verses.isEmpty ||
          verses.any((v) => !quran.byKey.containsKey(v)) ||
          (id == 'peace' && words.isNotEmpty)) {
        throw const FormatException('Invalid Sakinah references');
      }
      paths[id] = Map.unmodifiable(row);
    }
    if (paths.length != 5) throw const FormatException('Missing Sakinah path');
    final daily = List<Map<String, dynamic>>.from(data['daily'] as List);
    for (final row in daily) {
      if (row['date'] is! String ||
          DateTime.tryParse(row['date'] as String) == null ||
          !quran.byKey.containsKey(row['verse_key']) ||
          row['published'] is! bool) {
        throw const FormatException('Invalid daily content');
      }
    }
    final audio = List<Map<String, dynamic>>.from(data['audio'] as List);
    for (final row in audio) {
      final uri = Uri.tryParse(row['url'] as String);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          row['published'] is! bool) {
        throw const FormatException('Invalid managed audio');
      }
      if (row['type'] == 'recitation') {
        final surahs = List<int>.from(row['surahs'] as List);
        if (surahs.isEmpty ||
            surahs.any((n) => n < 1 || n > 114) ||
            !uri.path.endsWith('/')) {
          throw const FormatException('Invalid recitation source');
        }
      }
      if (row['type'] == 'adhkar_recitation') {
        final groups = List<String>.from(row['groups'] as List? ?? []);
        if (groups.isEmpty ||
            groups.length > 3 ||
            groups.toSet().length != groups.length ||
            groups.any((g) => !['morning', 'evening', 'sleep'].contains(g))) {
          throw const FormatException('Invalid adhkar recording groups');
        }
      }
    }
    final smartSettings = (data['smart-reminders'] as List?)
        ?.whereType<Map>()
        .firstWhere((row) => row['id'] == 'smart', orElse: () => {});
    final snoozeMinutes = smartSettings?['floating_snooze_minutes'];
    return ManagedAppContent._(
      adhkar,
      Map.unmodifiable(paths),
      List.unmodifiable(daily),
      List.unmodifiable(audio),
      List.unmodifiable(_parseTafsirs(data['tafsirs'])),
      data.containsKey('quran-reciters')
          ? List.unmodifiable([
              for (final row in data['quran-reciters'] as List)
                if (row['published'] == true) row['id'] as String,
            ])
          : null,
      switch (_activePolicy(data['smart-reminders'])) {
        final row? => List.unmodifiable(
          List<String>.from(row['item_ids'] as List),
        ),
        null => null,
      },
      snoozeMinutes is int && snoozeMinutes >= 1 && snoozeMinutes <= 60
          ? snoozeMinutes
          : null,
      CalendarPolicy.parse(_activePolicy(data['calendar-policy'])),
      (data['adhkar'] as Map)['editorial_visibility'] == true,
      HomeArticle.parse(data['articles']),
    );
  }

  static Map? _activePolicy(Object? raw) => (raw as List?)
      ?.whereType<Map>()
      .where((row) => row['published'] == true)
      .firstOrNull;

  static List<Map<String, dynamic>> _parseTafsirs(Object? raw) {
    final rows = List<Map<String, dynamic>>.from(raw as List? ?? []);
    if (rows.isNotEmpty &&
        (!rows.any((row) => row['id'] == '91' && row['published'] == true) ||
            rows.any(
              (row) =>
                  !['-1', '16', '91', '15', '14', '90'].contains(row['id']) ||
                  row['title'] is! String ||
                  row['published'] is! bool,
            ))) {
      throw const FormatException('Invalid tafsir catalogue');
    }
    return rows;
  }

  static String verify(Map<String, dynamic> envelope) {
    final payload = envelope['payload'] as String;
    final bytes = utf8.encode(payload);
    if (envelope['schema'] != 1 ||
        envelope['bytes'] != bytes.length ||
        sha256.convert(bytes).toString() != envelope['sha256']) {
      throw const FormatException('Managed snapshot checksum mismatch');
    }
    return payload;
  }
}

class CalendarPolicy {
  const CalendarPolicy({this.hijri, this.prayers = const {}});
  final int? hijri;
  final Map<String, int> prayers;

  factory CalendarPolicy.parse(Map? row) {
    if (row == null) return const CalendarPolicy();
    int value(String key, int max) {
      final offset = row[key];
      if (offset is! int || offset.abs() > max) {
        throw const FormatException('Invalid calendar correction');
      }
      return offset;
    }

    return CalendarPolicy(
      hijri: row['hijri_enabled'] == true ? value('hijri', 3) : null,
      prayers: Map.unmodifiable({
        for (final key in [
          'fajr',
          'sunrise',
          'dhuhr',
          'asr',
          'maghrib',
          'isha',
        ])
          key: value(key, 30),
      }),
    );
  }
}
