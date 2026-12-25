import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../quran/data/haq_api.dart';
import '../../admin/data/managed_audio.dart';

part 'adhan_catalog.dart';
part 'nusuk_adhan_catalog.dart';

enum PrayerAlertMode {
  chime('نغمة التنبيه'),
  adhan('صوت الأذان'),
  vibration('اهتزاز فقط'),
  silent('صامت');

  const PrayerAlertMode(this.label);
  final String label;
}

const defaultAdhanVoiceId = 'nusuk-7';

class PrayerAlert {
  const PrayerAlert({
    this.mode = PrayerAlertMode.adhan,
    this.voice = defaultAdhanVoiceId,
    this.full = true,
  });
  final PrayerAlertMode mode;
  final String voice;
  final bool full;
  PrayerAlert copyWith({PrayerAlertMode? mode, String? voice, bool? full}) =>
      PrayerAlert(
        mode: mode ?? this.mode,
        voice: voice ?? this.voice,
        full: full ?? this.full,
      );
  Map<String, Object> toJson() => {
    'mode': mode.name,
    'voice': voice,
    'full': full,
  };
  factory PrayerAlert.fromJson(Map data) {
    if (data.keys.any((k) => !{'mode', 'voice', 'full'}.contains(k)) ||
        data['mode'] is! String ||
        data['voice'] is! String ||
        data['full'] is! bool ||
        adhanVoiceById(data['voice'] as String) == null) {
      throw const FormatException('Invalid prayer alert');
    }
    return PrayerAlert(
      mode: PrayerAlertMode.values.byName(data['mode'] as String),
      voice: data['voice'] as String,
      full: data['full'] as bool,
    );
  }
}

class AdhanVoice {
  const AdhanVoice(
    this.id,
    this.name,
    this.file, {
    this.source = 'AlAdhan / Islamic Network',
    this.sourceUrl = 'https://aladhan.com/download-adhans',
    this.backend = false,
    this.englishName,
    this.bytes,
    this.sha256,
    this.shortBytes,
    this.shortSha256,
    this.asset,
    this.shortAsset,
  });
  final String id, name, file, source, sourceUrl;
  final bool backend;
  final String? englishName, sha256, shortSha256, asset, shortAsset;
  final int? bytes, shortBytes;
  bool get bundled => asset != null && shortAsset != null;
  bool get custom => isCustomAdhanId(id);
  bool get hasShort => shortBytes != null && shortSha256 != null;
  int get downloadBytes => (bytes ?? 0) + (shortBytes ?? 0);
  Uri _backendUri(String kind) => Uri.parse(
    '${haqApiBase.replaceAll(RegExp(r'/+$'), '')}/v1/religious/adhans/$id/$kind',
  );
  Uri get uri => custom
      ? Uri(scheme: 'haq-adhan', path: id)
      : backend
      ? _backendUri('full')
      : file.startsWith('https://')
      ? Uri.parse(file)
      : Uri.https('cdn.aladhan.com', '/audio/adhans/$file');
  Uri? get shortUri => hasShort ? _backendUri('takbeer') : null;

  bool sameRecording(AdhanVoice other) =>
      uri == other.uri &&
      shortUri == other.shortUri &&
      bytes == other.bytes &&
      sha256 == other.sha256 &&
      shortBytes == other.shortBytes &&
      shortSha256 == other.shortSha256 &&
      asset == other.asset &&
      shortAsset == other.shortAsset;
}

// Public download catalogue, publisher attribution retained. Never relabel a
// recording as one of the reference app's muezzins without a matching source.
const legacyAdhanVoices = [
  AdhanVoice('alafasy', 'مشاري راشد العفاسي', 'a9.mp3'),
  AdhanVoice('nafees', 'أحمد النفيس', 'a1.mp3'),
  AdhanVoice('mustafa', 'حافظ مصطفى أوزجان', 'a2.mp3'),
  AdhanVoice('zahrani', 'منصور الزهراني', 'a11-mansour-al-zahrani.mp3'),
  ..._additionalAdhanVoices,
];

