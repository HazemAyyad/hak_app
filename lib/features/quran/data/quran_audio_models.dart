import 'dart:convert';
import 'package:flutter/services.dart';
import 'quran_repository.dart';
import '../../admin/data/managed_audio.dart';

String? reciterPortrait(String name) {
  const root = 'https://static.qurancdn.com/images/reciters';
  if (name.contains('مشاري')) {
    return '$root/6/mishary-rashid-alafasy-profile.jpeg?v=1';
  }
  if (name.contains('السديس')) {
    return '$root/2/abdul-rahman-al-sudais-profile.jpeg?v=1';
  }
  if (name.contains('عبد الباسط')) {
    return '$root/1/abdelbasset-profile.jpeg?v=1';
  }
  if (name.contains('سعد الغامدي')) {
    return '$root/16/saad-al-ghamdi-profile.png?v=1';
  }
  return null;
}

class QuranRecitation {
  QuranRecitation({
    required this.id,
    required this.name,
    required this.style,
    required this.server,
    required this.chapters,
    this.quality,
    this.updated = '',
    this.surahClips = const {},
    this.verseFileClips = const {},
    this.clipServer,
    this.chapterDigits = 3,
    this.chapterFileVersion,
    this.chapterFiles = const {},
  });
  final String id, name, style, server, updated;
  final String? quality;
  final Set<int> chapters;
  final Map<int, List<List<int>>> surahClips;
  final Map<String, List<int>> verseFileClips;
  final String? clipServer;
  final int chapterDigits;
  final int? chapterFileVersion;
  final Map<int, String> chapterFiles;
  bool get verseAudio => id.startsWith('everyayah:');
  QuranAudioTrack track(QuranRepository repo, int surah, {int? ayah}) {
    if (!chapters.contains(surah)) throw ArgumentError('Unavailable chapter');
    if (verseAudio &&
        (ayah == null || ayah < 1 || ayah > repo.surah(surah).ayahCount)) {
      throw ArgumentError('Invalid verse');
    }
    final clips = surahClips[surah];
    final verseFileClip = verseFileClips['$surah:$ayah'];
    final clip = verseFileClip ?? (clips == null ? null : clips[ayah! - 1]);
    final usesVerseFile = verseAudio && (clip == null || verseFileClip != null);
    final chapterNumber = surah.toString().padLeft(chapterDigits, '0');
    final suffix = chapterFileVersion == null ? '' : '-$chapterFileVersion';
    final filename = usesVerseFile
        ? '${surah.toString().padLeft(3, '0')}${ayah!.toString().padLeft(3, '0')}.mp3'
        : chapterFiles[surah] ?? '$chapterNumber$suffix.mp3';
    return QuranAudioTrack(
      id: '$id:$surah${verseAudio ? ':$ayah' : ''}',
      recitation: id,
      reciter: name,
      title:
          'سورة ${repo.surah(surah).name}${verseAudio ? ' • الآية $ayah' : ''}',
      surah: surah,
      ayah: verseAudio ? ayah : null,
      url: Uri.parse(
        usesVerseFile || clip == null ? server : clipServer!,
      ).resolve(filename).toString(),
      clipStartMs: clip?[0],
      clipEndMs: clip?[1],
      usesVerseFile: verseFileClip != null,
      version: updated.isEmpty ? 'catalog-2026-10-13' : updated,
      quality: quality ?? style,
    );
  }
}

