import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/adhkar/data/adhkar_repository.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';

void main() {
  final raw =
      jsonDecode(File('assets/religious/adhkar.json').readAsStringSync())
          as Map<String, dynamic>;
  final quran = QuranRepository.fromJson(
    jsonDecode(File('assets/quran/quran.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final repository = AdhkarRepository.fromJson(raw, quran);
  Map<String, dynamic> legacyData() {
    final data = jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
    data['version'] = '2026-11-12.1';
    (data['items'] as List).removeWhere(
      (row) => (row['id'] as String).startsWith('azkari-'),
    );
    for (final group in data['groups'] as List) {
      final excluded = group['id'] == 'daily:morning'
          ? {97}
          : group['id'] == 'daily:evening'
          ? {93, 94, 95}
          : null;
      if (excluded != null) {
        group['item_ids'] = [
          for (var n = 75; n <= 98; n++)
            if (!excluded.contains(n))
              'hisn-api-${n.toString().padLeft(3, '0')}',
        ];
      }
    }
    return data;
  }

  test(
    'all 59 reference cards retain source order, counts, prefixes and notes',
    () {
      final bytes = File(
        'tool/religious_sources/azkari-morning-evening.json',
      ).readAsBytesSync();
      expect(
        sha256.convert(bytes).toString(),
        raw['daily_reference']['snapshot_sha256'],
      );
      final snapshot = jsonDecode(utf8.decode(bytes)) as Map;
      for (final (category, groupId, count) in [
        (0, 'daily:morning', 29),
        (1, 'daily:evening', 30),
      ]) {
        final rows = (snapshot['rows'] as List)
            .where((row) => row['zikirlr_title_fk'] == category)
            .toList();
        final group = repository.groups.firstWhere((g) => g.id == groupId);
        expect(group.itemIds, hasLength(count));
        for (var n = 0; n < rows.length; n++) {
          final row = rows[n] as Map;
          final id = 'azkari-${(row['_id'] as int).toString().padLeft(3, '0')}';
          expect(group.itemIds[n], id);
          final item = repository.items[id]!;
          expect(item.target, row['count'], reason: id);
          expect(item.preface, row['prfx'] ?? '', reason: id);
          expect(item.benefit, row['note'] ?? '', reason: id);
          if (!item.hasScripture) expect(item.text, row['txt'], reason: id);
          expect(item.text, isNot(contains('وإذا أمسى قال')));
        }
      }
      expect(repository.items['azkari-034']!.text, startsWith('أَمْسَيْـنا'));
      expect(repository.items['azkari-041']!.text, contains('الْمَصِيرُ'));
      expect(repository.items['azkari-037']!.text, contains('أَمسيتُ'));
    },
  );

  test(
    'the five Quran cards per evening use only their explicit canonical verses',
    () {
      final keys = <String, List<String>>{
        'azkari-029': ['2:255'],
        'azkari-030': ['2:285', '2:286'],
        for (var s = 112; s <= 114; s++)
          'azkari-${(s - 81).toString().padLeft(3, '0')}': [
            for (var a = 1; a <= {112: 4, 113: 5, 114: 6}[s]!; a++) '$s:$a',
          ],
      };
      for (final entry in keys.entries) {
        expect(
          repository.items[entry.key]!.text,
          '﴿${entry.value.map((key) => quran.byKey[key]!.text).join(' ')}﴾',
        );
      }
      expect(repository.items['azkari-001']!.audioUrl, isNull);
      expect(repository.items['azkari-034']!.audioUrl, isNull);
    },
  );

  test(
    'older untouched managed defaults upgrade while edited text and ordering survive',
    () {
      final data = legacyData();
      final upgraded = AdhkarRepository.fromJson(
        data,
        quran,
      ).withBundledBenefits(repository);
      expect(upgraded.groups.first.itemIds, repository.groups.first.itemIds);
      expect(upgraded.groups[1].itemIds, repository.groups[1].itemIds);
      expect(
        upgraded.items['azkari-058']!.text,
        repository.items['azkari-058']!.text,
      );
      // Retain every old entry for saved and custom groups and translation hashes.
      expect(
        upgraded.items['hisn-api-076']!.text,
        repository.items['hisn-api-076']!.text,
      );
      (data['items'] as List).firstWhere(
        (row) => row['id'] == 'hisn-api-077',
      )['text'] = 'نص عدله المسؤول';
      final edited = AdhkarRepository.fromJson(
        data,
        quran,
      ).withBundledBenefits(repository);
      expect(edited.groups.first.itemIds.first, 'hisn-api-075');
      expect(edited.items['hisn-api-077']!.text, 'نص عدله المسؤول');
      final reordered = legacyData();
      final morning = (reordered['groups'] as List).first as Map;
      morning['item_ids'] = (morning['item_ids'] as List).reversed.toList();
      final result = AdhkarRepository.fromJson(
        reordered,
        quran,
      ).withBundledBenefits(repository);
      expect(result.groups.first.itemIds, morning['item_ids']);
      expect(result.groups[1].itemIds, repository.groups[1].itemIds);
    },
  );
}
