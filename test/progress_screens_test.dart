import 'support/completed_section_guides.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/features/progress/data/progress_controller.dart';
import 'package:haq_app/features/progress/presentation/progress_page.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_downloads.dart';
import 'package:haq_app/features/quran/data/quran_audio_models.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/presentation/quran_mushaf.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart';
import 'package:haq_app/features/religious_activity/data/activity_controller.dart';
import 'package:haq_app/features/religious_activity/data/activity_models.dart';
import 'package:haq_app/features/religious_activity/data/activity_store.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:haq_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/visual_audit.dart';

class _KhatmaTestDownloads extends QuranDownloads {
  @override
  Future<void> initialize() async {}
  @override
  Future<void> enqueueAll(Iterable<QuranAudioTrack> tracks) async {
    for (final track in tracks) {
      entries[track.id] = QuranDownload(track);
    }
    notifyListeners();
  }

  @override
  Future<void> pauseAll([Iterable<String>? ids]) async {
    for (final id in ids ?? entries.keys) {
      entries[id]?.state = QuranDownloadState.paused;
    }
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late QuranRepository repo;
  late ReligiousCatalog catalog;
  late QuranController quran;
  late ReligiousController religious;
  late ReligiousActivityStore store;
  late ReligiousActivityController activity;
  late ProgressController c;
  late AppAppearance appearance;
  late ReligiousHabit habit;
  late QuranKhatma khatma;
  final preview = GlobalKey();
  setUpAll(() async {
    await loadVisualAuditFonts();
    repo = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    catalog = await ReligiousCatalog.load();
    for (final (family, path) in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
      ('Tajawal', 'assets/fonts/Tajawal-Regular.ttf'),
      (
        'MaterialIcons',
        'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      ),
    ]) {
      await (FontLoader(family)..addFont(
            Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
          ))
          .load();
    }
    final ready = Completer<void>();
    final stream = const AssetImage(
      'assets/navigation/more_header.webp',
    ).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((_, _) {
      if (!ready.isCompleted) ready.complete();
    });
    stream.addListener(listener);
    await ready.future;
    stream.removeListener(listener);
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appearance = AppAppearance(prefs);
    quran = QuranController(
      initialRepository: repo,
      preferences: prefs,
      downloads: _KhatmaTestDownloads(),
    );
    await quran.load();
    store = await ReligiousActivityStore.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    activity = await ReligiousActivityController.open(
      quran,
      store: store,
      enableSync: false,
    );
    religious = ReligiousController(
      quran: quran,
      initialCatalog: catalog,
      activityFactory: () async => activity,
    );
    await religious.load();
    c = await ProgressController.open(activity, repo);
    habit = ReligiousHabit(
      id: operationId(),
      title: 'قراءة القرآن',
      weekdays: [1, 2, 3, 4, 5, 6, 7],
      target: 1,
      icon: 'book',
      epoch: operationId(),
    );
    khatma = QuranKhatma(
      id: operationId(),
      title: 'رحلتي مع القرآن',
      startDate: c.day,
      endDate: progressDay(civilDate(c.day).add(const Duration(days: 29))),
      epoch: operationId(),
    );
    await c.saveHabit(habit);
    await c.saveKhatma(khatma);
  });
  tearDown(() async {
    c.dispose();
    religious.dispose();
    quran.dispose();
    appearance.dispose();
    await Future<void>.delayed(Duration.zero);
    if (!activity.syncClient.disposed) activity.dispose();
    await store.close();
  });
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
    }
  }

  Future<void> pump(
    WidgetTester tester,
    ProgressSection section, {
    bool dark = false,
    bool app = false,
    bool openCurrentPortion = false,
    AppLocalization? localization,
  }) async {
    tester.view.physicalSize = visualSize(const Size(320, 1000));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await appearance.setMode(dark ? ThemeMode.dark : ThemeMode.light);
    final screen = AppearanceScope(
      controller: appearance,
      child: RepaintBoundary(
        key: preview,
        child: app
            ? HaqApp(
                showStartup: false,
                appearance: appearance,
                quranController: quran,
                religiousController: religious,
              )
            : MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ThemeData(
                  fontFamily: 'QuranUI',
                  brightness: dark ? Brightness.dark : Brightness.light,
                  colorSchemeSeed: const Color(0xFF2A8C82),
                ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(visualScale(1.3))),
                  child: child!,
                ),
                home: ProgressPage(
                  controller: religious,
                  section: section,
                  openCurrentPortion: openCurrentPortion,
                ),
              ),
      ),
    );
    await tester.pumpWidget(
      localization == null
          ? screen
          : LocalizationScope(controller: localization, child: screen),
    );
    await settle(tester);
  }

  Future<void> capture(WidgetTester tester, String name) async {
    await prepareVisualAuditCapture(tester, preview);
    expect(tester.takeException(), isNull, reason: name);
    await tester.runAsync(() async {
      final boundary =
          preview.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final picture = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      final file = File(visualPath('build/progress-preview/$name.png'));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      picture.dispose();
    });
    await captureAuditContinuation(
      tester,
      preview,
      visualPath('build/progress-preview/$name.png'),
    );
  }

  testWidgets(
    'English habit interface preserves a personal Arabic title and progress through language changes',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(tester, ProgressSection.habits, localization: localization);
      expect(find.text('My habits'), findsOneWidget);
      expect(find.text(habit.title), findsOneWidget);
      final counter = find.byKey(ValueKey('habit-count-${habit.id}'));
      await tester.ensureVisible(counter);
      await settle(tester);
      await tester.tap(counter);
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.habitCount(habit), 1);
      final before = (await store.entities(
        activity.scope,
      )).map((entity) => entity.toJson()).toList();
      await localization.select('ar');
      await settle(tester);
      expect(c.habitCount(habit), 1);
      expect(find.text(habit.title), findsOneWidget);
      expect(
        (await store.entities(
          activity.scope,
        )).map((entity) => entity.toJson()).toList(),
        before,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'English goal updates remaining schedule without changing the personal title or reading progress',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(tester, ProgressSection.khatma, localization: localization);
      await tester.tap(find.byTooltip('Goal'));
      await settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('khatma-goal-10')));
      await tester.tap(find.byKey(const ValueKey('khatma-goal-10')));
      await settle(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('khatma-save-goal')),
      );
      await tester.tap(find.byKey(const ValueKey('khatma-save-goal')));
      await settle(tester);
      await tester.runAsync(c.refresh);
      final updated = c.khatmas.single;
      expect(updated.title, khatma.title);
      expect(updated.activeEpoch, khatma.activeEpoch);
      expect(khatmaPlan(updated).length, 10);
      expect(c.readPages(updated), isEmpty);
      expect(find.text('Overall progress'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'English statistics opens remembrance details by its stable category',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(
        tester,
        ProgressSection.statistics,
        localization: localization,
      );
      expect(find.text('My statistics'), findsOneWidget);
      await tester.ensureVisible(find.text('Remembrances'));
      await settle(tester);
      await tester.tap(find.text('Remembrances'));
      await settle(tester);
      expect(find.text('Remembrance details'), findsOneWidget);
      expect(find.textContaining('Morning remembrances:'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'khatma, habits and statistics fit 320px and 130 percent ${dark ? 'dark' : 'light'}',
      (tester) async {
        for (final section in ProgressSection.values) {
          await pump(tester, section, dark: dark);
          await capture(tester, '${section.name}-${dark ? 'dark' : 'light'}');
          await tester.pumpWidget(const SizedBox());
          await settle(tester);
        }
      },
    );
  }
  testWidgets(
    'habit counts once at goal, undo works and form persists custom Arabic target and icon',
    (tester) async {
      await pump(tester, ProgressSection.habits);
      final count = find.byKey(ValueKey('habit-count-${habit.id}'));
      await tester.ensureVisible(count);
      await tester.tap(count);
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.habitCount(habit), 1);
      expect(tester.widget<FilledButton>(count).onPressed, isNull);
      await tester.tap(find.byTooltip('تراجع'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.habitCount(habit), 0);
      await tester.ensureVisible(find.text('إضافة عادة'));
      await tester.tap(find.text('إضافة عادة'));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('habit-title')),
        'ذكر يومي',
      );
      await tester.enterText(find.byKey(const ValueKey('habit-target')), '٣٣');
      await tester.ensureVisible(find.text('مسبحة'));
      await settle(tester);
      await tester.tap(find.text('مسبحة'));
      await settle(tester);
      await tester.ensureVisible(find.text('حفظ العادة'));
      await settle(tester);
      await tester.tap(find.text('حفظ العادة'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.habits.where((h) => h.title == 'ذكر يومي').single.target, 33);
      expect(c.habits.where((h) => h.title == 'ذكر يومي').single.icon, 'beads');
      await capture(tester, 'habits-saved');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'first khatma portion shows animated help once per plan and keeps account changes private',
    (tester) async {
      await tester.runAsync(
        () => c.saveKhatma(c.replanKhatma(khatma, c.day, pagesPerDay: 1)),
      );
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-1')));
      await settle(tester);
      expect(find.text('احفظ مكان توقّفك'), findsOneWidget);
      expect(find.byKey(const ValueKey('khatma-reader')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('khatma-double-tap-demo')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(c.lastRead(khatma), isNull);
      expect(c.readPages(khatma), isEmpty);
      await capture(tester, 'khatma-first-open-help');
      await tester.tap(find.text('فهمت'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.tap(find.text('تأكيد الخروج'));
      await settle(tester);
      // Opening a different portion and reopening the page retain the flag.
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-2')));
      await settle(tester);
      expect(find.text('احفظ مكان توقّفك'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-1')));
      await settle(tester);
      expect(find.text('احفظ مكان توقّفك'), findsNothing);
      // The same explanation remains available from the help button.
      await tester.tap(find.byTooltip('طريقة حفظ مكان التوقف'));
      await settle(tester);
      expect(
        find.byKey(const ValueKey('khatma-double-tap-demo')),
        findsOneWidget,
      );
      await tester.tap(find.text('فهمت'));
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      final next = QuranKhatma(
        id: operationId(),
        title: 'ختمة جديدة',
        startDate: c.day,
        endDate: c.day,
        epoch: operationId(),
      );
      await tester.runAsync(() async {
        await c.saveKhatma(c.khatmas.single.copyWith(archived: true));
        await c.saveKhatma(next);
      });
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-1')));
      await settle(tester);
      expect(find.text('احفظ مكان توقّفك'), findsOneWidget);
      // Switching accounts dismisses the private reader and its tutorial.
      quran.account.profile = {'id': 7};
      activity.changed('account.7');
      await settle(tester);
      expect(find.text('احفظ مكان توقّفك'), findsNothing);
      expect(find.byKey(const ValueKey('khatma-reader')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'khatma bounded reader saves only explicit double taps and finish actions',
    (tester) async {
      khatma = khatma.copyWith(
        pagesPerDay: 1,
        endDate: progressDay(civilDate(c.day).add(const Duration(days: 603))),
      );
      await tester.runAsync(() => c.saveKhatma(khatma));
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-1')));
      await settle(tester);
      final reader = find.byKey(const ValueKey('khatma-reader'));
      expect(reader, findsOneWidget);
      expect(find.byKey(const ValueKey('khatma-verse-2:1')), findsNothing);
      expect(find.text('احفظ مكان توقّفك'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('khatma-double-tap-demo')),
        findsOneWidget,
      );
      await tester.tap(find.text('فهمت'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('khatma-verse-1:1')));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(khatma), isNull);
      await tester.tap(find.byTooltip('طريقة حفظ مكان التوقف'));
      await settle(tester);
      expect(
        find.byKey(const ValueKey('khatma-double-tap-demo')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 1900));
      await capture(tester, 'khatma-double-tap-help');
      expect(c.lastRead(khatma), isNull);
      await tester.tap(find.text('فهمت'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('khatma-reader-options')));
      await settle(tester);
      await tester.drag(
        find.byKey(const ValueKey('khatma-font-options-list')),
        const Offset(220, 0),
      );
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('khatma-font-scheherazade')));
      await settle(tester);
      expect(find.text('خط القراءة: شهرزاد'), findsOneWidget);
      final surahSetting = find.byKey(const ValueKey('khatma-surah-names'));
      await tester.ensureVisible(surahSetting);
      await tester.tap(surahSetting);
      await tester.tap(find.byKey(const ValueKey('khatma-page-separators')));
      await settle(tester);
      await capture(tester, 'khatma-reader-options');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(
        find.byKey(const ValueKey('khatma-visible-surah')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('khatma-page-1')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('تنبيه'), findsOneWidget);
      await tester.tap(find.text('العودة'));
      await settle(tester);
      expect(reader, findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.tap(find.text('تأكيد الخروج'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.readPages(khatma), isEmpty);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-1')));
      await settle(tester);
      final last = find.byKey(const ValueKey('khatma-verse-1:7'));
      await tester.scrollUntilVisible(
        last,
        250,
        scrollable: find
            .descendant(of: reader, matching: find.byType(Scrollable))
            .first,
      );
      await settle(tester);
      await tester.tap(last);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(last);
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(khatma)?.key, '1:7');
      await capture(tester, 'khatma-reader-confirmed');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('تنبيه'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-2')));
      await settle(tester);
      expect(find.byKey(const ValueKey('khatma-verse-1:7')), findsNothing);
      final finishNext = find.byKey(const ValueKey('khatma-finish-next'));
      await tester.scrollUntilVisible(
        finishNext,
        300,
        scrollable: find
            .descendant(of: reader, matching: find.byType(Scrollable))
            .first,
      );
      await settle(tester);
      await tester.tap(finishNext);
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(khatma)?.key, '2:5');
      expect(find.byKey(const ValueKey('khatma-verse-2:6')), findsOneWidget);
      await tester.runAsync(() => c.resetKhatma(khatma));
      await settle(tester);
      final staleVerse = find.byKey(const ValueKey('khatma-verse-2:6'));
      await tester.tap(staleVerse);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(staleVerse);
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(c.khatmas.single), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'khatma pages stay within the portion and open its finish actions',
    (tester) async {
      khatma = khatma.copyWith(
        pagesPerDay: 1,
        endDate: progressDay(civilDate(c.day).add(const Duration(days: 603))),
      );
      await tester.runAsync(() => c.saveKhatma(khatma));
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byKey(const ValueKey('khatma-plan-day-2')));
      await settle(tester);
      await tester.tap(find.text('فهمت'));
      await settle(tester);

      final toggle = find.byKey(const ValueKey('khatma-toggle-mushaf'));
      final mushaf = find.byType(QuranMushaf);
      final save = find.byKey(const ValueKey('khatma-mushaf-save'));
      await tester.tap(toggle);
      await settle(tester);
      final page = tester.widget<QuranMushaf>(mushaf);
      expect((page.page, page.firstPage, page.lastPage), (2, 2, 2));
      final pages = tester.widget<PageView>(
        find.byKey(const ValueKey('quran-mushaf-pages')),
      );
      expect(pages.childrenDelegate.estimatedChildCount, 1);
      expect(pages.controller?.initialPage, 0);
      expect(c.lastRead(khatma), isNull);

      await tester.tap(save);
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(khatma)?.key, '2:1');

      await tester.tap(find.byKey(const ValueKey('khatma-mushaf-finish')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('khatma-finish-next')));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(khatma)?.key, '2:5');
      expect(tester.widget<QuranMushaf>(mushaf).page, 3);

      await tester.tap(toggle);
      await settle(tester);
      expect(mushaf, findsNothing);
      expect(find.byKey(const ValueKey('khatma-verse-2:6')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'home journey reads real progress and opens habit route without changing card structure',
    (tester) async {
      await tester.runAsync(() async {
        await c.countHabit(habit.id);
        await c.confirmRead(khatma.id, repo.byKey['1:7']!);
      });
      await pump(tester, ProgressSection.habits, app: true);
      await tester.scrollUntilVisible(
        find.text('رحلتك اليوم'),
        450,
        scrollable: find.byType(Scrollable).first,
      );
      await settle(tester);
      expect(find.text('اليوم: 1 من 1'), findsOneWidget);
      await tester.ensureVisible(find.text('العادات'));
      await tester.tap(find.text('العادات'));
      await settle(tester);
      expect(find.byType(ProgressPage), findsOneWidget);
      expect(find.text('عاداتي'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'khatma goal, daily pages and reminder controls fit an enlarged phone and preserve progress',
    (tester) async {
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byTooltip('الهدف'));
      await settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('khatma-goal-10')));
      await tester.tap(find.byKey(const ValueKey('khatma-goal-10')));
      await settle(tester);
      await capture(tester, 'khatma-goal');
      await tester.ensureVisible(
        find.byKey(const ValueKey('khatma-pages-plus')),
      );
      await tester.tap(find.byKey(const ValueKey('khatma-pages-plus')));
      await settle(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('khatma-save-goal')),
      );
      await tester.tap(find.byKey(const ValueKey('khatma-save-goal')));
      await settle(tester);
      await tester.runAsync(c.refresh);
      final edited = c.khatmas.single;
      expect(edited.pagesPerDay, 61);
      expect(edited.activeEpoch, khatma.activeEpoch);
      expect(c.readPages(edited), isEmpty);
      await capture(tester, 'khatma-portions');
      await tester.tap(find.byTooltip('تذكير الختمة'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('khatma-reminder-enabled')));
      await settle(tester);
      await capture(tester, 'khatma-reminder');
      await tester.ensureVisible(
        find.byKey(const ValueKey('khatma-reminder-day-2')),
      );
      await tester.tap(find.byKey(const ValueKey('khatma-reminder-day-2')));
      await settle(tester);
      await tester.ensureVisible(
        find.byKey(const ValueKey('khatma-save-reminder')),
      );
      await tester.tap(find.byKey(const ValueKey('khatma-save-reminder')));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.khatmas.single.reminderMinutes, 1260);
      expect(c.khatmas.single.reminderWeekdays, isNot(contains(2)));
      expect(c.khatmas.single.pagesPerDay, 61);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      await pump(tester, ProgressSection.statistics);
      await tester.tap(find.text('الأذكار'));
      await settle(tester);
      expect(find.text('تفاصيل الأذكار'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'khatma reminder opens the current unread portion without recording reading',
    (tester) async {
      await tester.runAsync(() async {
        await c.saveKhatma(c.replanKhatma(khatma, c.day, pagesPerDay: 1));
        await c.confirmRead(khatma.id, repo.byKey['1:7']!);
      });
      await pump(tester, ProgressSection.khatma, openCurrentPortion: true);
      await settle(tester);
      expect(find.byKey(const ValueKey('khatma-reader')), findsOneWidget);
      expect(find.byKey(const ValueKey('khatma-verse-2:1')), findsOneWidget);
      expect(find.byKey(const ValueKey('khatma-verse-1:1')), findsNothing);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(c.khatmas.single)?.key, '1:7');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'khatma downloads use the selected reciter and queue only selected surahs',
    (tester) async {
      await tester.runAsync(() => quran.audio.initialize());
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.byTooltip('إدارة التحميلات'));
      await settle(tester);
      expect(find.text('القارئ الحالي'), findsOneWidget);
      expect(
        find.text(quran.audio.selection(verse: true).name),
        findsOneWidget,
      );
      expect(find.text('لم يتم تحديد أي سورة'), findsOneWidget);
      final first = find.byType(Checkbox).first;
      await tester.scrollUntilVisible(
        first,
        220,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(first);
      await settle(tester);
      await tester.scrollUntilVisible(
        find.text('تحميل المحدد'),
        -220,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('تحميل المحدد'));
      await settle(tester);
      expect(quran.audio.downloads.entries.length, 7);
      expect(
        quran.audio.downloads.entries.values.every(
          (e) =>
              e.track.surah == 1 &&
              e.track.recitation == quran.audio.selectedVerse,
        ),
        isTrue,
      );
      await capture(tester, 'khatma-downloads');
      await tester.ensureVisible(find.byTooltip('تغيير القارئ'));
      await settle(tester);
      await tester.tap(find.byTooltip('تغيير القارئ'));
      await settle(tester);
      expect(find.text('اختيار القارئ'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'switching account closes private habit editor and its confirmation dialog',
    (tester) async {
      await pump(tester, ProgressSection.habits);
      await tester.ensureVisible(find.byTooltip('تعديل العادة'));
      await settle(tester);
      await tester.tap(find.byTooltip('تعديل العادة'));
      await settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('habit-title')),
        'اسم خاص لم يحفظ',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester);
      await tester.ensureVisible(find.text('حذف العادة'));
      await settle(tester);
      await tester.tap(find.text('حذف العادة'));
      await settle(tester);
      expect(find.text('حذف العادة؟'), findsOneWidget);
      quran.account.profile = {'id': 7};
      activity.changed('account.7');
      await settle(tester);
      expect(find.text('حذف العادة؟'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('اسم خاص لم يحفظ'), findsNothing);
      expect(find.text(habit.title), findsNothing);
      final values = await tester.runAsync(() => store.entities('account.7'));
      expect(values, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