class QuranAudioTrack {
  QuranAudioTrack({
    required this.id,
    required this.recitation,
    required this.reciter,
    required this.title,
    required this.surah,
    required this.url,
    required this.version,
    required this.quality,
    this.ayah,
    this.clipStartMs,
    this.clipEndMs,
    this.usesVerseFile = false,
  });
  final String id, recitation, reciter, title, url, version, quality;
  final int surah;
  final int? ayah;
  final int? clipStartMs, clipEndMs;
  final bool usesVerseFile;
  bool get isClipped => clipStartMs != null && clipEndMs != null;
  // All verses in a segmented recording share one physical surah download.
  String get downloadId =>
      isClipped && !usesVerseFile ? '$recitation:$surah:source' : id;
  QuranAudioTrack get downloadTrack => !isClipped || usesVerseFile
      ? this
      : QuranAudioTrack.fromJson({
          ...toJson(),
          'id': downloadId,
          'title': title.split(' • الآية').first,
          'ayah': null,
          'clipStartMs': null,
          'clipEndMs': null,
        });
  bool get isCatalogRecitation =>
      recitation.startsWith('mp3quran:') ||
      recitation.startsWith('everyayah:') ||
      recitation.startsWith('way2quran:') ||
      recitation.startsWith('quranicaudio:') ||
      recitation.startsWith('ayah:');

  String get storageKey =>
      '${downloadId}_$version'.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  Map<String, dynamic> toJson() => {
    'id': id,
    'recitation': recitation,
    'reciter': reciter,
    'title': title,
    'surah': surah,
    'ayah': ayah,
    'url': url,
    'version': version,
    'quality': quality,
    'clipStartMs': clipStartMs,
    'clipEndMs': clipEndMs,
    if (usesVerseFile) 'usesVerseFile': true,
  };
  factory QuranAudioTrack.fromJson(Map<String, dynamic> data) =>
      QuranAudioTrack(
        id: data['id'] as String,
        recitation: data['recitation'] as String,
        reciter: data['reciter'] as String,
        title: data['title'] as String,
        surah: data['surah'] as int,
        ayah: data['ayah'] as int?,
        url: data['url'] as String,
        version: data['version'] as String,
        quality: data['quality'] as String,
        clipStartMs: data['clipStartMs'] as int?,
        clipEndMs: data['clipEndMs'] as int?,
        usesVerseFile: data['usesVerseFile'] == true,
      );
}

class QuranAudioCatalog {
  QuranAudioCatalog(this._recitations);
  final List<QuranRecitation> _recitations;
  static const approvedChapterIds = [
    'mp3quran:118',
    'mp3quran:253',
    'mp3quran:30',
    'mp3quran:112',
    'mp3quran:102',
    'mp3quran:107',
    'mp3quran:62',
    'mp3quran:92',
    'mp3quran:53',
    'ayah:abdulhakam',
    'ayah:abdulsamad-murattal',
    'ayah:abdulsamad',
    'ayah:afasy',
    'ayah:akhdar',
    'ayah:alzain',
    'ayah:ayyub',
    'ayah:banna',
    'ayah:basfar',
    'ayah:dosari',
    'ayah:dukhain',
    'ayah:ghailan',
    'ayah:ghamdi',
    'ayah:hudhaifi',
    'ayah:husary-mujawwad',
    'ayah:husary-qasr',
    'ayah:husary',
    'ayah:jaber',
    'ayah:juhaim',
    'ayah:juhany',
    'ayah:luhaidan',
    'ayah:minshawi',
    'ayah:muaiqly-haramain',
    'ayah:muaiqly',
    'ayah:muhanna',
    'ayah:naeem',
    'ayah:nufais',
    'ayah:qatami',
    'ayah:salama-hadr',
    'ayah:salmi',
    'ayah:shahin',
    'ayah:shatri',
    'ayah:shuraim',
    'ayah:sudais',
    'ayah:sufi',
    'ayah:tunaiji',
    'ayah:zahrani',
    'quranicaudio:1',
    'quranicaudio:2',
    'quranicaudio:3',
    'quranicaudio:4',
    'quranicaudio:5',
    'quranicaudio:6',
    'quranicaudio:7',
    'quranicaudio:9',
    'quranicaudio:10',
    'quranicaudio:12',
    'quranicaudio:13',
    'quranicaudio:19',
    'quranicaudio:158',
    'quranicaudio:159',
    'quranicaudio:160',
    'quranicaudio:161',
    'quranicaudio:168',
    'quranicaudio:173',
    'quranicaudio:174',
    'quranicaudio:175',
    'quranicaudio:176',
  ];
  static const approvedVerseIds = [
    'everyayah:husary',
    'everyayah:ghamdi',
    'everyayah:minshawi',
    'everyayah:maher',
    'everyayah:juhany',
    'everyayah:yasser-dosari',
    'everyayah:abdulbasit',
    'everyayah:luhaydan',
    'everyayah:abdulbasit-mujawwad',
    'everyayah:basfar',
    'everyayah:rifai',
    'everyayah:husary-mujawwad',
    'everyayah:hudhaifi',
    'everyayah:shuraim',
    'everyayah:tunaiji',
    'everyayah:banna',
    'everyayah:husary-muallim',
    'everyayah:ajamy',
    'everyayah:ali-jaber',
    'everyayah:alafasy',
    'everyayah:sudais',
  ];
  // Keep the complete catalog for existing downloads; expose only the approved
  // identities for new selections.
  List<QuranRecitation> get approvedRecitations {
    final byId = {for (final entry in _recitations) entry.id: entry};
    final requested = ManagedAudioRegistry.quranReaderOrder;
    final visible = [
      for (final id
          in requested ?? [...approvedChapterIds, ...approvedVerseIds])
        if (byId[id] case final entry?) entry,
      ..._managedRecitations(selectableOnly: true),
    ];
    // A policy may refer to a newer app's bundled audio sources. An older
    // client still needs a playable choice of each kind.
    return [
      ...visible,
      if (requested != null)
        for (final verse in [false, true])
          if (!visible.any((entry) => entry.verseAudio == verse))
            for (final id
                in verse
                    ? approvedVerseIds.take(1)
                    : approvedChapterIds.take(1))
              if (byId[id] case final entry?) entry,
    ];
  }

