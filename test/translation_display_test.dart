import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/core/localization/content_presentation.dart';
import 'package:haq_app/core/localization/religious_translation_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'source names and footnotes independently follow admin settings offline',
    (tester) async {
      SharedPreferences.setMockInitialValues({'app.language.v1': 'en'});
      final prefs = await SharedPreferences.getInstance();
      final localization = AppLocalization(prefs);
      addTearDown(localization.dispose);
      const content = PresentedSourceContent(
        locale: 'en',
        kind: 'quran',
        source: {'title': 'Reviewed translator'},
        records: [
          {
            'title': '1:1',
            'text': 'Reviewed meaning',
            'footnotes': 'Reviewed note',
          },
        ],
      );
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    PresentedSourceText(content),
                    PresentedSourceFooter(content),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Reviewed translator'), findsNothing);
      expect(find.byType(ExpansionTile), findsNothing);
      await localization.applyPublicSettings({
        'revision': 1,
        'show_translation_source_names': true,
      });
      await tester.pumpAndSettle();
      expect(find.text('Reviewed translator'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
      await localization.applyPublicSettings({
        'revision': 2,
        'show_translation_footnotes': true,
      });
      await tester.pumpAndSettle();
      expect(find.text('Reviewed translator'), findsNothing);
      expect(find.byType(ExpansionTile), findsOneWidget);
      await tester.tap(find.byType(ExpansionTile));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is SelectableText &&
              (w.textSpan?.toPlainText().contains('Reviewed note') ?? false),
        ),
        findsOneWidget,
      );
      await localization.applyPublicSettings({
        'revision': 1,
        'show_translation_source_names': true,
      });
      final restored = AppLocalization(prefs);
      expect(restored.showSourceNames, false);
      expect(restored.showTranslationFootnotes, true);
      restored.dispose();
      await localization.applyPublicSettings({'revision': 3});
      await tester.pumpAndSettle();
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.byType(PresentedSourceText), findsOneWidget);
      expect(content.records.single['footnotes'], 'Reviewed note');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('dragging over full English tafsir scrolls its containing page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app.language.v1': 'en'});
    final localization = AppLocalization(await SharedPreferences.getInstance());
    final scroll = ScrollController();
    addTearDown(localization.dispose);
    addTearDown(scroll.dispose);
    await tester.runAsync(
      () => ReligiousTranslationLibrary.shared.load('en', 'tafsir'),
    );
    await tester.pumpWidget(
      LocalizationScope(
        controller: localization,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: const BundledTafsirBody(verseKey: '2:2'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PresentedSourceText), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BundledTafsirBody),
        matching: find.byType(Scrollable),
      ),
      findsNothing,
    );
    expect(scroll.position.maxScrollExtent, greaterThan(200));
    await tester.dragFrom(const Offset(300, 300), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(100));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
