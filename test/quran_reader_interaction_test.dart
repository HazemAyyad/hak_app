import 'support/completed_section_guides.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/main.dart';
import 'package:haq_app/navigation/app_bottom_navigation.dart';
import 'package:haq_app/features/quran/data/quran_content.dart';
import 'package:haq_app/features/quran/data/quran_font_appearance.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_page_downloads.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_host.dart';
import 'package:haq_app/features/quran/presentation/quran_audio_widgets.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf_line.dart';
import 'package:haq_app/features/quran/presentation/quran_ornaments.dart';
import 'package:haq_app/features/quran/presentation/quran_offline_page.dart';
import 'package:haq_app/features/quran/presentation/quran_page_viewport.dart';
import 'package:haq_app/features/quran/presentation/quran_reader.dart';
import 'package:haq_app/features/quran/presentation/quran_search.dart';
import 'package:haq_app/features/quran/presentation/quran_widgets.dart';

class ReaderContent extends QuranContent {
  final pageRequests = <int>[];
  @override
  Future<void> pageFont(
    int page, {
    QuranPageFont appearance = QuranPageFont.original,
  }) async {}
  @override
  Future<MushafPageData> page(
    int page,
    QuranRepository repository, {
    bool originalFont = true,
  }) async {
    pageRequests.add(page);
    if (page == 2) {
      return MushafPageData.parse(
        2,
        jsonDecode(File('test/fixtures/quran/page2.json').readAsStringSync())
            as Map<String, dynamic>,
        repository,
      );
    }
    final verse = repository.verses.firstWhere((v) => v.page == page);
    return MushafPageData(page, [
      for (var i = 1; i <= 15; i++)
        MushafWord(
          key: verse.key,
          position: i,
          line: i,
          glyph: verse.text,
          text: verse.text,
        ),
    ]);
  }

  @override
  Future<TafsirText> tafsir(String key, int source) async => TafsirText(
    source,
    tafsirSources[source]!,
    '<p>تفسير الاختبار</p>',
    [key],
  );
  @override
  Future<VerseMeanings> meanings(String key) async => VerseMeanings('', null);
}

