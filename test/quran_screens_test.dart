import 'support/completed_section_guides.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_downloads.dart';
import 'package:haq_app/features/quran/data/quran_page_downloads.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/presentation/quran_host.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf.dart';
import 'package:haq_app/features/quran/presentation/quran_search.dart';
import 'package:haq_app/features/quran/presentation/quran_audio_pages.dart';
import 'package:haq_app/features/quran/presentation/quran_download_pages.dart';
import 'package:haq_app/features/quran/presentation/quran_tafsir.dart';
import 'package:haq_app/features/quran/presentation/quran_home_sections.dart';
import 'package:haq_app/main.dart';
import 'package:haq_app/settings_pages.dart';
import 'package:haq_app/core/localization/content_presentation.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/core/localization/religious_translation_library.dart';
import 'package:haq_app/features/quran/presentation/quran_widgets.dart';
import 'package:haq_app/features/quran/presentation/quran_sources.dart';
import 'support/visual_audit.dart';

class PreviewContent extends QuranContent {
  int tafsirRequests = 0;
  int meaningsRequests = 0;
  String? tafsirBody;
  @override
  Future<MushafPageData> page(
    int page,
    QuranRepository repo, {
    bool originalFont = true,
  }) async {
    if (page != 2) throw StateError('Not cached');
    return MushafPageData.parse(
      2,
      jsonDecode(File('test/fixtures/quran/page2.json').readAsStringSync())
          as Map<String, dynamic>,
      repo,
    );
  }

  @override
  Future<TafsirText> tafsir(String key, int source) async {
    tafsirRequests++;
    if (tafsirBody case final body?) {
      return TafsirText(source, tafsirSources[source]!, body, [key]);
    }
    final file = File(visualPath('build/quran-fixtures/tafsir.json'));
    final data = file.existsSync()
        ? jsonDecode(file.readAsStringSync())['tafsir'] as Map
        : {'text': '<p>نص المصدر في الاختبار</p>'};
    return TafsirText(source, tafsirSources[source]!, data['text'] as String, [
      key,
    ]);
  }

  @override
  Future<VerseMeanings> meanings(String key) async {
    meaningsRequests++;
    final file = File(visualPath('build/quran-fixtures/meanings.json'));
    final data = file.existsSync()
        ? jsonDecode(file.readAsStringSync())['result'] as Map
        : {'translation': 'كلمة: معنى في الاختبار'};
    return VerseMeanings(data['translation'] as String, null);
  }
}

class ScreenDownloads extends QuranDownloads {
  ScreenDownloads(this.folder) : super(directory: folder);
  final Directory folder;
  @override
  Future<void> initialize() async {}
  @override
  Future<int> diskUsage() async => folder
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.mp3'))
      .fold<int>(0, (n, f) => n + f.lengthSync());
  @override
  Future<void> remove(String id) async {
    final entry = entries.remove(id);
    if (entry != null) {
      final file = File('${folder.path}/${entry.track.storageKey}.mp3');
      if (file.existsSync()) file.deleteSync();
    }
    notifyListeners();
  }
}

