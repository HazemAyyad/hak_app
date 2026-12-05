import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/progress/data/khatma_reader_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'khatma display settings persist independently for each account',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const custom = KhatmaReaderPreferences(
        font: 'scheherazade',
        fontSize: 60,
        tajweed: true,
        pageSeparators: true,
        surahNames: true,
        mushafPages: true,
      );
      await custom.save(prefs, 'account:17');
      final reopened = KhatmaReaderPreferences.load(prefs, 'account:17');
      expect(reopened.toJson(), custom.toJson());
      expect(reopened.fontFamily, 'ScheherazadeNew');
      expect(
        KhatmaReaderPreferences.load(prefs, 'guest').toJson(),
        const KhatmaReaderPreferences().toJson(),
      );
      expect(prefs.getString('quran.state.v1'), isNull);
    },
  );

  test(
    'invalid and corrupt saved display settings safely use supported values',
    () async {
      SharedPreferences.setMockInitialValues({
        KhatmaReaderPreferences.storageKey('broken'): '{incomplete',
      });
      final prefs = await SharedPreferences.getInstance();
      expect(KhatmaReaderPreferences.load(prefs, 'broken').font, 'uthmani');
      final lower = KhatmaReaderPreferences.fromJson({
        'font': 'unknown',
        'fontSize': -300,
        'tajweed': 'true',
      });
      expect(lower.fontFamily, 'UthmanicHafs');
      expect(lower.fontSize, 12);
      expect(lower.tajweed, isFalse);
      expect(lower.copyWith(fontSize: 900).fontSize, 60);
      expect(
        KhatmaReaderPreferences.fromJson({'fontSize': double.nan}).fontSize,
        20,
      );
    },
  );
}