class ReaderPages extends QuranPageDownloads {
  ReaderPages() : super(directory: Directory.systemTemp);
  final saved = <int, QuranOfflinePageData>{};
  final requested = <Set<int>>[];
  @override
  Future<void> enqueue(Iterable<int> pages) async {
    final selected = pages.toSet();
    requested.add(selected);
    for (final page in selected) {
      entries[page] = QuranPageDownload(
        page,
        state: QuranPageDownloadState.paused,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> initialize() async {}
  @override
  bool hasPage(int page) => saved.containsKey(page);
  @override
  Future<QuranOfflinePageData?> offlinePage(int page) async => saved[page];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranRepository repository;
  late QuranController controller;
  late AppAppearance appearance;
  late ReaderPages pages;
  final boundary = GlobalKey();

  setUpAll(() async {
    repository = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await (FontLoader(
      'QuranUI',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    final icons = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
    for (final family in [
      'AmiriQuran',
      'QuranTajweedPage1',
      'QuranTajweedPage3',
    ]) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/AmiriQuran.ttf'))).load();
    }
    await (FontLoader(
      'QuranTajweedPage2',
    )..addFont(rootBundle.load('assets/fonts/AmiriQuran.ttf'))).load();
    for (final appearance in [QuranPageFont.dark, QuranPageFont.monochrome]) {
      await (FontLoader(
        MushafPageData.fontFor(2, appearance),
      )..addFont(rootBundle.load('assets/fonts/AmiriQuran.ttf'))).load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    pages = ReaderPages();
    controller = QuranController(
      initialRepository: repository,
      preferences: prefs,
      content: ReaderContent(),
      pageDownloads: pages,
    );
    await controller.load();
    appearance = AppAppearance(prefs);
  });
  tearDown(() {
    controller.dispose();
    appearance.dispose();
  });

  Future<void> open(
    WidgetTester tester,
    String key,
    QuranReadingMode mode, {
    String language = 'ar',
    double width = 430,
  }) async {
    tester.view.physicalSize = Size(width, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    controller.setMode(mode);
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
    await tester.tap(find.text(language == 'en' ? 'Quran' : 'القرآن').last);
    await tester.pumpAndSettle();
    tester
        .state<QuranHostState>(find.byType(QuranHost))
        .openReader(repository.byKey[key]!);
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final output = Platform.environment['QURAN_CAPTURE_DIR'];
    if (output == null) return;
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final screenshot = await render.toImage(pixelRatio: 2);
      final bytes = await screenshot.toByteData(format: ui.ImageByteFormat.png);
      await Directory(output).create(recursive: true);
      await File('$output/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      screenshot.dispose();
    });
  }

  testWidgets(
    'rotation enlarges the current sheet and tools overlay the reading surface',
    (tester) async {
      const display = MethodChannel('com.haqfoundation.haq_app/mushaf_display');
      final displayChanges = <bool>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(display, (call) async {
        expect(call.method, 'setActive');
        displayChanges.add(call.arguments as bool);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(display, null));
      await open(tester, '2:2', QuranReadingMode.pages);
      expect(displayChanges, [true]);
      tester.view.padding = const FakeViewPadding(left: 8, right: 30);
      addTearDown(tester.view.resetPadding);
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('quran-reading-surface'));
      final toggle = find.byKey(
        const ValueKey('quran-landscape-layout-toggle'),
      );
      final landscapeSheet = find.byKey(
        const PageStorageKey('mushaf-landscape-2'),
      );
      final navigation = find.byKey(const ValueKey('quran-reader-navigation'));
      expect(landscapeSheet, findsNothing);
      expect(navigation, findsOneWidget);
      final portraitSurface = tester.getRect(surface);
      expect(portraitSurface.left, 430 - portraitSurface.right);
      await tester.tapAt(
        Offset(portraitSurface.left + 3, portraitSurface.center.dy),
      );
      await tester.pump();
      expect(navigation, findsNothing);
      expect(tester.getRect(surface), portraitSurface);
      await tester.tapAt(
        Offset(portraitSurface.left + 3, portraitSurface.center.dy),
      );
      await tester.pump();
      expect(navigation, findsOneWidget);
      expect(tester.getRect(surface), portraitSurface);

      tester.view.physicalSize = const Size(932, 430);
      await tester.pump();
      expect(
        find.byType(MushafCanvas, skipOffstage: false).evaluate().length,
        1,
      );
      await tester.pumpAndSettle();
      expect(toggle, findsNothing);
      expect(landscapeSheet, findsOneWidget);
      expect(controller.lastPage, 2);
      expect(
        tester.getRect(surface).overlaps(tester.getRect(navigation)),
        true,
      );
      await capture(tester, 'landscape-expanded-sheet');
      final scroller = tester.state<ScrollableState>(
        find.descendant(of: landscapeSheet, matching: find.byType(Scrollable)),
      );
      await tester.drag(landscapeSheet, const Offset(0, -235));
      await tester.pumpAndSettle();
      expect(scroller.position.pixels, greaterThan(0));
      expect(controller.lastPage, 2);

      await tester.drag(landscapeSheet, const Offset(700, 0));
      await tester.pumpAndSettle();
      expect(controller.lastPage, 3);
      tester.view.physicalSize = const Size(430, 932);
      await tester.pumpAndSettle();
      expect(landscapeSheet, findsNothing);
      expect(controller.lastPage, 3);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(displayChanges, [true, false]);
    },
  );

  test(
    'landscape choice is persisted and restored with safe legacy defaults',
    () async {
      controller.setLandscapeLayout(QuranLandscapeLayout.reflow);
      await controller.flushReading();
      final saved =
          jsonDecode(controller.preferences!.getString('quran.state.v1')!)
              as Map<String, dynamic>;
      expect(saved['landscapeLayout'], 'reflow');
      controller.restoreState({});
      expect(controller.landscapeLayout, QuranLandscapeLayout.page);
      controller.restoreState(saved);
      expect(controller.landscapeLayout, QuranLandscapeLayout.reflow);
      controller.restoreState({'landscapeLayout': 'unknown'});
      expect(controller.landscapeLayout, QuranLandscapeLayout.page);
    },
  );

  testWidgets('system and toolbar back confirm leaving the reading session', (
    tester,
  ) async {
    const display = MethodChannel('com.haqfoundation.haq_app/reading_screen');
    final wakeRequests = <bool>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(display, (call) async {
      if (call.method == 'setKeepScreenOn') {
        wakeRequests.add(call.arguments as bool);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(display, null));
    await open(tester, '1:1', QuranReadingMode.pages);
    expect(wakeRequests.last, isTrue);
    expect(find.byIcon(Icons.fullscreen), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('مدة الجلسة '), findsOneWidget);
    await tester.tap(find.text('متابعة القراءة'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReader), findsOneWidget);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'مغادرة'));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReader), findsNothing);
    expect(find.byType(QuranHomePage), findsOneWidget);
    expect(wakeRequests.last, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'reader search opens the result page and highlights the complete ayah',
    (tester) async {
      // The small fixture contains V2 codes; use its Unicode words for this
      // screenshot instead of pairing those codes with the bundled V4 face.
      controller.setPageFont(QuranScriptFont.amiri);
      await open(tester, '1:1', QuranReadingMode.pages);
      final search = find.byKey(const ValueKey('quran-reader-search'));
      expect(search, findsOneWidget);
      await tester.tap(search);
      await tester.pumpAndSettle();
      final searchPage = tester.widget<QuranSearchPage>(
        find.byType(QuranSearchPage),
      );
      searchPage.onRead(repository.byKey['2:3']!, 'يؤمنون');
      await tester.pumpAndSettle();
      final reader = tester.widget<QuranReader>(find.byType(QuranReader).last);
      expect(reader.verse.key, '2:3');
      expect(reader.highlight, 'يؤمنون');
      final canvas = tester.widgetList<MushafCanvas>(find.byType(MushafCanvas));
      expect(canvas.any((page) => page.selected == '2:3'), isTrue);
      final lines = tester.widgetList<QuranMushafLine>(
        find.byType(QuranMushafLine),
      );
      expect(
        lines
            .where((line) => line.words.any((word) => word.key == '2:3'))
            .every((line) => line.selected == '2:3'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await capture(tester, 'search-result-highlight');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'English narrow reader keeps Arabic scripture and the selected verse across language changes',
    (tester) async {
      await open(
        tester,
        '1:1',
        QuranReadingMode.continuous,
        language: 'en',
        width: 320,
      );
      expect(find.text('Surah Al-Fatihah'), findsOneWidget);
      expect(find.byTooltip('Reading settings'), findsOneWidget);
      final original = find.byKey(const ValueKey('quran-verse-text-1:1'));
      expect(tester.widget<Text>(original).textDirection, TextDirection.rtl);
      await tester.tap(find.byKey(const ValueKey('quran-select-1:3')));
      await tester.pumpAndSettle();
      expect(find.text('Verse 3'), findsOneWidget);
      final localization = LocalizationScope.maybeOf(
        tester.element(find.byType(QuranReader)),
      )!;
      await localization.select('ar');
      await tester.pumpAndSettle();
      expect(find.text('الآية 3'), findsOneWidget);
      expect(original, findsOneWidget);
      expect(find.byTooltip('إعدادات القراءة'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('English pages open directly without a page download choice', (
    tester,
  ) async {
    await open(
      tester,
      '2:2',
      QuranReadingMode.pages,
      language: 'en',
      width: 320,
    );
    expect(find.text('Download mushaf pages'), findsNothing);
    expect(pages.requested, isEmpty);
    expect(find.byType(QuranMushaf), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'English reading settings change only the selected layout and font',
    (tester) async {
      await open(
        tester,
        '1:1',
        QuranReadingMode.continuous,
        language: 'en',
        width: 320,
      );
      final original = repository.byKey['1:1']!.text;
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      expect(find.text('Continuous text'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Amiri Quran'),
        160,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amiri Quran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Naskh — Noto').last);
      await tester.pumpAndSettle();
      expect(controller.scriptFont, QuranScriptFont.noto);
      expect(controller.mode, QuranReadingMode.continuous);
      expect(controller.repository!.byKey['1:1']!.text, original);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reader hides its toolbar after four seconds and restores it on tap',
    (tester) async {
      await open(tester, '1:1', QuranReadingMode.continuous);
      final navigation = find.byKey(const ValueKey('quran-reader-navigation'));
      final ayah = find.byKey(const ValueKey('quran-select-1:3'));
      final bookmark = find.byKey(const ValueKey('quran-bookmark-1:3'));
      final verseText = find.byKey(const ValueKey('quran-verse-text-1:3'));
      expect(find.byType(QuranHeader), findsNothing);
      expect(navigation, findsOneWidget);
      expect(
        tester.getCenter(bookmark).dx,
        lessThan(tester.getCenter(verseText).dx),
      );
      final content = tester.widget<Text>(verseText).textSpan! as TextSpan;
      expect(content.children!.last, isA<WidgetSpan>());
      await capture(tester, 'fatiha-implemented');

      await tester.pump(const Duration(seconds: 4));
      expect(navigation, findsNothing);
      await tester.tap(bookmark);
      await tester.pump();
      expect(controller.bookmarks, contains('1:3'));
      expect(navigation, findsNothing);
      await tester.tap(ayah);
      await tester.pumpAndSettle();
      expect(navigation, findsOneWidget);
      await tester.tap(navigation);
      await tester.pumpAndSettle();
      expect(find.text('إعدادات القراءة'), findsOneWidget);
      expect(find.byType(DropdownButton<int>), findsNWidgets(3));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('continuous reading marks the end of each Mushaf page', (
    tester,
  ) async {
    await appearance.setColor(AppColor.rose);
    controller.setPaper('dark');
    await open(tester, '2:1', QuranReadingMode.continuous);
    final lastVerse = find.byKey(const ValueKey('quran-select-2:5'));
    final divider = find.text('الصفحة 2');
    final nextVerse = find.byKey(const ValueKey('quran-select-2:6'));
    final basmala = find.text(repository.surah(2).basmala!);
    expect(tester.widget<Text>(basmala).textAlign, TextAlign.center);
    const rose = AppAccent(AppColor.rose, Brightness.dark);
    expect(tester.widget<Text>(basmala).style!.color, rose.primary);
    expect(tester.widget<Text>(divider).style!.color, rose.primary);
    expect(
      tester.getBottomLeft(lastVerse).dy,
      lessThan(tester.getTopLeft(divider).dy),
    );
    expect(
      tester.getBottomLeft(divider).dy,
      lessThan(tester.getTopLeft(nextVerse).dy),
    );
    final navigation = find.byKey(const ValueKey('quran-reader-navigation'));
    final bottom = find.byKey(const ValueKey('quran-reader-bottom-controls'));
    final surface = find.byKey(const ValueKey('quran-reading-surface'));
    await tester.drag(nextVerse, const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(navigation, findsNothing);
    for (final size in [const Size(430, 932), const Size(932, 430)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.drag(surface, const Offset(0, 80));
      await tester.pumpAndSettle();
      expect(navigation, findsNothing);
      expect(bottom, findsNothing);
      expect(find.byType(AppBottomNavigation), findsNothing);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'night theme darkens ivory paper and ayah controls hide and return together',
    (tester) async {
      controller.setPaper('ivory');
      await open(tester, '2:9', QuranReadingMode.ayah);
      await appearance.setMode(ThemeMode.dark, darkStyle: AppDarkStyle.black);
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('quran-reading-surface'));
      final paper = tester.widget<ColoredBox>(
        find.ancestor(of: surface, matching: find.byType(ColoredBox)).first,
      );
      expect(paper.color, Colors.black);
      final text = tester.widget<Text>(
        find.byKey(const ValueKey('quran-verse-text-2:9')),
      );
      expect(text.style!.color!.computeLuminance(), greaterThan(.8));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-reader-navigation')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('quran-reader-bottom-controls')),
        findsNothing,
      );
      expect(find.byTooltip('مشاركة الآية'), findsNothing);
      await tester.tapAt(tester.getBottomLeft(surface) + const Offset(10, -10));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quran-reader-search')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('quran-reader-bottom-controls')),
        findsOneWidget,
      );
      expect(find.byTooltip('مشاركة الآية'), findsOneWidget);
      controller.setMode(QuranReadingMode.continuous);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-reader-navigation')),
        findsNothing,
      );
      controller.setMode(QuranReadingMode.ayah);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-reader-navigation')),
        findsOneWidget,
      );
      expect(find.text('الآية السابقة'), findsOneWidget);
      expect(find.text('الآية التالية'), findsOneWidget);
      await tester.ensureVisible(find.text('الآية التالية'));
      await tester.tap(find.text('الآية التالية'));
      await tester.pumpAndSettle();
      expect(controller.lastKey, '2:10');
      await capture(tester, 'ayah-night-navigation');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dark player controls stay visible and distinguish disabled skips',
    (tester) async {
      await tester.pumpWidget(
        AppearanceScope(
          controller: appearance,
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: QuranPlayerPanel(
                media: controller.audio,
                repository: repository,
                compact: true,
                onStart: () {},
                onReciter: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final icon in [
        Icons.playlist_play,
        Icons.expand_more,
        Icons.repeat,
      ]) {
        expect(
          tester
              .widget<Icon>(find.byIcon(icon).first)
              .color!
              .computeLuminance(),
          greaterThan(.8),
        );
      }
      final skip = tester.widget<Icon>(find.byIcon(Icons.skip_next));
      expect(skip.color!.a, lessThan(.5));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ayah taps toggle selection, long press opens options, and swipes cross surahs',
    (tester) async {
      await open(tester, '1:7', QuranReadingMode.ayah);
      await tester.tap(find.byKey(const ValueKey('quran-verse-text-1:7')));
      await tester.pumpAndSettle();
      expect(find.text('الآية 7'), findsOneWidget);
      expect(find.text('نسخ الآية'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('quran-verse-text-1:7')));
      await tester.pumpAndSettle();
      expect(find.text('الآية 7'), findsNothing);
      await tester.longPress(
        find.byKey(const ValueKey('quran-verse-text-1:7')),
      );
      await tester.pumpAndSettle();
      expect(find.text('نسخ الآية'), findsOneWidget);
      expect(find.text('سورة الفاتحة • الآية 7'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('quran-ayah-swipe')),
        const Offset(240, 0),
      );
      await tester.pumpAndSettle();
      expect(controller.lastKey, '2:1');
      await tester.drag(
        find.byKey(const ValueKey('quran-ayah-swipe')),
        const Offset(-240, 0),
      );
      await tester.pumpAndSettle();
      expect(controller.lastKey, '1:7');
      await tester.tap(find.byKey(const ValueKey('quran-verse-text-1:7')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('الآية التالية'),
        250,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('quran-ayah-swipe')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        tester.getCenter(find.text('الآية السابقة')).dx,
        greaterThan(tester.getCenter(find.text('الآية التالية')).dx),
      );
      await tester.tap(find.text('الآية التالية'));
      await tester.pumpAndSettle();
      expect(controller.lastKey, '2:1');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'vertical Mushaf swipes turn pages and the preference survives restore',
    (tester) async {
      await tester.runAsync(() async {
        controller.setPageDirection(QuranPageDirection.vertical);
        await controller.flushReading();
        final stored =
            jsonDecode(controller.preferences!.getString('quran.state.v1')!)
                as Map<String, dynamic>;
        controller.restoreState({});
        expect(controller.pageDirection, QuranPageDirection.horizontal);
        controller.restoreState(stored);
        expect(controller.pageDirection, QuranPageDirection.vertical);
      });

      await open(tester, '2:1', QuranReadingMode.pages);
      final pager = find.byKey(const ValueKey('quran-mushaf-pages'));
      expect(tester.widget<PageView>(pager).scrollDirection, Axis.vertical);
      final pageTravel = tester.getSize(pager).height * .7;
      await tester.drag(pager, Offset(0, -pageTravel));
      await tester.pumpAndSettle();
      expect(controller.lastPage, 3);
      await tester.drag(pager, Offset(0, pageTravel));
      await tester.pumpAndSettle();
      expect(controller.lastPage, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'parent page changes do not notify the reader during build or reset its verse',
    (tester) async {
      var page = 2;
      var selected = '2:3';
      final notifications = <int>[];
      late StateSetter update;
      await tester.pumpWidget(
        AppearanceScope(
          controller: appearance,
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return QuranMushaf(
                    content: controller.content,
                    repository: repository,
                    page: page,
                    selected: selected,
                    paper: Colors.white,
                    ink: Colors.black,
                    downloads: pages,
                    onPage: (value) => setState(() {
                      notifications.add(value);
                      page = value;
                      selected = repository.verses
                          .firstWhere((verse) => verse.page == value)
                          .key;
                    }),
                    onSelect: (_) {},
                    onOptions: (_) {},
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      update(() {
        page = 3;
        selected = '2:17';
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(notifications, isEmpty);
      expect(selected, '2:17');
      await tester.drag(
        find.byKey(const ValueKey('quran-mushaf-pages')),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      expect(notifications, isNotEmpty);
      expect(page, greaterThan(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'page taps toggle exact ayahs, options remain available, and page swipes agree',
    (tester) async {
      await open(tester, '2:2', QuranReadingMode.pages);
      expect(find.text('تنزيل صفحات المصحف'), findsNothing);
      expect(pages.requested, isEmpty);
      final back = find.byTooltip('رجوع').last;
      expect(tester.getCenter(back).dx, greaterThan(370));
      expect(find.byIcon(Icons.fullscreen), findsNothing);
      final data = await controller.content.page(2, repository);
      final word = data.words.firstWhere((w) => w.key == '2:2');
      final wordTarget = find.byKey(
        ValueKey('mushaf-word-${word.key}-${word.position}'),
      );
      final readingSurface = find.byKey(
        const ValueKey('quran-reading-surface'),
      );
      final pageBounds = tester.getRect(readingSurface);
      await tester.tap(wordTarget);
      await tester.pumpAndSettle();
      expect(
        tester.widget<QuranMushaf>(find.byType(QuranMushaf)).selected,
        '2:2',
      );
      final options = find.byTooltip('خيارات الآية');
      expect(options, findsOneWidget);
      expect(find.text('التفسير'), findsOneWidget);
      expect(tester.getRect(readingSurface), pageBounds);
      expect(pageBounds.contains(tester.getCenter(options)), isTrue);
      expect(
        tester.getTopLeft(options).dy,
        greaterThanOrEqualTo(
          tester
              .getBottomLeft(
                find.byKey(const ValueKey('quran-reader-navigation')),
              )
              .dy,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('quran-bookmark-2:2')));
      await tester.pump();
      expect(controller.bookmarks, contains('2:2'));
      await tester.tap(wordTarget);
      await tester.pumpAndSettle();
      expect(
        tester.widget<QuranMushaf>(find.byType(QuranMushaf)).selected,
        isNull,
      );
      await tester.longPress(wordTarget);
      await tester.pumpAndSettle();
      expect(find.text('سورة البقرة • الآية 2'), findsOneWidget);
      expect(find.text('نسخ الآية'), findsOneWidget);
      final favorite = find.byKey(const ValueKey('quran-option-favorite'));
      final bookmark = find.byKey(const ValueKey('quran-option-bookmark'));
      Icon actionIcon(Finder action) =>
          tester.widget<ListTile>(action).leading! as Icon;
      expect(actionIcon(favorite).icon, Icons.favorite_border);
      final idleFavorite = actionIcon(favorite).color;
      await tester.ensureVisible(favorite);
      await tester.tap(favorite);
      await tester.pumpAndSettle();
      expect(actionIcon(favorite).icon, Icons.favorite);
      expect(actionIcon(favorite).color, isNot(idleFavorite));
      expect(actionIcon(bookmark).icon, Icons.bookmark);
      await tester.ensureVisible(bookmark);
      await tester.tap(bookmark);
      await tester.pumpAndSettle();
      expect(actionIcon(bookmark).icon, Icons.bookmark_outline);
      expect(actionIcon(bookmark).color, isNot(actionIcon(favorite).color));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final pager = tester.widget<PageView>(
        find.byKey(const ValueKey('quran-mushaf-pages')),
      );
      final swipe = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('mushaf-viewport-2'))),
      );
      for (var step = 0; step < 8; step++) {
        await swipe.moveBy(const Offset(12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(pager.controller!.page, allOf(greaterThan(1), lessThan(2)));
      for (var step = 0; step < 13; step++) {
        await swipe.moveBy(const Offset(12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await swipe.up();
      await tester.pumpAndSettle();
      expect(controller.lastPage, 3);
      await tester.drag(
        find.byKey(const ValueKey('mushaf-viewport-3')),
        const Offset(-250, 0),
      );
      await tester.pumpAndSettle();
      expect(controller.lastPage, 2);
      expect(find.byTooltip('الصفحة السابقة'), findsNothing);
      expect(find.byTooltip('الصفحة التالية'), findsNothing);
      expect(find.byType(QuranMushaf), findsOneWidget);
      final viewport = find.byKey(const ValueKey('mushaf-viewport-2'));
      expect(tester.widget<QuranPageViewport>(viewport).page, 2);
      final viewer = find.descendant(
        of: viewport,
        matching: find.byType(InteractiveViewer),
      );
      final focus = tester.getCenter(viewer);
      final first = await tester.startGesture(
        focus - const Offset(30, 0),
        pointer: 1,
      );
      final second = await tester.startGesture(
        focus + const Offset(30, 0),
        pointer: 2,
      );
      await first.moveTo(focus - const Offset(80, 0));
      await second.moveTo(focus + const Offset(80, 0));
      await tester.pump();
      await first.up();
      await second.up();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<InteractiveViewer>(viewer)
            .transformationController!
            .value
            .getMaxScaleOnAxis(),
        greaterThan(1),
      );
      await tester.drag(viewport, const Offset(180, 0));
      await tester.pumpAndSettle();
      expect(
        controller.lastPage,
        2,
        reason: 'Panning a magnified page must not flip it',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'legacy monochrome SVG cannot replace the bundled colored Mushaf',
    (tester) async {
      pages.saved[1] = QuranOfflinePageData.parse(
        1,
        File('test/fixtures/quran/offline001.svg').readAsStringSync(),
        jsonDecode(
          File('test/fixtures/quran/offline001.json').readAsStringSync(),
        ),
      );
      await open(tester, '1:7', QuranReadingMode.pages);
      expect(find.byType(QuranOfflinePage), findsNothing);
      expect(find.byType(MushafCanvas), findsWidgets);
      expect((controller.content as ReaderContent).pageRequests, contains(1));
      expect(find.text('تنزيل صفحات المصحف'), findsNothing);
      final word = (await controller.content.page(1, repository)).words.first;
      await tester.tap(
        find.byKey(ValueKey('mushaf-word-${word.key}-${word.position}')).first,
      );
      await tester.pumpAndSettle();
      expect(controller.lastKey, word.key);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'long physical Mushaf lines fit at fractional sizes without overflow and direct taps select exact ayahs',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final verse = repository.byKey['2:2']!;
      final words = [
        for (var i = 1; i < 24; i++)
          MushafWord(
            key: verse.key,
            position: i,
            line: 14,
            glyph: verse.text.split(' ')[i % verse.text.split(' ').length],
            text: verse.text,
          ),
      ];
      String? chosen, options;
      for (final size in [35.0, 34.9997, 35.0003, 44.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 443.99776,
                    height: 42.4,
                    child: QuranMushafLine(
                      words: words,
                      fontFamily: 'AmiriQuran',
                      fontSize: size,
                      centered: false,
                      selected: '2:1',
                      repository: repository,
                      onSelect: (v) => chosen = v.key,
                      onOptions: (v) => options = v.key,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final wordTarget = find.byKey(
          ValueKey('mushaf-word-${words.first.key}-${words.first.position}'),
        );
        await tester.tap(wordTarget);
        await tester.pump();
        expect(chosen, '2:2');
        expect(options, isNull);
        await tester.longPress(wordTarget);
        expect(options, '2:2');
        options = null;
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final darkStyle in AppDarkStyle.values) {
    testWidgets('night ayah option icons remain legible ${darkStyle.name}', (
      tester,
    ) async {
      await appearance.setMode(ThemeMode.dark, darkStyle: darkStyle);
      controller.setPaper(darkStyle == AppDarkStyle.black ? 'dark' : 'navy');
      await open(tester, '2:2', QuranReadingMode.ayah);
      await tester.longPress(
        find.byKey(const ValueKey('quran-verse-text-2:2')),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      final sheetContext = tester.element(sheet);
      final background = AppPalette.of(sheetContext).surface;
      for (final tile in tester.widgetList<ListTile>(
        find.descendant(of: sheet, matching: find.byType(ListTile)),
      )) {
        final icon = tile.leading! as Icon;
        final color = icon.color!;
        final a = color.computeLuminance(), b = background.computeLuminance();
        expect(
          (a + .05) / (b + .05),
          greaterThanOrEqualTo(3),
          reason: '${icon.icon} on ${darkStyle.name}',
        );
      }
      await capture(tester, 'ayah-options-${darkStyle.name}');
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final (mode, darkStyle) in [
    for (final mode in QuranReadingMode.values)
      for (final style in <AppDarkStyle?>[null, ...AppDarkStyle.values])
        (mode, style),
  ]) {
    testWidgets(
      'favorites and bookmarks highlight the full ayah in ${mode.name} ${darkStyle?.name ?? 'light'}',
      (tester) async {
        if (darkStyle != null) {
          await appearance.setMode(ThemeMode.dark, darkStyle: darkStyle);
          controller.setPaper(
            darkStyle == AppDarkStyle.black ? 'dark' : 'navy',
          );
        }
        controller.toggleFavorite('2:2');
        controller.toggleBookmark('2:2');
        await open(tester, '2:2', mode);
        Color? background() {
          if (mode == QuranReadingMode.ayah) {
            return tester
                .widget<QCard>(find.byKey(const ValueKey('quran-ayah-2:2')))
                .color;
          }
          if (mode == QuranReadingMode.continuous) {
            return tester
                .widget<Container>(
                  find.byKey(const ValueKey('quran-verse-highlight-2:2')),
                )
                .color;
          }
          final mushaf = tester.widget<QuranMushaf>(find.byType(QuranMushaf));
          // Inspect every word and the number, not just the first word.
          final data = (controller.content as ReaderContent);
          expect(data.pageRequests, contains(2));
          final lineWidgets = tester.widgetList<QuranMushafLine>(
            find.byType(QuranMushafLine),
          );
          for (final line in lineWidgets.where(
            (line) => line.words.any((w) => w.key == '2:2'),
          )) {
            expect(
              line.bookmarks.contains('2:2'),
              mushaf.bookmarks.contains('2:2'),
            );
            expect(
              line.favorites.contains('2:2'),
              mushaf.favorites.contains('2:2'),
            );
          }
          final word = find.byKey(const ValueKey('mushaf-word-2:2-1'));
          return (tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: word,
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration)
              .color;
        }

        final highlighted = background();
        expect(highlighted, isNotNull);
        if (darkStyle != null) {
          final paper = darkStyle == AppDarkStyle.black
              ? Colors.black
              : const Color(0xFF172833);
          final effective = Color.alphaBlend(highlighted!, paper);
          expect(
            (effective.computeLuminance() + .05) /
                (paper.computeLuminance() + .05),
            greaterThanOrEqualTo(1.8),
          );
          await capture(tester, 'verse-saved-${mode.name}-${darkStyle.name}');
        }
        controller.toggleBookmark('2:2');
        await tester.pumpAndSettle();
        expect(
          background(),
          highlighted,
          reason: 'favorite retains highlight after removing bookmark',
        );
        controller.toggleFavorite('2:2');
        controller.toggleBookmark('2:2');
        await tester.pumpAndSettle();
        final bookmarkColor = background();
        expect(bookmarkColor, isNotNull);
        expect(bookmarkColor, isNot(highlighted));
        controller.toggleBookmark('2:2');
        await tester.pumpAndSettle();
        if (mode == QuranReadingMode.pages) {
          expect(
            tester.widget<QuranMushaf>(find.byType(QuranMushaf)).bookmarks,
            isNot(contains('2:2')),
          );
        } else if (mode == QuranReadingMode.ayah) {
          expect(background(), isNot(highlighted));
        } else {
          expect(background(), isNull);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'larger ayah markers reserve equal space beside both neighbouring ayahs',
    (tester) async {
      for (final number in ['١', '٣٣', '٢٨٦']) {
        final words = [
          MushafWord(
            key: '2:2',
            position: 1,
            line: 1,
            glyph: 'قال',
            text: 'قال',
          ),
          MushafWord(
            key: '2:2',
            position: 2,
            line: 1,
            glyph: number,
            text: number,
          ),
          MushafWord(
            key: '2:3',
            position: 1,
            line: 1,
            glyph: 'قال',
            text: 'قال',
          ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  height: 80,
                  child: QuranMushafLine(
                    words: words,
                    repository: repository,
                    fontFamily: 'AmiriQuran',
                    fontSize: 35,
                    centered: false,
                    selected: null,
                    useUnicode: true,
                    onSelect: (_) {},
                    onOptions: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final circle = find.byKey(const ValueKey('mushaf-ayah-marker-2:2'));
        expect(tester.widget<QuranAyahOrnament>(circle).size, 35);
        final marker = tester.getRect(circle);
        final before = tester.getRect(
          find.byKey(const ValueKey('mushaf-word-2:2-1')),
        );
        final after = tester.getRect(
          find.byKey(const ValueKey('mushaf-word-2:3-1')),
        );
        expect(
          marker.left - after.right,
          closeTo(before.left - marker.right, .01),
        );
        expect(marker.center.dy, closeTo(before.center.dy, .01));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
