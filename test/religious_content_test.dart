import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/core/localization/content_presentation.dart';
import 'package:haq_app/core/localization/religious_translation_library.dart';
import 'package:haq_app/features/adhkar/data/adhkar_repository.dart';
import 'package:haq_app/features/religious_activity/data/activity_controller.dart';
import 'package:haq_app/features/religious_activity/data/activity_store.dart';
import 'package:haq_app/features/religious_activity/data/activity_models.dart';
import 'support/completed_section_guides.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/features/religious_content/data/sahih_hadith_repository.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:haq_app/features/religious_content/presentation/religious_host.dart';
import 'package:haq_app/features/religious_content/presentation/religious_widgets.dart';
import 'package:haq_app/main.dart';
import 'package:haq_app/navigation/more_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/visual_audit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late QuranRepository quranData;
  late ReligiousCatalog catalog;
  late AdhkarRepository adhkar;
  late ReligiousActivityStore activityStore;
  late ReligiousActivityController activity;
  late QuranController quran;
  late ReligiousController controller;
  late AppAppearance appearance;
  final hostKey = GlobalKey<ReligiousHostState>();
  final previewKey = GlobalKey();
  setUpAll(() async {
    await loadVisualAuditFonts();
    await Future.wait([
      for (final locale in ['en', 'tr'])
        for (final kind in ['names', 'dhikr', 'hadith', 'quran', 'tafsir'])
          ReligiousTranslationLibrary.shared.load(locale, kind),
    ]);
    quranData = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    catalog = ReligiousCatalog.fromJson(
      jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    adhkar = await AdhkarRepository.load(quranData);
    await SahihHadithRepository.instance.index();
    for (final (name, path) in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('Tajawal', 'assets/fonts/Tajawal-Regular.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
    ]) {
      await (FontLoader(name)..addFont(rootBundle.load(path))).load();
    }
    final font = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (font.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appearance = AppAppearance(prefs);
    quran = QuranController(initialRepository: quranData, preferences: prefs);
    await quran.load();
    activityStore = await ReligiousActivityStore.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    activity = await ReligiousActivityController.open(
      quran,
      store: activityStore,
      enableSync: false,
    );
    controller = ReligiousController(
      quran: quran,
      initialCatalog: catalog,
      initialAdhkarCatalog: adhkar,
      activityFactory: () async => activity,
    );
    await controller.load();
  });
  tearDown(() async {
    controller.dispose();
    quran.dispose();
    appearance.dispose();
    await Future<void>.delayed(Duration.zero);
    if (!activity.syncClient.disposed) activity.dispose();
    await activityStore.close();
  });

  test(
    'audio availability comes from actual catalog sources before player initialization',
    () async {
      for (final id in ['nawawi-01', 'name-01', 'sunnah-hands']) {
        expect(controller.hasAudio(catalog.byId[id]!), isFalse, reason: id);
      }
      for (final id in ['qdua-goodness', 'hisn-001', 'ruqya-complete']) {
        expect(controller.hasAudio(catalog.byId[id]!), isTrue, reason: id);
      }
      final item = catalog.byId['nawawi-01']!;
      await controller.play(item);
      await controller.download(item);
      await controller.toggleQueue(item.id);
      expect(controller.listeningQueue, isEmpty);
      expect(controller.media.catalog, isNull);
      expect(controller.media.handler, isNull);
      expect(controller.error, isNotNull);
      // Old saved queues can still remove entries that have no recording now.
      controller.listeningQueue.add(item.id);
      await controller.toggleQueue(item.id);
      expect(controller.listeningQueue, isEmpty);
    },
  );

  Future<void> pump(
    WidgetTester tester, {
    double width = 426,
    double scale = 1,
    ThemeMode mode = ThemeMode.light,
    AppLocalization? localization,
  }) async {
    tester.view.physicalSize = visualSize(Size(width, 922));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await appearance.setMode(mode);
    await tester.pumpWidget(
      AppearanceScope(
        controller: appearance,
        child: RepaintBoundary(
          key: previewKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: 'QuranUI',
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF075158),
                primary: const Color(0xFF075158),
                brightness: mode == ThemeMode.dark
                    ? Brightness.dark
                    : Brightness.light,
              ),
              brightness: mode == ThemeMode.dark
                  ? Brightness.dark
                  : Brightness.light,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(visualScale(scale))),
              child: localization == null
                  ? child!
                  : LocalizationScope(controller: localization, child: child!),
            ),
            home: Directionality(
              textDirection:
                  localization?.language.direction ?? TextDirection.rtl,
              child: Scaffold(
                body: ReligiousHost(
                  key: hostKey,
                  controller: controller,
                  onClose: () {},
                ),
                bottomNavigationBar: ReligiousNavigationBar(onSelected: (_) {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'selected name meaning replaces Arabic meaning inside the original name card',
    (tester) async {
      final localization = AppLocalization(appearance.preferences);
      await localization.select('en');
      await tester.runAsync(
        () => ReligiousTranslationLibrary.shared.load('en', 'names'),
      );
      await pump(tester, localization: localization);
      hostKey.currentState!.openItem(catalog.byId['name-01']!);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      final scroll = find.byKey(
        const PageStorageKey('religious-details-name-01'),
      );
      final list = tester.widget<ListView>(scroll);
      final children =
          (list.childrenDelegate as SliverChildListDelegate).children;
      expect(children.first, isA<ReligiousHeader>());
      expect(children.whereType<PresentedSourceFooter>(), isEmpty);
      final originalCard = find
          .ancestor(
            of: find.byType(SelectableText).first,
            matching: find.byType(ReligiousCard),
          )
          .first;
      expect(
        find.descendant(
          of: originalCard,
          matching: find.text('The Beneficent'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: originalCard,
          matching: find.byType(PresentedSourceFooter),
        ),
        findsOneWidget,
      );
      expect(find.text(catalog.byId['name-01']!.summary), findsNothing);
      await localization.select('ar');
      await tester.pumpAndSettle();
      expect(find.text('Ar Rahmaan'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      localization.dispose();
    },
  );

  for (final locale in ['en', 'tr']) {
    testWidgets(
      'selected $locale content fills existing daily dua, hadith and ruqya cards',
      (tester) async {
        final localization = AppLocalization(appearance.preferences);
        await localization.select(locale);
        await tester.runAsync(
          () => Future.wait([
            for (final kind in ['names', 'dhikr', 'hadith', 'quran', 'tafsir'])
              ReligiousTranslationLibrary.shared.load(locale, kind),
          ]),
        );
        await pump(tester, width: 320, scale: 1.2, localization: localization);
        for (final id in ['hisn-001', 'nawawi-01', 'qdua-goodness']) {
          hostKey.currentState!.openItem(catalog.byId[id]!);
          await tester.pumpAndSettle();
          final body = find.byType(PresentedSourceText).first;
          expect(body, findsOneWidget);
          final card = find
              .ancestor(of: body, matching: find.byType(ReligiousCard))
              .first;
          expect(
            find.descendant(
              of: card,
              matching: find.byType(PresentedSourceFooter),
            ),
            findsWidgets,
          );
          final material = tester.widget<PresentedSourceText>(body).content;
          expect(material.locale, locale);
          expect(material.text, isNotEmpty);
          if (id == 'qdua-goodness') {
            expect(find.byType(BundledTafsirBody), findsOneWidget);
            final tafsirCard = find.ancestor(
              of: find.byType(BundledTafsirBody),
              matching: find.byType(ReligiousSectionCard),
            );
            expect(tafsirCard, findsOneWidget);
          } else {
            expect(find.text(catalog.byId[id]!.title), findsNothing);
          }
          expect(tester.takeException(), isNull);
          hostKey.currentState!.back();
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        localization.dispose();
      },
    );
  }

  Future<void> capture(WidgetTester tester, String name) async {
    await prepareVisualAuditCapture(tester, previewKey);
    expect(tester.takeException(), isNull, reason: name);
    if (!visualAudit && !const bool.fromEnvironment('RELIGIOUS_PREVIEWS')) {
      return;
    }
    await tester.runAsync(() async {
      final context = previewKey.currentContext!;
      for (final image in Directory(
        'assets/religious',
      ).listSync().whereType<File>().where((f) => f.path.endsWith('.png'))) {
        await precacheImage(
          AssetImage(image.path.replaceAll('\\', '/')),
          context,
        );
      }
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary =
          previewKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory(visualPath('build/religious-preview'));
      await dir.create(recursive: true);
      await File(
        '${dir.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await captureAuditContinuation(
      tester,
      previewKey,
      visualPath('build/religious-preview/$name.png'),
    );
  }

  void reset() {
    hostKey.currentState!.navigator.currentState!.popUntil((r) => r.isFirst);
  }

  test(
    'canonical catalog, references, complete collections and nested search',
    () {
      expect(catalog.children(null).length, 14);
      expect(catalog.search(category: 'names').length, 99);
      expect(catalog.search(category: 'nawawi').length, 42);
      expect(
        catalog.search(category: 'quran-duas', query: 'ربنا اتنا').single.id,
        'qdua-goodness',
      );
      for (final item in catalog.items.where((i) => i.type == 'quran')) {
        expect(
          item.text,
          item.verseKeys.map((key) => quranData.byKey[key]!.text).join('\n'),
        );
      }
      expect(
        catalog.search(category: 'sunnah').any((i) => i.id == 'sunnah-hands'),
        isTrue,
      );
      expect(catalog.byId['sunnah-hands']!.source, contains('735'));
    },
  );
  test(
    'favorites and personal adhkar persist and share one content identity',
    () async {
      await controller.toggleFavorite('sunnah-wash');
      await controller.toggleAdhkar('qdua-goodness');
      await controller.toggleQueue('ruqya-complete');
      final restored = ReligiousController(
        quran: quran,
        initialCatalog: catalog,
      );
      await restored.load();
      expect(restored.favorites, contains('sunnah-wash'));
      expect(restored.customAdhkar, contains('qdua-goodness'));
      expect(restored.listeningQueue, contains('ruqya-complete'));
      expect(
        catalog
            .search(category: 'friday', favorites: restored.favorites)
            .single
            .id,
        'sunnah-wash',
      );
      expect(
        catalog
            .search(category: 'sunnah-prayer', favorites: restored.favorites)
            .single
            .id,
        'sunnah-wash',
      );
      await restored.toggleFavorite('sunnah-wash');
      expect(restored.favorites, isEmpty);
      restored.dispose();
    },
  );
  testWidgets('playback controls appear only for content with recordings', (
    tester,
  ) async {
    await pump(tester);
    for (final id in [
      'hisn-002',
      'nawawi-01',
      'name-01',
      'sunnah-hands',
      'hisn-001',
      'qdua-goodness',
      'ruqya-kursi',
    ]) {
      final item = catalog.byId[id]!;
      final playable = [
        'hisn-001',
        'qdua-goodness',
        'ruqya-kursi',
      ].contains(id);
      expect(controller.hasAudio(item), playable, reason: id);
      hostKey.currentState!.openItem(item);
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('استماع'),
        playable ? findsOneWidget : findsNothing,
        reason: id,
      );
      expect(
        find.byIcon(Icons.play_arrow),
        playable ? findsOneWidget : findsNothing,
        reason: id,
      );
      hostKey.currentState!.back();
      await tester.pumpAndSettle();
    }
    final silent = ReligiousItem({
      'id': 'silent-list',
      'type': 'playlist',
      'title': 'قائمة بلا صوت',
      'text': 'قراءة فقط',
      'source': 'مصدر',
      'sourceUrl': 'https://example.com',
      'categories': ['ruqya'],
      'related': ['nawawi-01'],
    });
    expect(controller.hasAudio(silent), isFalse);
    expect(controller.hasAudio(catalog.byId['ruqya-complete']!), isTrue);
    hostKey.currentState!.openItem(silent);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsNothing);
    expect(find.text('تحميل الرقية كاملة'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('copy actions omit source metadata for every content type', (
    tester,
  ) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pump(tester);
    for (final id in [
      'qdua-goodness',
      'hisn-001',
      'nawawi-02',
      'name-01',
      'sunnah-hands',
    ]) {
      final item = catalog.byId[id]!;
      hostKey.currentState!.openItem(item);
      await tester.pumpAndSettle();
      final button = find.byTooltip('نسخ');
      await Scrollable.ensureVisible(tester.element(button), alignment: .3);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(clipboardText, item.copyText);
      expect(clipboardText, isNot(contains(item.sourceUrl)));
      expect(clipboardText, isNot(contains(item.source)));
      if (item.type == 'hadith') {
        expect(clipboardText, isNot(contains('(رواه')));
      }
      hostKey.currentState!.back();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
  }, timeout: const Timeout(Duration(seconds: 45)));
  testWidgets(
    'disposing while local catalog is loading leaves no background timer',
    (tester) async {
      await tester.runAsync(() async {
        final delayed = ReligiousController(quran: quran);
        final pending = delayed.load();
        delayed.dispose();
        await pending;
      });
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
  testWidgets('all reference screens render and navigate', (tester) async {
    await pump(tester);
    await capture(tester, 'D07-home');
    for (final (id, code) in [
      ('quran-duas', 'D04'),
      ('prophetic-duas', 'D05'),
      ('nawawi', 'D06'),
      ('names', 'D03'),
      ('ruqya', 'D09'),
      ('sunnah', 'D19'),
      ('sunnah-prayer', 'D18'),
      ('friday', 'D17'),
      ('ruqya-protection', 'D02'),
    ]) {
      reset();
      await tester.pumpAndSettle();
      hostKey.currentState!.openCategory(id);
      await tester.pumpAndSettle();
      await capture(tester, '$code-$id');
    }
    final host = hostKey.currentState!;
    await tester.ensureVisible(find.text('من العين والحسد').first);
    await tester.tap(find.text('من العين والحسد').first);
    await tester.pumpAndSettle();
    await capture(tester, 'D01-eye-filter');
    for (final (id, code) in [
      ('qdua-goodness', 'D14'),
      ('hisn-001', 'D13'),
      ('nawawi-01', 'D12'),
      ('name-01', 'D11'),
      ('sunnah-hands', 'D15'),
      ('sunnah-wash', 'D16'),
      ('ruqya-kursi', 'D10'),
      ('ruqya-complete', 'D08'),
    ]) {
      reset();
      await tester.pumpAndSettle();
      host.openItem(catalog.byId[id]!);
      await tester.pumpAndSettle();
      await capture(tester, '$code-$id');
    }
    await tester.tap(find.text('القراءة'));
    await tester.pumpAndSettle();
    expect(find.text('سورة الفاتحة'), findsOneWidget);
    await tester.tap(find.text('معلومات'));
    await tester.pumpAndSettle();
    expect(find.text('مصدر المحتوى'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'search and back preserve the list query; favorite updates saved list',
    (tester) async {
      await pump(tester);
      final host = hostKey.currentState!;
      host.openCategory('quran-duas');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ربنا اتنا');
      await tester.pumpAndSettle();
      await tester.tap(find.text(catalog.byId['qdua-goodness']!.title).first);
      await tester.pumpAndSettle();
      await tester.runAsync(() => controller.toggleFavorite('qdua-goodness'));
      host.back();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'ربنا اتنا',
      );
      host.openSaved();
      await tester.pumpAndSettle();
      expect(find.text(catalog.byId['qdua-goodness']!.title), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('all categories and details fit 320px enlarged ${mode.name}', (
      tester,
    ) async {
      await pump(tester, width: 320, scale: 1.3, mode: mode);
      await capture(tester, 'narrow-${mode.name}-home');
      final host = hostKey.currentState!;
      for (final category in catalog.children(null)) {
        reset();
        await tester.pumpAndSettle();
        host.openCategory(category.id);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 8)),
          );
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: category.id);
      }
      for (final id in [
        'qdua-goodness',
        'hisn-001',
        'sunnah-hands',
        'name-01',
        'nawawi-01',
        'ruqya-complete',
      ]) {
        reset();
        await tester.pumpAndSettle();
        host.openItem(catalog.byId[id]!);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: id);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'home prayer shortcut opens More and categories return there directly',
    (tester) async {
      tester.view.physicalSize = visualSize(const Size(426, 922));
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        HaqApp(
          showStartup: false,
          appearance: appearance,
          quranController: quran,
          religiousController: controller,
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('الأدعية'));
      await tester.tap(find.text('الأدعية'));
      await tester.pumpAndSettle();
      expect(find.byType(MorePage), findsOneWidget);
      expect(find.text('الأدعية والمحتوى الديني'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('more-search')),
        'أدعية قرآنية',
      );
      await tester.pumpAndSettle();
      final category = find.byKey(const ValueKey('feature-quranDuas'));
      await tester.ensureVisible(category);
      await tester.pumpAndSettle();
      await tester.tap(category);
      await tester.pumpAndSettle();
      expect(find.byType(ReligiousHost), findsOneWidget);
      expect(find.byKey(const PageStorageKey('religious-home')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MorePage), findsOneWidget);
      expect(find.byType(ReligiousHost), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  if (visualAudit) {
    testWidgets(
      'preserved religious lists and detail screens in dark appearance',
      (tester) async {
        await pump(tester, mode: ThemeMode.dark);
        for (final id in [
          'names',
          'ruqya',
          'quran-duas',
          'prophetic-duas',
          'sunnah',
          'friday',
          'nawawi',
        ]) {
          reset();
          await tester.pumpAndSettle();
          hostKey.currentState!.openCategory(id);
          await tester.pumpAndSettle();
          await capture(tester, 'dark-$id');
        }
        for (final id in [
          'name-01',
          'nawawi-01',
          'sunnah-hands',
          'ruqya-kursi',
        ]) {
          reset();
          await tester.pumpAndSettle();
          hostKey.currentState!.openItem(catalog.byId[id]!);
          await tester.pumpAndSettle();
          await capture(tester, 'dark-detail-$id');
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'personal ruqya supplication saves into its own group and can be removed without changing sourced content',
    (tester) async {
      final original = catalog.byId['ruqya-complete']!.text;
      await pump(tester, width: 320, scale: 1.2);
      hostKey.currentState!.openCategory('ruqya');
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('add-personal-ruqya-ruqya'));
        if (button.evaluate().isNotEmpty &&
            tester.widget<OutlinedButton>(button).onPressed != null)
          break;
      }
      await tester.tap(find.byKey(const ValueKey('add-personal-ruqya-ruqya')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'دعائي الشخصي للاختبار',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
        if (find.text('دعائي الشخصي للاختبار').evaluate().isNotEmpty) break;
      }
      expect(find.text('دعائي الشخصي للاختبار'), findsOneWidget);
      final records = await activityStore.entities('guest');
      final personal = records.whereType<PersonalDhikr>().singleWhere(
        (d) => d.text == 'دعائي الشخصي للاختبار',
      );
      expect(
        records.whereType<PersonalDhikrGroup>().any(
          (g) => g.itemIds.contains(personal.key),
        ),
        true,
      );
      expect(catalog.byId['ruqya-complete']!.text, original);
      await capture(tester, 'requested-personal-ruqya');
      await tester.tap(find.byTooltip('حذف').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
        if (find.text('دعائي الشخصي للاختبار').evaluate().isEmpty) break;
      }
      expect(find.text('دعائي الشخصي للاختبار'), findsNothing);
      expect(catalog.byId['ruqya-complete']!.text, original);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'sahih library displays twenty hadiths and loads a new batch when approaching its end',
    (tester) async {
      controller.catalog = (await tester.runAsync(ReligiousCatalog.load))!;
      await pump(tester, width: 390);
      hostKey.currentState!.openCategory('hadith');
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('20 من 1223').evaluate().isNotEmpty) break;
      }
      expect(find.text('20 من 1223'), findsOneWidget);
      await capture(tester, 'requested-sahih-first-batch');
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -600));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      // The header is offscreen; the growing builder contains the next batch.
      final list = tester.widget<ListView>(find.byType(ListView).last);
      expect(list.childrenDelegate.estimatedChildCount!, greaterThan(22));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
