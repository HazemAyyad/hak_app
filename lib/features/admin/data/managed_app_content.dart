import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../adhkar/data/adhkar_repository.dart';
import '../../quran/data/quran_repository.dart';
import 'managed_audio.dart';

/// Validated public snapshot. Drafts and service settings never enter this model.
class ManagedAppContent {
  ManagedAppContent._(
    this.adhkar,
    this.sakinah,
    this.daily,
    this.audio,
    this.tafsirs,
  );
  final AdhkarRepository adhkar;
  final Map<String, Map<String, dynamic>> sakinah;
  final List<Map<String, dynamic>> daily, audio;
  final List<Map<String, dynamic>> tafsirs;
  void activateAudio() {
    ManagedAudioRegistry.entries = audio;
    ManagedReferenceRegistry.tafsirs = tafsirs;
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
    return ManagedAppContent._(
      adhkar,
      Map.unmodifiable(paths),
      List.unmodifiable(daily),
      List.unmodifiable(audio),
      List.unmodifiable(_parseTafsirs(data['tafsirs'])),
    );
  }

  static List<Map<String, dynamic>> _parseTafsirs(Object? raw) {
    final rows = List<Map<String, dynamic>>.from(raw as List? ?? []);
    if (rows.isNotEmpty &&
        (!rows.any((row) => row['id'] == '91' && row['published'] == true) ||
            rows.any(
              (row) =>
                  !['91', '15', '14', '90'].contains(row['id']) ||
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
