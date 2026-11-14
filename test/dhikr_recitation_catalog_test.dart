import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/settings/data/dhikr_recitation_catalog.dart';

void main() {
  test(
    'each group has three attributed full-reading sources with pinned downloads',
    () {
      final rows =
          (jsonDecode(
                    File(
                      'assets/prayer/reminders/dhikr-readers.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList();
      expect(rows, hasLength(7));
      for (final kind in ['morning', 'evening', 'sleep']) {
        final choices = rows.where(
          (row) => DhikrRecitationCatalog.supports(row, kind),
        );
        expect(choices.map((r) => r['reciter']).toSet(), hasLength(3));
        for (final row in choices) {
          expect(row['bytes'] as int, greaterThan(1000000));
          expect(row['sha256'], matches(RegExp(r'^[0-9a-f]{64}$')));
          expect(Uri.parse(row['url'] as String).host, 'd1.islamhouse.com');
          expect(Uri.parse(row['source_url'] as String).host, 'islamhouse.com');
        }
      }
      expect(
        DhikrRecitationCatalog.supports({
          'type': 'dhikr',
          'published': true,
          'groups': ['morning'],
        }, 'morning'),
        false,
      );
    },
  );
}
