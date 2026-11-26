import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_font_appearance.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf_reflow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranRepository repo;
  final pages = <int, MushafPageData>{};
  final marker = RegExp(r'^[٠-٩۰-۹0-9]+$');
  Finder token(MushafWord word) =>
      find.byKey(ValueKey('mushaf-reflow-word-${word.key}-${word.position}'));
  setUpAll(() async {
    repo = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync()),
    );
    for (final (family, file) in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
      ('UthmanicHafs', 'assets/fonts/UthmanicHafs.ttf'),
    ]) {
      await (FontLoader(family)..addFont(
            Future.value(ByteData.sublistView(File(file).readAsBytesSync())),
          ))
          .load();
    }
    final content = QuranContent();
    for (final number in [3, 568]) {
      pages[number] = await content.page(number, repo);
    }
    await content.pageFont(3, appearance: QuranPageFont.monochrome);
    await content.pageFont(3, appearance: QuranPageFont.dark);
  });

  Future<void> pump(
    WidgetTester tester,
    QuranMushafReflow child, {
    bool dark = false,
    GlobalKey? boundary,
  }) async {
    tester.view.physicalSize = const Size(932, 430);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: dark ? Brightness.dark : Brightness.light,
          extensions: [
            AppAccent(
              AppColor.violet,
              dark ? Brightness.dark : Brightness.light,
            ),
          ],
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: RepaintBoundary(key: boundary, child: child),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'reflow retains only page words and selects exact verses across a partial ayah boundary',
    (tester) async {
      final page = MushafPageData(3, pages[3]!.words.skip(2).toList());
      expect(page.words.first.position, greaterThan(1));
      String? selected, options;
      await pump(
        tester,
        QuranMushafReflow(
          data: page,
          repository: repo,
          fontFamily: 'AmiriQuran',
          fontSize: 36,
          paper: Colors.white,
          ink: Colors.black,
          useUnicode: true,
          onSelect: (v) => selected = v.key,
          onOptions: (v) => options = v.key,
        ),
      );
      for (final word in page.words) {
        expect(token(word), findsOneWidget);
        if (!marker.hasMatch(word.text.trim())) {
          final rich = tester.widget<RichText>(
            find.descendant(of: token(word), matching: find.byType(RichText)),
          );
          expect(rich.text.toPlainText(), word.text);
        }
      }
      expect(
        find.byKey(ValueKey('mushaf-reflow-word-${page.words.first.key}-1')),
        findsNothing,
      );
      final target = page.words.lastWhere(
        (w) => !marker.hasMatch(w.text.trim()),
      );
      await tester.ensureVisible(token(target));
      await tester.pumpAndSettle();
      await tester.tap(token(target));
      expect(selected, target.key);
      await tester.longPress(token(target));
      expect(options, target.key);
      final scroll = tester
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!;
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('reflow adds only the actual new surah heading mid-page', (
    tester,
  ) async {
    await pump(
      tester,
      QuranMushafReflow(
        data: pages[568]!,
        repository: repo,
        fontFamily: 'AmiriQuran',
        fontSize: 30,
        paper: Colors.white,
        ink: Colors.black,
        useUnicode: true,
        onSelect: (_) {},
        onOptions: (_) {},
      ),
    );
    expect(find.byKey(const ValueKey('mushaf-reflow-surah-69')), findsNothing);
    expect(
      find.byKey(const ValueKey('mushaf-reflow-surah-70')),
      findsOneWidget,
    );
    expect(find.text('بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final appearance in QuranPageFont.values) {
    testWidgets(
      'real $appearance glyphs retain order and center every marker between ayahs',
      (tester) async {
        final dark = appearance == QuranPageFont.dark;
        final page = pages[3]!;
        final boundary = GlobalKey();
        await pump(
          tester,
          QuranMushafReflow(
            data: page,
            repository: repo,
            fontFamily: MushafPageData.fontFor(3, appearance),
            fontSize: 32,
            paper: dark ? Colors.black : Colors.white,
            ink: dark ? Colors.white : Colors.black,
            selected: page.words.last.key,
            onSelect: (_) {},
            onOptions: (_) {},
          ),
          dark: dark,
          boundary: boundary,
        );
        for (final word in page.words) {
          expect(token(word), findsOneWidget);
          if (!marker.hasMatch(word.text.trim())) {
            final rich = tester.widget<RichText>(
              find.descendant(of: token(word), matching: find.byType(RichText)),
            );
            expect(rich.text.toPlainText(), word.glyph);
          }
        }
        final scroll = tester
            .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
            .controller!;
        expect(scroll.offset, greaterThan(0));
        for (var i = 1; i < page.words.length; i++) {
          final word = page.words[i];
          if (!marker.hasMatch(word.text.trim())) continue;
          final circle = tester.getRect(
            find.byKey(ValueKey('mushaf-reflow-marker-${word.key}')),
          );
          final before = tester.getRect(token(page.words[i - 1]));
          expect(
            circle.center.dy,
            closeTo(before.center.dy, 1),
            reason: word.key,
          );
          expect(
            circle.right,
            lessThan(before.left),
            reason: 'RTL order ${word.key}',
          );
          if (i + 1 < page.words.length) {
            final after = tester.getRect(token(page.words[i + 1]));
            expect(
              circle.left - after.right,
              closeTo(before.left - circle.right, 1),
              reason: 'equal side gaps ${word.key}',
            );
          }
        }
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.5);
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final file = File(
            'build/quran-landscape-verified/reflow-${appearance.name}.png',
          );
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png.buffer.asUint8List());
          image.dispose();
        });
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