class ScreenPages extends QuranPageDownloads {
  ScreenPages(Directory folder) : super(directory: folder);
  @override
  Future<void> initialize() async {}
  @override
  Future<QuranOfflinePageData?> offlinePage(int page) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranController controller;
  late AppAppearance appearance;
  late Directory directory;
  final boundary = GlobalKey();
  setUpAll(() async {
    await Future.wait([
      for (final locale in ['en', 'tr'])
        for (final kind in ['names', 'dhikr', 'hadith', 'quran', 'tafsir'])
          ReligiousTranslationLibrary.shared.load(locale, kind),
    ]);
    await loadVisualAuditFonts();
    for (final font in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
      ('Arial', 'assets/fonts/Cairo.ttf'),
      ('Roboto', 'assets/fonts/Cairo.ttf'),
      ('Ahem', 'assets/fonts/Cairo.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
    for (final font in [
      ('QuranTajweedPage2', 'build/quran-fixtures/v4-p2.ttf'),
      (
        'MaterialIcons',
        'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ),
    ]) {
      final file = File(font.$2);
      if (file.existsSync()) {
        await (FontLoader(font.$1)..addFont(
              Future.value(ByteData.sublistView(file.readAsBytesSync())),
            ))
            .load();
      }
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    directory = await Directory.systemTemp.createTemp('quran_screens_test_');
    controller = QuranController(
      initialRepository: QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
      preferences: prefs,
      content: PreviewContent(),
      downloads: ScreenDownloads(directory),
      pageDownloads: ScreenPages(directory),
    );
    await controller.load();
    controller.audio.catalog = QuranAudioCatalog.fromJson(
      jsonDecode(File('assets/quran/audio_catalog.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    appearance = AppAppearance(prefs);
  });
  tearDown(() async {
    controller.dispose();
    appearance.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await directory.delete(recursive: true);
  });
  Future<void> showApp(
    WidgetTester tester, {
    Size size = const Size(430, 932),
    String language = 'ar',
  }) async {
    tester.view.physicalSize = visualSize(size);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await controller.preferences!.setString('app.language.v1', language);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: HaqApp(
          showStartup: false,
          appearance: appearance,
          quranController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/quran/mushaf_frame.webp'),
        tester.element(find.byType(Scaffold).first),
      );
      for (final header in ['home', 'light', 'dark']) {
        await precacheImage(
          AssetImage('assets/quran/header_$header.webp'),
          tester.element(find.byType(Scaffold).first),
        );
      }
    });
    await tester.pumpAndSettle();
    await tester.tap(
      find.text({'en': 'Quran', 'tr': 'Kur’an'}[language] ?? 'القرآن').last,
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    await prepareVisualAuditCapture(tester, boundary);
    final output = visualAudit
        ? visualPath('build/quran-preview')
        : Platform.environment['QURAN_CAPTURE_DIR'];
    if (output == null) return;
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final png = await render.toImage(pixelRatio: 2);
      final bytes = await png.toByteData(format: ui.ImageByteFormat.png);
      await Directory(output).create(recursive: true);
      await File('$output/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      png.dispose();
    });
  }

  testWidgets('starting Quran reading opens Mushaf pages by default', (
    tester,
  ) async {
    await showApp(tester);
    await tester.tap(find.text('بدء القراءة'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranMushaf), findsOneWidget);
    expect(controller.lastKey, '1:1');
    await tester.pumpWidget(const SizedBox());
  });

  for (final replaceHome in [false, true]) {
    testWidgets(
      'Quran sources dialog closes ${replaceHome ? 'after its home is disposed' : 'without popping the nested navigator'}',
      (tester) async {
        await showApp(tester);
        final host = tester.state<QuranHostState>(find.byType(QuranHost));
        final sources = find.text('مصادر القرآن وحقوقه');
        await tester.scrollUntilVisible(
          sources,
          250,
          scrollable: find
              .descendant(
                of: find.byType(QuranHomePage),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await Scrollable.ensureVisible(tester.element(sources), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(sources);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('نص القرآن'), findsOneWidget);
        expect(find.text('صفحات المصحف'), findsOneWidget);
        expect(find.byType(SelectableText), findsNothing);
        if (!replaceHome) await capture(tester, 'quran-sources-ar');

        if (replaceHome) {
          host.navigator.currentState!.pushReplacement<void, void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  const Scaffold(body: Text('Replacement Quran page')),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(QuranHomePage, skipOffstage: false), findsNothing);
        }

        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(FilledButton, 'إغلاق'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsNothing);
        if (replaceHome) {
          expect(find.text('Replacement Quran page'), findsOneWidget);
        } else {
          expect(find.byType(QuranHomePage), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }

  for (final language in ['ar', 'en', 'tr']) {
    testWidgets(
      'Quran sources fit a narrow dark $language dialog with enlarged text and optional licenses',
      (tester) async {
        await appearance.setMode(ThemeMode.dark);
        await appearance.setFontScale(1.3);
        await showApp(tester, size: const Size(320, 700), language: language);
        final context = tester.element(find.byType(QuranHomePage));
        showDialog<void>(
          context: context,
          builder: (_) =>
              QuranSourcesDialog(repository: controller.repository!),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            {
              'ar': 'مصادر القرآن الكريم',
              'en': 'Quran sources',
              'tr': 'Kur’an kaynakları',
            }[language]!,
          ),
          findsOneWidget,
        );
        expect(find.byType(SelectableText), findsNothing);
        expect(tester.takeException(), isNull);
        await capture(tester, 'quran-sources-$language-dark-narrow');

        await tester.ensureVisible(find.byType(ExpansionTile));
        await tester.tap(find.byType(ExpansionTile));
        await tester.pumpAndSettle();
        expect(
          tester.widget<SelectableText>(find.byType(SelectableText)).data,
          contains(controller.repository!.license),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(FilledButton),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(QuranHomePage), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets(
    'daily Quran home card opens its displayed canonical verse in tafsir',
    (tester) async {
      await showApp(tester);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/quran/header_home.webp',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(QuranHomePage),
          matching: find.byType(QSearchField),
        ),
        findsNothing,
      );
      await capture(tester, 'quran-home-merged');
      await tester.tap(find.byTooltip('بحث القرآن'));
      await tester.pumpAndSettle();
      expect(find.byType(QuranSearchPage), findsOneWidget);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      final daily = find.byType(QuranDailyVerse);
      await tester.scrollUntilVisible(
        daily,
        250,
        scrollable: find
            .descendant(
              of: find.byType(QuranHomePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      final texts = find.descendant(of: daily, matching: find.byType(Text));
      final displayed = tester
          .widgetList<Text>(texts)
          .map((widget) => widget.data)
          .whereType<String>()
          .toSet();
      final verse = controller.repository!.verses.singleWhere(
        (v) => displayed.contains(v.text),
      );
      await capture(tester, 'quran-home-daily');
      await tester.tap(
        find.descendant(of: daily, matching: find.text('قراءة التفسير')),
      );
      await tester.pumpAndSettle();
      expect(find.text('تفسير الآية'), findsOneWidget);
      expect(find.text(verse.text), findsOneWidget);
      expect(
        find.text(
          'سورة ${controller.repository!.surah(verse.surah).name} • الآية ${verse.ayah}',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'fixed Mushaf pages select real verses and full screen preserves page',
    (tester) async {
      controller.setMode(QuranReadingMode.pages);
      await showApp(tester);
      final host = tester.state<QuranHostState>(find.byType(QuranHost));
      host.openReader(controller.repository!.byKey['2:2']!);
      await tester.pumpAndSettle();
      expect(find.text('تنزيل صفحات المصحف'), findsNothing);
      expect(find.text('الصفحة 2 من 604'), findsNothing);
      expect(find.text('الصفحة 2'), findsWidgets);
      expect(tester.takeException(), isNull);
      await capture(tester, 'fixed-page');
      expect(find.byIcon(Icons.fullscreen), findsNothing);
      controller.setPageDirection(QuranPageDirection.vertical);
      final bottom = find.byKey(const ValueKey('quran-reader-bottom-controls'));
      final toolbar = find.byKey(const ValueKey('quran-reader-navigation'));
      final surface = find.byKey(const ValueKey('quran-reading-surface'));
      for (final surfaceSize in [const Size(390, 844), const Size(844, 390)]) {
        tester.view.physicalSize = surfaceSize;
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 4));
        expect(find.byType(NavigationBar), findsNothing);
        expect(toolbar, findsNothing);
        expect(bottom, findsNothing);
        await tester.tapAt(tester.getBottomLeft(surface) + const Offset(4, -4));
        await tester.pumpAndSettle();
        expect(toolbar, findsOneWidget);
        expect(bottom, findsOneWidget);
        expect(controller.lastPage, 2);
      }
      tester.view.physicalSize = const Size(430, 932);
      await tester.pumpAndSettle();
      expect(controller.lastPage, 2);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'English audio search and reciter selection preserve recording identities at narrow width',
    (tester) async {
      await appearance.setFontScale(1.2);
      await showApp(tester, size: const Size(320, 900), language: 'en');
      await controller.audio.initialize();
      final recitation = controller.audio.catalog!.recitations.firstWhere(
        (entry) => entry.id == 'mp3quran:118',
      );
      final originalTrack = recitation
          .track(controller.repository!, 1)
          .toJson();
      final host = tester.state<QuranHostState>(find.byType(QuranHost));
      host.openAudio();
      await tester.pumpAndSettle();
      expect(find.text('Quran audio'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(TextField),
        180,
        scrollable: find
            .descendant(
              of: find.byType(QuranAudioPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'FATIHAH');
      await tester.pumpAndSettle();
      expect(find.text('Surah Al-Fatihah'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'الفاتحة');
      await tester.pumpAndSettle();
      expect(find.text('Surah Al-Fatihah'), findsOneWidget);
      await tester.ensureVisible(find.text('View all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View all'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'HUSSARY');
      await tester.pumpAndSettle();
      expect(find.text('Mahmoud Khalil Al-Hussary'), findsOneWidget);
      await tester.tap(find.text('Mahmoud Khalil Al-Hussary'));
      await tester.pumpAndSettle();
      expect(controller.audio.selectedChapter, recitation.id);
      expect(
        recitation.track(controller.repository!, 1).toJson(),
        originalTrack,
      );
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      host.openDownloads();
      await tester.pumpAndSettle();
      expect(find.text('Downloads and offline listening'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'English Quran home, saved verses and juz routing preserve canonical reading data',
    (tester) async {
      controller.toggleFavorite('2:3');
      final saved = Map.of(controller.favorites);
      await appearance.setFontScale(1.2);
      await showApp(tester, size: const Size(320, 900), language: 'en');
      expect(find.text('The Holy Quran'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final host = tester.state<QuranHostState>(find.byType(QuranHost));
      host.openSaved();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'BAQARAH');
      await tester.pumpAndSettle();
      expect(find.text('Surah Al-Baqarah'), findsOneWidget);
      final original = controller.repository!.byKey['2:3']!.text;
      expect(
        tester.widget<Text>(find.text(original)).textDirection,
        TextDirection.rtl,
      );
      expect(controller.favorites, saved);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      host.openIndex(juz: true);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'JUZ 7');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Juz 7'));
      await tester.pumpAndSettle();
      expect(
        find.text('From Surah Al-Ma\'idah to Surah Al-An\'am'),
        findsNWidgets(2),
      );
      await tester.scrollUntilVisible(
        find.text('Start reading Juz 7'),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start reading Juz 7'));
      await tester.pumpAndSettle();
      expect(controller.lastKey, '5:82');
      expect(controller.favorites, saved);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final locale in ['en', 'tr']) {
    testWidgets(
      '$locale verse reader uses translated tafsir without Arabic word meanings',
      (tester) async {
        controller.setMode(QuranReadingMode.ayah);
        await showApp(tester, language: locale);
        final host = tester.state<QuranHostState>(find.byType(QuranHost));
        host.openReader(controller.repository!.byKey['2:2']!);
        await tester.pumpAndSettle();
        final body = tester.widget<BundledTafsirBody>(
          find.byType(BundledTafsirBody),
        );
        expect(body.preview, true);
        expect(body.verseKey, '2:2');
        final content = controller.content as PreviewContent;
        expect(content.tafsirRequests, 0);
        expect(content.meaningsRequests, 0);
        final localization = LocalizationScope.maybeOf(
          tester.element(find.byType(BundledTafsirBody)),
        )!;
        expect(
          find.text(localization.text('quran.wordMeaningsUnavailable')),
          findsOneWidget,
        );
        expect(find.text('Tafsir - As-Sadi (Arabic)'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        await showApp(tester, language: locale);
        tester
            .state<QuranHostState>(find.byType(QuranHost))
            .openExplanation(
              verse: controller.repository!.byKey['2:2']!,
              meanings: true,
            );
        await tester.pumpAndSettle();
        expect(content.meaningsRequests, 0);
        expect(
          find.text(localization.text('quran.wordMeaningsUnavailable')),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      '$locale tafsir occupies the existing explanation card after the intact Arabic verse',
      (tester) async {
        await appearance.setFontScale(1.2);
        await showApp(tester, size: const Size(320, 900), language: locale);
        final verse = controller.repository!.byKey['2:2']!;
        tester
            .state<QuranHostState>(find.byType(QuranHost))
            .openExplanation(verse: verse);
        await tester.pumpAndSettle();
        final explanation = find.byType(BundledTafsirBody);
        await tester.scrollUntilVisible(
          explanation,
          180,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(explanation, findsOneWidget);
        expect(
          find.ancestor(of: explanation, matching: find.byType(QCard)),
          findsOneWidget,
        );
        expect(find.text('At-Tabari (Arabic)'), findsNothing);
        final sourceText = find.descendant(
          of: explanation,
          matching: find.byType(PresentedSourceText),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(sourceText, findsOneWidget);
        expect(
          tester.widget<PresentedSourceText>(sourceText).content.locale,
          locale,
        );
        expect(controller.repository!.byKey['2:2']!.text, verse.text);
        final scroll = find
            .ancestor(of: explanation, matching: find.byType(Scrollable))
            .last;
        final position = tester.state<ScrollableState>(scroll).position;
        final before = position.pixels;
        final visibleText = tester
            .getRect(sourceText)
            .intersect(tester.getRect(scroll));
        expect(visibleText.isEmpty, isFalse);
        final delta = position.maxScrollExtent - before > 50 ? -150.0 : 150.0;
        await tester.dragFrom(visibleText.center, Offset(0, delta));
        await tester.pumpAndSettle();
        expect(position.pixels, isNot(before));
        position.jumpTo(0);
        await tester.pumpAndSettle();
        final original = find.text(verse.text);
        expect(original, findsOneWidget);
        final card = find.ancestor(of: original, matching: find.byType(QCard));
        expect(
          find.descendant(of: card, matching: find.byType(VerseMeaningBody)),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'Arabic tafsir scrolls from the text after opening verse options',
    (tester) async {
      final text = List.filled(45, 'نص طويل لاختبار تمرير التفسير.').join('\n');
      (controller.content as PreviewContent).tafsirBody = text;
      controller.setMode(QuranReadingMode.ayah);
      await showApp(tester);
      final host = tester.state<QuranHostState>(find.byType(QuranHost));
      host.openReader(controller.repository!.byKey['2:2']!);
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('quran-ayah-2:2'));
      final toolbarPlay = find.byKey(const ValueKey('quran-reader-follow-play'));
      expect(
        tester.getTopLeft(card).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(toolbarPlay).dy),
      );
      await tester.longPress(
        find.byKey(const ValueKey('quran-verse-text-2:2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تفسير الآية').last);
      await tester.pumpAndSettle();

      final page = find.byType(QuranExplanation);
      final scroll = find
          .descendant(of: page, matching: find.byType(Scrollable))
          .first;
      final body = find.descendant(of: page, matching: find.text(text));
      await tester.scrollUntilVisible(body, 180, scrollable: scroll);
      final position = tester.state<ScrollableState>(scroll).position;
      final before = position.pixels;
      expect(position.maxScrollExtent - before, greaterThan(150));
      final visibleText = tester
          .getRect(body)
          .intersect(tester.getRect(scroll));
      expect(visibleText.isEmpty, isFalse);
      await tester.dragFrom(visibleText.center, const Offset(0, -150));
      await tester.pumpAndSettle();
      final moved = position.pixels;
      expect(moved, greaterThan(before));
      await tester.dragFrom(visibleText.center, const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(position.pixels, lessThan(moved));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'audio downloads reader picker and account fit a narrow enlarged RTL interface',
    (tester) async {
      await appearance.setFontScale(1.2);
      await showApp(tester, size: const Size(360, 800));
      await controller.audio.initialize();
      await tester.pumpAndSettle();
      final host = tester.state<QuranHostState>(find.byType(QuranHost));
      host.openAudio();
      await tester.pumpAndSettle();
      expect(find.text('القرآن المسموع'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, 'audio-narrow');
      await tester.tap(find.byTooltip('رجوع').last);
      await tester.pumpAndSettle();
      host.openDownloads();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture(tester, 'downloads-narrow');
      await tester.tap(find.byTooltip('رجوع').last);
      await tester.pumpAndSettle();
      host.openAccount();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture(tester, 'account-narrow');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'ayah preview and four tafsir choices use the same verse and actual source',
    (tester) async {
      controller.setMode(QuranReadingMode.ayah);
      await showApp(tester);
      final host = tester.state<QuranHostState>(find.byType(QuranHost));
      host.openReader(controller.repository!.byKey['2:2']!);
      await tester.pumpAndSettle();
      expect(find.byType(QuranVerseInsight), findsOneWidget);
      expect(find.text('تشغيل الآية'), findsNothing);
      expect(find.byTooltip('تشغيل الآية'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, 'ayah-insight');
      await tester.longPress(
        find.byKey(const ValueKey('quran-verse-text-2:2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تفسير الآية').last);
      await tester.pumpAndSettle();
      for (final name in tafsirSources.values) {
        expect(find.text(name), findsAtLeastNWidgets(1));
      }
      expect(tester.takeException(), isNull);
      await capture(tester, 'tafsir');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'reciter spotlight cards fit actual font metrics at small and large text scales',
    (tester) async {
      tester.view.physicalSize = visualSize(const Size(320, 800));
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await controller.audio.initialize();
      for (final font in [AppFont.cairo, AppFont.tajawal, AppFont.system]) {
        await appearance.setFont(font);
        for (final scale in [.85, 1.0, 1.2]) {
          await appearance.setFontScale(scale);
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: AppearanceScope(
                controller: appearance,
                child: MaterialApp(
                  theme: ThemeData(fontFamily: font.family),
                  home: MediaQuery(
                    data: MediaQueryData(
                      textScaler: TextScaler.linear(visualScale(scale)),
                    ),
                    child: Directionality(
                      textDirection: TextDirection.rtl,
                      child: Scaffold(
                        body: QuranAudioPage(controller: controller),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final cards = find.byKey(const ValueKey('quran-reciter-spotlight'));
          expect(cards, findsOneWidget);
          await tester.ensureVisible(cards);
          if (font == AppFont.cairo && scale == .85) {
            await capture(tester, 'reciter-cards-small-text');
          }
          await tester.drag(cards, const Offset(250, 0));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '${font.name} at $scale',
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
      }
    },
  );
  testWidgets(
    'cancel delete preserves audio and confirmation deletes only that file',
    (tester) async {
      await showApp(tester);
      await controller.audio.initialize();
      final track = controller.audio.selection().track(
        controller.repository!,
        1,
      );
      final file = File('${directory.path}/${track.storageKey}.mp3');
      await tester.runAsync(() => file.writeAsBytes(List.filled(256, 1)));
      controller.audio.downloads.entries[track.id] = QuranDownload(
        track,
        state: QuranDownloadState.complete,
        received: 256,
        total: 256,
      );
      controller.toggleFavorite('2:2');
      controller.toggleBookmark('2:3');
      var finished = false;
      final context = tester.element(find.byType(QuranHost));
      confirmAudioDelete(context, controller.audio, [
        controller.audio.downloads.entries[track.id]!,
      ]).then((_) => finished = true);
      await tester.pumpAndSettle();
      await capture(tester, 'delete-confirmation');
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(file.existsSync(), isTrue);
      expect(finished, isTrue);
      confirmAudioDelete(context, controller.audio, [
        controller.audio.downloads.entries[track.id]!,
      ]);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (var i = 0; i < 100 && file.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      expect(file.existsSync(), isFalse);
      expect(controller.favorites.containsKey('2:2'), isTrue);
      expect(controller.bookmarks.containsKey('2:3'), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'returning from the account restores general settings and the More tab',
    (tester) async {
      await showApp(tester);
      await tester.tap(find.text('المزيد').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('الإعدادات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حسابي'));
      await tester.pumpAndSettle();
      expect(find.text('حسابي'), findsOneWidget);
      expect(find.byType(QuranHomePage), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.byType(QuranHomePage), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  if (visualAudit) {
    testWidgets('visual review preserved Quran home in dark appearance', (
      tester,
    ) async {
      await appearance.setMode(ThemeMode.dark);
      await showApp(tester);
      await capture(tester, 'quran-home-dark');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
