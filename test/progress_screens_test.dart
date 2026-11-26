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
import 'package:haq_app/features/quran/data/quran_repository.dart';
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
      'assets/navigation/more_header.png',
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
    quran = QuranController(initialRepository: repo, preferences: prefs);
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
                home: ProgressPage(controller: religious, section: section),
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
    'English khatma form stores the Arabic plan name and selected duration without marking pages read',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(tester, ProgressSection.khatma, localization: localization);
      await tester.tap(find.text('Create a new khatma'));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).first, 'حفظ');
      await tester.ensureVisible(find.text('Ten days'));
      await settle(tester);
      await tester.tap(find.text('Ten days'));
      await settle(tester);
      await tester.ensureVisible(find.text('Save plan'));
      await settle(tester);
      await tester.tap(find.text('Save plan'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      final created = c.khatmas.singleWhere((value) => value.title == 'حفظ');
      expect(khatmaPlan(created).length, 10);
      expect(c.readPages(created), isEmpty);
      await tester.ensureVisible(find.text('حفظ'));
      await settle(tester);
      await tester.tap(find.text('حفظ'));
      await settle(tester);
      expect(find.text('حفظ'), findsOneWidget);
      expect(find.text('Current khatma'), findsOneWidget);
      expect(find.textContaining('of 604 pages'), findsOneWidget);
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
    'reader exit does not count a page and explicit last ayah confirmation survives return',
    (tester) async {
      quran.setMode(QuranReadingMode.pages);
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.text(khatma.title));
      await settle(tester);
      await tester.ensureVisible(find.byTooltip('متابعة وردي'));
      await tester.tap(find.byTooltip('متابعة وردي'));
      await settle(tester);
      final reader = find.byKey(const ValueKey('khatma-reader'));
      expect(reader, findsOneWidget);
      expect(
        tester.getRect(reader),
        tester.getRect(find.byType(Scaffold).last),
      );
      await tester.tap(find.byKey(const ValueKey('khatma-reading-actions')));
      await settle(tester);
      await tester.tap(find.text('تكبير السورة'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('قبل مغادرة الورد'), findsNothing);
      expect(reader, findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('قبل مغادرة الورد'), findsOneWidget);
      await tester.tap(find.text('تأكيد'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.readPages(khatma), isEmpty);
      await tester.ensureVisible(find.byTooltip('متابعة وردي'));
      await tester.tap(find.byTooltip('متابعة وردي'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('khatma-reading-actions')));
      await settle(tester);
      await tester.tap(find.text('تحديد آخر آية قرأتها'));
      await settle(tester);
      expect(find.text('قرأت حتى هذه الآية؟'), findsOneWidget);
      await tester.tap(find.text('تأكيد'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(c.lastRead(khatma), isNotNull);
      await capture(tester, 'khatma-reader-confirmed');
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
    'new khatma form, plan editing and statistics detail remain usable on enlarged phone',
    (tester) async {
      await pump(tester, ProgressSection.khatma);
      await tester.tap(find.text('إنشاء ختمة جديدة'));
      await settle(tester);
      await tester.enterText(
        find.byType(TextFormField).first,
        'ختمة عشرة أيام',
      );
      await tester.ensureVisible(find.text('عشرة أيام'));
      await settle(tester);
      await tester.tap(find.text('عشرة أيام'));
      await settle(tester);
      await capture(tester, 'khatma-create');
      await tester.ensureVisible(find.text('حفظ الخطة'));
      await settle(tester);
      await tester.tap(find.text('حفظ الخطة'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      final created = c.khatmas
          .where((k) => k.title == 'ختمة عشرة أيام')
          .single;
      expect(khatmaPlan(created).length, 10);
      await tester.ensureVisible(find.text(created.title));
      await settle(tester);
      await tester.tap(find.text(created.title));
      await settle(tester);
      await capture(tester, 'khatma-details');
      final header = tester.getRect(
        find.byKey(const ValueKey('progress-header')),
      );
      final back = tester.getRect(find.byTooltip('رجوع').last);
      final edit = tester.getRect(find.byTooltip('تعديل الخطة'));
      final reminder = tester.getRect(find.byTooltip('موعد التذكير'));
      final summary = tester.getRect(
        find.byKey(const ValueKey('khatma-progress-summary')),
      );
      final resume = tester.getRect(find.byTooltip('متابعة وردي'));
      expect(edit.top, closeTo(back.top, .1));
      expect(reminder.top, closeTo(back.top, .1));
      expect(edit.left, greaterThanOrEqualTo(back.right));
      expect(reminder.left, greaterThanOrEqualTo(edit.right));
      expect(reminder.bottom, lessThanOrEqualTo(header.bottom));
      expect(summary.top - header.bottom, closeTo(16, .1));
      expect(resume.center.dx, lessThan(summary.center.dx));
      expect(resume.bottom, lessThanOrEqualTo(summary.bottom));
      await tester.ensureVisible(find.byTooltip('تعديل الخطة'));
      await tester.tap(find.byTooltip('تعديل الخطة'));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).last, '١٥');
      await tester.ensureVisible(find.text('حفظ الخطة'));
      await settle(tester);
      await tester.tap(find.text('حفظ الخطة'));
      await settle(tester);
      await tester.runAsync(c.refresh);
      expect(
        khatmaPlan(c.khatmas.where((k) => k.id == created.id).single).length,
        15,
      );
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
      await pump(tester, ProgressSection.statistics);
      await tester.tap(find.text('الأذكار'));
      await settle(tester);
      expect(find.text('تفاصيل الأذكار'), findsOneWidget);
      expect(find.textContaining('أذكار الصباح: 0'), findsOneWidget);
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