  List<QuranRecitation> get recitations => [
    ..._recitations,
    ..._managedRecitations(),
  ];

  Iterable<QuranRecitation> _managedRecitations({
    bool selectableOnly = false,
  }) sync* {
    for (final row in ManagedAudioRegistry.entries)
      if (row['type'] == 'recitation' &&
          row['published'] == true &&
          (!selectableOnly || row['quran_selectable'] == true)) {
        yield QuranRecitation(
          id: 'managed:${row['id']}',
          name: row['title'] as String,
          style: row['source'] as String,
          server: row['url'] as String,
          chapters: Set<int>.from(row['surahs'] as List),
          updated: row['url'] as String,
        );
      }
  }

  static Future<QuranAudioCatalog> load() async => QuranAudioCatalog.fromJson(
    jsonDecode(await rootBundle.loadString('assets/quran/audio_catalog.json'))
        as Map<String, dynamic>,
  );
  factory QuranAudioCatalog.fromJson(Map<String, dynamic> data) {
    final entries = <QuranRecitation>[];
    for (final reciter in data['reciters'] as List) {
      for (final moshaf in reciter['moshaf'] as List) {
        if (moshaf['rewaya_id'] != 1) continue;
        final server = Uri.parse(moshaf['server'] as String);
        if (server.scheme != 'https') continue;
        final provider = switch (server.host) {
          'media.way2quran.com'
              when RegExp(
                r'^/[a-z0-9-]+/hafs-an-asim/$',
              ).hasMatch(server.path) =>
            'way2quran',
          'audio.ayah.app'
              when RegExp(r'^/[a-z0-9-]+/$').hasMatch(server.path) &&
                  server.path == '/${moshaf['id']}/' &&
                  moshaf['file_version'] is int =>
            'ayah',
          'download.quranicaudio.com'
              when RegExp(
                r'^/(?:qdc|quran)/(?:[A-Za-z0-9_-]+/)+$',
              ).hasMatch(server.path) =>
            'quranicaudio',
          final host
              when host == 'mp3quran.net' || host.endsWith('.mp3quran.net') =>
            'mp3quran',
          _ => null,
        };
        if (provider == null) continue;
        entries.add(
          QuranRecitation(
            id: '$provider:${moshaf['id']}',
            name: reciter['name'] as String,
            style: moshaf['name'] as String,
            server: server.toString(),
            chapterDigits: moshaf['chapter_digits'] == 1 ? 1 : 3,
            chapterFileVersion: provider == 'ayah'
                ? moshaf['file_version'] as int
                : null,
            chapterFiles: {
              for (final MapEntry(key: String chapter, value: String file)
                  in (moshaf['chapter_files'] as Map? ?? {}).entries)
                if (RegExp(r'^[0-9]{1,3}(?:-[0-9]+)?.mp3$').hasMatch(file))
                  int.parse(chapter): file,
            },
            updated: reciter['date'] as String? ?? '',
            chapters: (moshaf['surah_list'] as String)
                .split(',')
                .map(int.parse)
                .where((id) => id >= 1 && id <= 114)
                .toSet(),
          ),
        );
      }
    }
    for (final entry in data['everyAyah'] as List) {
      final folder = entry['folder'] as String?;
      final clips = <int, List<List<int>>>{};
      for (final row in (entry['surahClips'] as Map? ?? {}).entries) {
        final surah = int.parse(row.key as String);
        final verses = (row.value as List)
            .map((range) => List<int>.from(range as List))
            .toList();
        var previousEnd = 0;
        for (final range in verses) {
          if (surah < 1 ||
              surah > 114 ||
              range.length != 2 ||
              range[0] < previousEnd ||
              range[1] <= range[0]) {
            throw const FormatException('Invalid verse boundaries');
          }
          previousEnd = range[1];
        }
        clips[surah] = verses;
      }
      final clipServer = entry['clipServer'] as String?;
      final clipFileVersion = entry['file_version'] as int?;
      if (clipServer != null) {
        final uri = Uri.parse(clipServer);
        final isAyahSource =
            uri.host == 'audio.ayah.app' &&
            uri.path == '/${entry['id']}/' &&
            clipFileVersion != null &&
            clipFileVersion > 0;
        if (uri.scheme != 'https' ||
            (!isAyahSource &&
                !const [
                  'cdn.mp3quran.net',
                  'download.quranicaudio.com',
                ].contains(uri.host)) ||
            !uri.path.endsWith('/')) {
          throw const FormatException('Unsafe segmented audio source');
        }
      }
      if (clips.isNotEmpty && clipServer == null) {
        throw const FormatException('Missing segmented audio source');
      }
      if (folder == null
          ? clips.length != 114
          : !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(folder)) {
        throw const FormatException('Unsafe recitation folder');
      }
      final verseFileClips = <String, List<int>>{};
      for (final clip
          in (entry['verseFileClips'] as Map<String, dynamic>? ?? {}).entries) {
        final match = RegExp(
          r'^([1-9][0-9]*):([1-9][0-9]*)$',
        ).firstMatch(clip.key);
        final range = List<int>.from(clip.value as List);
        if (folder == null ||
            match == null ||
            int.parse(match[1]!) > 114 ||
            int.parse(match[2]!) > 286 ||
            range.length != 2 ||
            range.first < 0 ||
            range.last <= range.first) {
          throw const FormatException('Invalid individual verse clip');
        }
        verseFileClips[clip.key] = range;
      }
      entries.add(
        QuranRecitation(
          id: 'everyayah:${entry['id']}',
          name: entry['name'] as String,
          style: entry['style'] as String? ?? 'حفص عن عاصم • ملفات الآيات',
          server: folder == null
              ? clipServer!
              : 'https://everyayah.com/data/$folder/',
          clipServer: clipServer,
          chapterFileVersion: clipFileVersion,
          surahClips: clips,
          verseFileClips: verseFileClips,
          updated: entry['updated'] as String? ?? '',
          quality: entry['quality'] as String,
          chapters: Set.of(List.generate(114, (i) => i + 1)),
        ),
      );
    }
    return QuranAudioCatalog(entries);
  }
}