// Keep historical recording identities readable after replacing the selectable
// catalogue. A new recording must never reuse an older recording's identifier.
List<AdhanVoice> get adhanVoices => [
  ...CustomAdhanRegistry.voices,
  ...nusukAdhanVoices,
  for (final row in ManagedAudioRegistry.entries)
    if (row['type'] == 'adhan' && row['published'] == true)
      AdhanVoice(
        'managed-${row['id']}',
        row['title'] as String,
        row['url'] as String,
        source: row['source'] as String,
        sourceUrl: row['source_url'] as String,
      ),
];

Iterable<AdhanVoice> get allAdhanVoices sync* {
  final seen = <String>{};
  for (final voice in [
    ...adhanVoices,
    ...legacyAdhanVoices,
    for (final row in ManagedAudioRegistry.entries)
      if (row['type'] == 'adhan')
        AdhanVoice(
          'managed-${row['id']}',
          row['title'] as String,
          row['url'] as String,
          source: row['source'] as String,
          sourceUrl: row['source_url'] as String,
        ),
  ]) {
    if (seen.add(voice.id)) yield voice;
  }
}

AdhanVoice? adhanVoiceById(String id) =>
    allAdhanVoices.where((voice) => voice.id == id).firstOrNull ??
    (isCustomAdhanId(id) ? AdhanVoice(id, 'تسجيل مخصص', '') : null);

bool isCustomAdhanId(String id) =>
    RegExp(r'^custom-[0-9a-f]{32}$').hasMatch(id);

class CustomAdhanRegistry {
  static const preferencesKey = 'prayer.customAdhanVoices.v1';
  static List<AdhanVoice> voices = [];
  static String? _scope;

  static List<AdhanVoice> _read(SharedPreferences preferences, String key) {
    final restored = <AdhanVoice>[];
    try {
      final rows = jsonDecode(preferences.getString(key) ?? '[]') as List;
      for (final row in rows.whereType<Map>()) {
        final id = row['id'],
            name = row['name'],
            hash = row['sha256'],
            size = row['bytes'];
        if (id is! String ||
            !isCustomAdhanId(id) ||
            name is! String ||
            name.trim().isEmpty ||
            name.length > 80 ||
            hash is! String ||
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
            size is! int ||
            size < 1000 ||
            size > 20 * 1024 * 1024 ||
            restored.any((voice) => voice.id == id)) {
          continue;
        }
        restored.add(AdhanVoice(id, name, '', bytes: size, sha256: hash));
      }
    } catch (_) {}
    return restored;
  }

  static List<AdhanVoice> forScope(
    SharedPreferences preferences,
    String scope,
  ) => _read(preferences, '$preferencesKey.$scope');

  static void restore(SharedPreferences preferences, {String? scope}) {
    _scope = scope;
    final legacy = _read(preferences, preferencesKey);
    voices = [
      ...{
        for (final voice in legacy) voice.id: voice,
        if (scope != null)
          for (final voice in forScope(preferences, scope)) voice.id: voice,
      }.values,
    ];
  }

  static Future<void> add(
    SharedPreferences preferences,
    AdhanVoice voice, {
    String? scope,
  }) async {
    final key = scope == null ? preferencesKey : '$preferencesKey.$scope';
    final next = [
      ..._read(preferences, key).where((v) => v.id != voice.id),
      voice,
    ];
    final saved = await preferences.setString(
      key,
      jsonEncode([
        for (final item in next)
          {
            'id': item.id,
            'name': item.name,
            'bytes': item.bytes,
            'sha256': item.sha256,
          },
      ]),
    );
    if (!saved) throw StateError('Unable to save recording');
    if (_scope == scope) restore(preferences, scope: scope);
  }
}
