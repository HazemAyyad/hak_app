import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Khatma display choices are separate from the general Quran reader.
class KhatmaReaderPreferences {
  const KhatmaReaderPreferences({
    this.font = 'uthmani',
    this.fontSize = 20,
    this.tajweed = false,
    this.pageSeparators = false,
    this.surahNames = false,
    this.mushafPages = false,
  });

  final String font;
  final double fontSize;
  final bool tajweed, pageSeparators, surahNames, mushafPages;
  String get fontFamily =>
      font == 'scheherazade' ? 'ScheherazadeNew' : 'UthmanicHafs';

  factory KhatmaReaderPreferences.fromJson(Map<String, dynamic> data) =>
      KhatmaReaderPreferences(
        font: data['font'] == 'scheherazade' ? 'scheherazade' : 'uthmani',
        fontSize:
            data['fontSize'] is num &&
                (data['fontSize'] as num).toDouble().isFinite
            ? (data['fontSize'] as num).toDouble().clamp(12, 60)
            : 20,
        tajweed: data['tajweed'] == true,
        pageSeparators: data['pageSeparators'] == true,
        surahNames: data['surahNames'] == true,
        mushafPages: data['mushafPages'] == true,
      );

  static String storageKey(String scope) => 'khatma.reader.v1.$scope';
  static String helpSeenKey(String scope, String khatmaId) =>
      'khatma.reader.help-seen.v1.$scope.$khatmaId';
  static KhatmaReaderPreferences load(SharedPreferences? prefs, String scope) {
    try {
      final raw = prefs?.getString(storageKey(scope));
      if (raw != null) {
        return KhatmaReaderPreferences.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      }
    } catch (_) {
      // A damaged preference must not prevent opening the Quran text.
    }
    return const KhatmaReaderPreferences();
  }

  Map<String, dynamic> toJson() => {
    'font': font,
    'fontSize': fontSize,
    'tajweed': tajweed,
    'pageSeparators': pageSeparators,
    'surahNames': surahNames,
    'mushafPages': mushafPages,
  };
  Future<void> save(SharedPreferences? prefs, String scope) async {
    await prefs?.setString(storageKey(scope), jsonEncode(toJson()));
  }

  KhatmaReaderPreferences copyWith({
    String? font,
    double? fontSize,
    bool? tajweed,
    bool? pageSeparators,
    bool? surahNames,
    bool? mushafPages,
  }) => KhatmaReaderPreferences.fromJson({
    'font': font ?? this.font,
    'fontSize': fontSize ?? this.fontSize,
    'tajweed': tajweed ?? this.tajweed,
    'pageSeparators': pageSeparators ?? this.pageSeparators,
    'surahNames': surahNames ?? this.surahNames,
    'mushafPages': mushafPages ?? this.mushafPages,
  });
}
