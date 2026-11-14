import 'dart:convert';
import 'package:flutter/services.dart';

/// Full chapter readings, independent of a short reminder cue.
class DhikrRecitationCatalog {
  static Future<List<Map<String, dynamic>>> load() async {
    final rows =
        jsonDecode(
              await rootBundle.loadString(
                'assets/prayer/reminders/dhikr-readers.json',
              ),
            )
            as List;
    return List.unmodifiable(
      rows.map((row) => Map<String, dynamic>.from(row as Map)),
    );
  }

  static bool supports(Map<String, dynamic> row, String kind) =>
      row['type'] == 'adhkar_recitation' &&
      row['published'] == true &&
      (row['groups'] as List? ?? []).contains(kind);
}
