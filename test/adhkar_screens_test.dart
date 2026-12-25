import 'support/completed_section_guides.dart';
import 'package:haq_app/features/adhkar/data/adhkar_preferences.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/core/device/haq_vibration.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/app_loading.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/core/localization/religious_translation_library.dart';
import 'package:haq_app/main.dart';
import 'package:haq_app/settings_pages.dart';
import 'package:haq_app/settings_pages.dart';
import 'package:haq_app/navigation/more_page.dart';
import 'package:haq_app/navigation/feature_routes.dart';
import 'package:haq_app/features/adhkar/data/adhkar_repository.dart';
import 'package:haq_app/features/adhkar/data/adhkar_session_controller.dart';
import 'package:haq_app/features/adhkar/data/personal_adhkar.dart';
import 'package:haq_app/features/adhkar/data/adhkar_volume_controls.dart';
import 'package:haq_app/features/admin/data/managed_app_content.dart';
import 'package:haq_app/features/adhkar/presentation/adhkar_host.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/religious_activity/data/activity_controller.dart';
import 'package:haq_app/features/religious_activity/data/activity_models.dart';
import 'package:haq_app/features/religious_activity/data/activity_store.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/visual_audit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late QuranRepository quranData;
  late AdhkarRepository source;
  late ReligiousCatalog catalog;
  late QuranController quran;
  late ReligiousController religious;
  late ReligiousActivityController activity;
  late ReligiousActivityStore store;
  late AppAppearance appearance;
  final host = GlobalKey<AdhkarSectionPageState>(), preview = GlobalKey();
  late ValueNotifier<bool> visible;
  setUpAll(() async {
    await loadVisualAuditFonts();
    quranData = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    // Exercise the actual bundled asset loader outside the widget fake clock.
    source = await AdhkarRepository.load(quranData);
    final imageStream = const AssetImage(
      'assets/navigation/more_header.webp',
    ).resolve(ImageConfiguration.empty);
    final ready = Completer<void>();
    final listener = ImageStreamListener((_, _) {
      if (!ready.isCompleted) ready.complete();
    }, onError: (Object e, StackTrace? s) => ready.completeError(e, s));
    imageStream.addListener(listener);
    await ready.future;
    imageStream.removeListener(listener);
    catalog = ReligiousCatalog.fromJson(
      jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    for (final (family, path) in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
      ('Tajawal', 'assets/fonts/Tajawal-Regular.ttf'),
      ('AmiriQuran', 'assets/fonts/AmiriQuran.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
    final icons = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
  });
  setUp(() async {
    visible = ValueNotifier(true);
    SharedPreferences.setMockInitialValues({...completedSectionGuides});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appearance = AppAppearance(prefs);
    quran = QuranController(initialRepository: quranData, preferences: prefs);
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
      initialAdhkarCatalog: source,
      activityFactory: () async => activity,
    );
    await religious.load();
  });
  tearDown(() async {
    visible.dispose();
    religious.dispose();
    quran.dispose();
    appearance.dispose();
    // ReligiousController disposes its lazy controller after the completed future.
    await Future<void>.delayed(Duration.zero);
    if (!activity.syncClient.disposed) activity.dispose();
    await store.close();
  });
  Future<void> pump(
    WidgetTester tester, {
    double width = 426,
    double scale = 1,
    ThemeMode mode = ThemeMode.light,
    bool fullApp = false,
    AppLocalization? localization,
    bool useInitialRepository = true,
  }) async {
    tester.view.physicalSize = visualSize(Size(width, 1100));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await appearance.setMode(mode);
    final screen = AppearanceScope(
      controller: appearance,
      child: RepaintBoundary(
        key: preview,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'QuranUI',
            brightness: mode == ThemeMode.dark
                ? Brightness.dark
                : Brightness.light,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF278B83),
              brightness: mode == ThemeMode.dark
                  ? Brightness.dark
                  : Brightness.light,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(visualScale(scale))),
            child: child!,
          ),
          home: fullApp
              ? HomePage(
                  onToggleTheme: () {},
                  quranController: quran,
                  religiousController: religious,
                )
              : Directionality(
                  textDirection: TextDirection.rtl,
                  child: Scaffold(
                    body: ValueListenableBuilder<bool>(
                      valueListenable: visible,
                      builder: (context, active, _) => AdhkarSectionPage(
                        key: host,
                        controller: religious,
                        onFeature: (_) {},
                        onExit: () {},
                        initialRepository: useInitialRepository ? source : null,
                        active: active,
                      ),
                    ),
                    bottomNavigationBar: NavigationBar(
                      selectedIndex: 2,
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          label: 'الرئيسية',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.menu_book_outlined),
                          label: 'القرآن',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.eco_outlined),
                          label: 'الأذكار',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.explore_outlined),
                          label: 'القبلة',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.more_horiz),
                          label: 'المزيد',
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
    await tester.pumpWidget(
      localization == null
          ? screen
          : LocalizationScope(controller: localization, child: screen),
    );
    await tester.pumpAndSettle();
  }

  Future<void> until(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      if (condition()) {
        await tester.pumpAndSettle();
        return;
      }
    }
    throw TestFailure('UI did not reach the expected state');
  }

  Future<void> tap(
    WidgetTester tester,
    Finder finder, {
    bool Function()? done,
  }) async {
    if (finder.evaluate().isEmpty &&
        find.byType(DraggableScrollableSheet).evaluate().isNotEmpty) {
      await tester.scrollUntilVisible(
        finder,
        240,
        scrollable: find
            .descendant(
              of: find.byType(ListView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await until(
      tester,
      done ??
          () => find
              .byWidgetPredicate(
                (widget) =>
                    widget is CircularProgressIndicator && widget.value == null,
              )
              .evaluate()
              .isEmpty,
    );
  }

  Future<void> openReadingActions(WidgetTester tester) async {
    await tap(tester, find.byKey(const ValueKey('adhkar-reader-overflow')));
    await tap(tester, find.text('خيارات الذكر'));
  }

  Future<void> openReaderDisplay(WidgetTester tester) async {
    await tap(tester, find.byKey(const ValueKey('adhkar-tools')));
    await tap(tester, find.byKey(const ValueKey('adhkar-settings-display')));
  }

  Future<void> searchIndex(WidgetTester tester, String query) async {
    await tap(tester, find.byKey(const ValueKey('adhkar-open-search')));
    await tester.enterText(find.byKey(const ValueKey('adhkar-search')), query);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    await prepareVisualAuditCapture(tester, preview);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    if (!visualAudit && !const bool.fromEnvironment('ADHKAR_PREVIEWS')) return;
    await tester.runAsync(() async {
      final boundary =
          preview.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5),
          folder = Directory(visualPath('build/adhkar-preview'));
      await folder.create(recursive: true);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '${folder.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await captureAuditContinuation(
      tester,
      preview,
      visualPath('build/adhkar-preview/$name.png'),
    );
  }

  Future<String> fixture() async {
    await PersonalAdhkar(
      activity,
    ).saveDhikr(text: 'ذكر شخصي للاختبار', target: '٣');
    return (await store.entities(
      'guest',
      kind: PersonalEntityKind.dhikr,
    )).single.key;
  }

  testWidgets('adhkar grid stays aligned when resume changes system padding', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 28, bottom: 24);
    addTearDown(tester.view.resetPadding);
    await pump(tester);
    final today = find.byKey(const ValueKey('adhkar-today'));
    final morning = find.byKey(const ValueKey('daily:morning'));
    await until(tester, () => morning.evaluate().isNotEmpty);
    double gap() =>
        tester.getTopLeft(morning).dy - tester.getBottomLeft(today).dy;
    final originalGap = gap();
    tester.view.padding = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(gap(), closeTo(originalGap, .01));
    expect(gap(), closeTo(14, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('managed adhkar stay loaded across resume rebuilds', (
    tester,
  ) async {
    religious.dispose();
    religious = ReligiousController(
      quran: quran,
      initialCatalog: catalog,
      activityFactory: () async => activity,
    );
    await tester.runAsync(religious.load);
    ManagedAppContent snapshot() => ManagedAppContent.parse(
      jsonEncode({
        'schema_version': 1,
        'adhkar': jsonDecode(
          File('assets/religious/adhkar.json').readAsStringSync(),
        ),
        'sakinah': [
          for (final id in [
            'calm',
            'peace',
            'gratitude',
            'repentance',
            'trust',
          ])
            {
              'id': id,
              'name': id,
              'tagline': id,
              'closing_dua': id,
              'closing_source': id,
              'verses': ['1:1'],
              'dhikr': <String>[],
            },
        ],
        'daily': [],
        'audio': [],
      }),
      quranData,
    );
    religious.managedContent = snapshot();
    await pump(tester, useInitialRepository: false);
    final morning = find.byKey(const ValueKey('daily:morning'));
    await until(tester, () => morning.evaluate().isNotEmpty);
    final loaded = host.currentState!.source;
    final position = tester.getTopLeft(morning);
    expect(identical(host.currentState!.source, loaded), isTrue);
    religious.reloadBackup();
    await tester.pump();
    expect(find.byType(AppLoadingSkeleton), findsNothing);
    expect(tester.getTopLeft(morning), position);
    await tester.pumpAndSettle();
    expect(identical(host.currentState!.source, loaded), isTrue);
    religious.managedContent = snapshot();
    final updated = host.currentState!.source;
    expect(identical(updated, loaded), isFalse);
    expect(identical(host.currentState!.source, updated), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'today shortcuts share one row and settings open directly ${theme.name}',
      (tester) async {
        await pump(tester, width: 320, scale: 1.3, mode: theme);
        final today = find.byKey(const ValueKey('adhkar-today'));
        await until(tester, () => today.evaluate().isNotEmpty);
        expect(find.text('أذكار اليوم'), findsOneWidget);
        final shortcuts = [
          for (final group in ['morning', 'evening', 'sleep'])
            find.byKey(ValueKey('today-daily:$group')),
        ];
        final y = tester.getTopLeft(shortcuts.first).dy;
        for (final shortcut in shortcuts) {
          expect(tester.getTopLeft(shortcut).dy, y);
          expect(tester.getRect(shortcut).right, lessThanOrEqualTo(320));
        }
        expect(
          tester.getTopLeft(shortcuts[0]).dx,
          greaterThan(tester.getTopLeft(shortcuts[1]).dx),
        );
        expect(
          tester.getTopLeft(shortcuts[1]).dx,
          greaterThan(tester.getTopLeft(shortcuts[2]).dx),
        );
        expect(find.byKey(const ValueKey('adhkar-personal')), findsNothing);
        await capture(tester, 'today-index-narrow-${theme.name}');
        await tap(tester, find.byKey(const ValueKey('adhkar-index-settings')));
        expect(
          find.byKey(const ValueKey('adhkar-settings-smart')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('adhkar-settings-display')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('adhkar-settings-reminders')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('adhkar-search')), findsNothing);
        expect(find.byKey(const ValueKey('adhkar-mode-cards')), findsNothing);
        await capture(tester, 'index-settings-narrow-${theme.name}');
        await tap(
          tester,
          find.byKey(const ValueKey('adhkar-settings-display')),
        );
        expect(find.byKey(const ValueKey('adhkar-mode-cards')), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('adhkar-setting-every')));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(tester, shortcuts.first);
        await until(
          tester,
          () =>
              find.byKey(const ValueKey('adhkar-tools')).evaluate().isNotEmpty,
        );
        await openReaderDisplay(tester);
        expect(find.text('عرض الأذكار وطريقة القراءة'), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);
        expect(find.byKey(const ValueKey('adhkar-mode-cards')), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('adhkar-setting-every')));
        expect(
          tester
              .widget<SwitchListTile>(
                find.byKey(const ValueKey('adhkar-setting-every')),
              )
              .value,
          isFalse,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'the adhkar gear sends smart and scheduled reminders to separate settings',
    (tester) async {
      await pump(tester, fullApp: true);
      await tap(tester, find.widgetWithText(NavigationDestination, 'الأذكار'));
      final gear = find.byKey(const ValueKey('adhkar-index-settings'));
      for (final (id, kind) in [
        ('smart', SettingKind.notifications),
        ('reminders', SettingKind.reminders),
      ]) {
        await tap(tester, gear);
        await tap(tester, find.byKey(ValueKey('adhkar-settings-$id')));
        final detail = find.byType(SettingsDetailPage);
        await until(tester, () => detail.evaluate().isNotEmpty);
        expect(tester.widget<SettingsDetailPage>(detail).kind, kind);
        expect(find.byKey(ValueKey('adhkar-settings-$id')), findsNothing);
        await tester.binding.handlePopRoute();
        await until(tester, () => gear.hitTestable().evaluate().isNotEmpty);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reader adds a personal dhikr to the active group and exposes edit and reorder',
    (tester) async {
      await pump(tester, width: 320, scale: 1.3);
      unawaitedForTest(host.currentState!.openGroup('daily:morning'));
      final add = find.byKey(const ValueKey('adhkar-reader-add'));
      final settings = find.byKey(const ValueKey('adhkar-tools'));
      final menu = find.byKey(const ValueKey('adhkar-reader-overflow'));
      await until(tester, () => add.evaluate().isNotEmpty);
      expect(tester.getCenter(add).dx, lessThan(tester.getCenter(settings).dx));
      expect(
        tester.getCenter(settings).dx,
        lessThan(tester.getCenter(menu).dx),
      );
      await capture(tester, 'reader-toolbar-narrow');

      await tap(tester, add);
      const added = 'ذكر مضاف إلى الصباح';
      await tester.enterText(find.byKey(const ValueKey('dhikr-text')), added);
      await tap(
        tester,
        find.byKey(const ValueKey('save-dhikr')),
        done: () => find.byKey(const ValueKey('save-dhikr')).evaluate().isEmpty,
      );
      await until(tester, () => add.hitTestable().evaluate().isNotEmpty);
      final library = await source.library(store, activity.scope);
      final group = library.groups.singleWhere(
        (group) => group.id == 'daily:morning',
      );
      expect(library.entries[group.itemIds.last]!.text, added);

      await tap(tester, menu);
      await tap(tester, find.text('وضع التعديل'));
      await tap(tester, find.text(added));
      expect(find.text('تعديل الذكر'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, menu);
      await tap(tester, find.text('ترتيب الأذكار'));
      expect(find.byType(ReorderableListView), findsOneWidget);
      expect(find.byKey(const ValueKey('group-title')), findsNothing);
      final first = find.byKey(ValueKey(group.itemIds[0]));
      final second = find.byKey(ValueKey(group.itemIds[1]));
      final drag = find.descendant(
        of: first,
        matching: find.byType(ReorderableDragStartListener),
      );
      await tester.drag(
        drag,
        Offset(
          0,
          tester.getBottomLeft(second).dy - tester.getCenter(drag).dy + 8,
        ),
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.byKey(const ValueKey('save-group')),
        done: () => find.byKey(const ValueKey('save-group')).evaluate().isEmpty,
      );
      final reordered = await source.library(store, activity.scope);
      final savedOrder = reordered.groups
          .singleWhere((group) => group.id == 'daily:morning')
          .itemIds;
      expect(savedOrder.first, group.itemIds[1]);
      expect(savedOrder, unorderedEquals(group.itemIds));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('adhkar header uses less image height at normal text size', (
    tester,
  ) async {
    await pump(tester);
    final header = find.byKey(const ValueKey('adhkar-index-header'));
    expect(tester.getSize(header).height, lessThan(154));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'text taps count immediately, long press selects, and the exact target advances automatically',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final vibration = <MethodCall>[];
      messenger.setMockMethodCallHandler(HaqVibration.channel, (call) async {
        vibration.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(HaqVibration.channel, null),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final id = await fixture();
      await PersonalAdhkar(activity).saveDhikr(text: 'ذكر ثان', target: '٢');
      await pump(tester, width: 320, scale: 1.2);
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      final text = find.byKey(ValueKey('dhikr-full-text-$id'));
      await until(tester, () => text.evaluate().isNotEmpty);
      final counter = find.byKey(ValueKey('count-$id'));
      expect(find.byKey(const ValueKey('adhkar-mode-list')), findsNothing);
      expect(find.byKey(const ValueKey('adhkar-reader-share')), findsOneWidget);
      await tester.tap(text);
      await tester.pump();
      expect(
        find.descendant(of: counter, matching: find.text('2')),
        findsOneWidget,
      );
      await until(
        tester,
        () => find
            .descendant(of: counter, matching: find.text('2'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.longPress(text);
      expect(vibration, isEmpty); // Per-press feedback is disabled by default.
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      expect(
        find.descendant(of: counter, matching: find.text('2')),
        findsOneWidget,
      );
      final surface = find.byKey(ValueKey('dhikr-reading-surface-$id'));
      await tester.tapAt(
        Offset(
          tester.getCenter(surface).dx,
          tester.getBottomLeft(surface).dy - 60,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      expect(
        find.descendant(of: counter, matching: find.text('2')),
        findsOneWidget,
      );
      await tester.tap(text);
      await tester.tap(text);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
      await until(tester, () => find.text('ذكر ثان').evaluate().isNotEmpty);
      expect(counter, findsNothing);
      final saved = await store.events('guest');
      expect(
        saved
            .where((e) => e.subjectId == id && e.kind == ActivityKind.count)
            .length,
        3,
      );
      expect(vibration, hasLength(1));
      expect(vibration.single.method, 'pulse');
      expect(vibration.single.arguments, {'strong': true, 'completion': true});
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'rapid page taps never select the nearest word on ${platform.name}',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await PersonalAdhkar(
          activity,
        ).saveDhikr(text: 'سبحان الله وبحمده', target: '١٠٠');
        final id = (await store.entities(
          'guest',
          kind: PersonalEntityKind.dhikr,
        )).single.key;
        await pump(tester, width: 320);
        unawaitedForTest(host.currentState!.openGroup('personal:all'));
        final text = find.byKey(ValueKey('dhikr-full-text-$id'));
        await until(tester, () => text.evaluate().isNotEmpty);
        final surface = find.byKey(ValueKey('dhikr-reading-surface-$id'));
        final blank = Offset(
          tester.getCenter(surface).dx,
          tester.getBottomLeft(surface).dy - 70,
        );
        void expectNoSelection() {
          final paragraphs = tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(SelectionArea),
              matching: find.byType(RichText),
            ),
          );
          for (final paragraph in paragraphs) {
            expect(
              paragraph.selections.where((selection) => !selection.isCollapsed),
              isEmpty,
            );
          }
          expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
        }

        await tester.tapAt(blank);
        await tester.pump(const Duration(milliseconds: 70));
        final second = await tester.startGesture(blank);
        await tester.pump(const Duration(milliseconds: 150));
        // Check while the second finger is still down: clearing on pointer-up
        // hides this regression from tests that inspect only the final frame.
        expectNoSelection();
        await second.up();
        await tester.pump(const Duration(milliseconds: 70));
        for (var i = 0; i < 4; i++) {
          await tester.tapAt(i.isEven ? blank : tester.getCenter(text));
          await tester.pump(const Duration(milliseconds: 60));
          expectNoSelection();
        }
        final counter = find.byKey(ValueKey('count-$id'));
        await until(
          tester,
          () => find
              .descendant(of: counter, matching: find.text('94'))
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpWidget(const SizedBox());
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets(
    'returning to a counted group offers continue or reset without losing history',
    (tester) async {
      final firstId = await fixture();
      await PersonalAdhkar(
        activity,
      ).saveDhikr(text: 'ذكر ثان للاستكمال', target: '٢');
      final library = await source.library(store, activity.scope);
      final group = library.groups.singleWhere((g) => g.id == 'personal:all');
      final saved = await AdhkarSessionController.open(
        activity: activity,
        group: group,
        library: library,
        catalogVersion: source.version,
      );
      saved.settings.confirmExit = false;
      await saved.saveSettings();
      await saved.count(firstId);
      await saved.select(1);
      final secondId = saved.current.id;
      await saved.count(secondId);
      final previousEpoch = saved.session.epoch, sessionId = saved.session.id;
      saved.dispose();
      await pump(tester, width: 320, scale: 1.3, mode: ThemeMode.dark);
      final prompt = find.byKey(const ValueKey('adhkar-resume-dialog'));
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      await until(tester, () => prompt.evaluate().isNotEmpty);
      expect(
        find.text('أنجزت 2 من 5. هل تريد المتابعة أم تصفير العدادات؟'),
        findsOneWidget,
      );
      await capture(tester, 'resume-progress-narrow-dark');
      // Dismissing the choice keeps the index and the original epoch.
      await tester.binding.handlePopRoute();
      await until(tester, () => prompt.evaluate().isEmpty);
      expect(find.byKey(const ValueKey('adhkar-reader-toolbar')), findsNothing);
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      await until(tester, () => prompt.evaluate().isNotEmpty);
      await tap(tester, find.byKey(const ValueKey('adhkar-resume-continue')));
      final secondCounter = find.byKey(ValueKey('count-$secondId'));
      await until(tester, () => secondCounter.evaluate().isNotEmpty);
      expect(
        find.descendant(of: secondCounter, matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        (await store.entities(
          'guest',
          kind: PersonalEntityKind.session,
        )).whereType<DhikrSession>().single.epoch,
        previousEpoch,
      );
      await tap(tester, find.byTooltip('العودة للأذكار'));
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      await until(tester, () => prompt.evaluate().isNotEmpty);
      await tap(tester, find.byKey(const ValueKey('adhkar-resume-reset')));
      final firstCounter = find.byKey(ValueKey('count-$firstId'));
      await until(tester, () => firstCounter.evaluate().isNotEmpty);
      expect(
        find.descendant(of: firstCounter, matching: find.text('3')),
        findsOneWidget,
      );
      final current = (await store.entities(
        'guest',
        kind: PersonalEntityKind.session,
      )).whereType<DhikrSession>().single;
      expect(current.epoch, isNot(previousEpoch));
      expect(await store.count('guest', sessionId, firstId, previousEpoch), 1);
      expect(await store.count('guest', sessionId, secondId, previousEpoch), 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a new day opens fresh without a previous-day resume prompt', (
    tester,
  ) async {
    await fixture();
    final library = await source.library(store, activity.scope);
    final group = library.groups.singleWhere((g) => g.id == 'personal:all');
    final yesterday = await AdhkarSessionController.open(
      activity: activity,
      group: group,
      library: library,
      catalogVersion: source.version,
      clock: () => DateTime.now().subtract(const Duration(days: 1)),
    );
    await yesterday.count(yesterday.current.id);
    yesterday.dispose();
    await pump(tester);
    unawaitedForTest(host.currentState!.openGroup('personal:all'));
    await until(
      tester,
      () => find
          .byKey(const ValueKey('adhkar-reader-toolbar'))
          .evaluate()
          .isNotEmpty,
    );
    expect(find.byKey(const ValueKey('adhkar-resume-dialog')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('evening resume matches the reference total of 184 repetitions', (
    tester,
  ) async {
    final library = await source.library(store, activity.scope);
    final group = library.groups.singleWhere((g) => g.id == 'daily:evening');
    final saved = await AdhkarSessionController.open(
      activity: activity,
      group: group,
      library: library,
      catalogVersion: source.version,
    );
    for (final item in saved.items.take(saved.items.length - 1)) {
      await saved.count(item.id, complete: true);
    }
    for (var n = 0; n < 10; n++) {
      await saved.count(saved.items.last.id);
    }
    saved.dispose();
    await pump(tester, width: 360);
    unawaitedForTest(host.currentState!.openGroup('daily:evening'));
    await until(
      tester,
      () => find
          .byKey(const ValueKey('adhkar-resume-dialog'))
          .evaluate()
          .isNotEmpty,
    );
    expect(
      find.text('أنجزت 94 من 184. هل تريد المتابعة أم تصفير العدادات؟'),
      findsOneWidget,
    );
    await capture(tester, 'resume-evening-light');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'changing account dismisses the resume prompt without resetting either account',
    (tester) async {
      await fixture();
      final library = await source.library(store, activity.scope);
      final group = library.groups.singleWhere((g) => g.id == 'personal:all');
      final saved = await AdhkarSessionController.open(
        activity: activity,
        group: group,
        library: library,
        catalogVersion: source.version,
      );
      await saved.count(saved.current.id);
      final epoch = saved.session.epoch;
      saved.dispose();
      await pump(tester);
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      final prompt = find.byKey(const ValueKey('adhkar-resume-dialog'));
      await until(tester, () => prompt.evaluate().isNotEmpty);
      quran.account.profile = {'id': 2};
      activity.changed('account.2');
      await until(tester, () => prompt.evaluate().isEmpty);
      expect(find.byKey(const ValueKey('adhkar-reader-toolbar')), findsNothing);
      expect(
        (await store.entities(
          'guest',
          kind: PersonalEntityKind.session,
        )).whereType<DhikrSession>().single.epoch,
        epoch,
      );
      expect(await store.entities('account.2'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'English text and reward share one page scroll with a pinned live counter',
    (tester) async {
      final display = AdhkarPreferences()..autoAdvance = false;
      await display.save(await SharedPreferences.getInstance(), 'guest');
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await tester.runAsync(
        () => ReligiousTranslationLibrary.shared.load('en', 'dhikr'),
      );
      await PersonalAdhkar(
        activity,
      ).saveGroup(title: 'Test', items: ['hisn-api-079', 'hisn-api-086']);
      final group = (await store.entities(
        'guest',
        kind: PersonalEntityKind.group,
      )).single;
      await pump(tester, width: 320, scale: 1.3, localization: localization);
      unawaitedForTest(host.currentState!.openGroup(group.key));
      final counter = find.byKey(const ValueKey('count-hisn-api-079'));
      await until(tester, () => counter.evaluate().isNotEmpty);
      expect(find.byType(SelectableText), findsNothing);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      final top = tester.getTopLeft(counter);
      final page = find.byKey(const ValueKey('dhikr-page-hisn-api-079'));
      await tester.drag(page, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(counter), top);
      expect(find.text('Virtue and reward'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('dhikr-benefit-hisn-api-079')),
        findsOneWidget,
      );
      await tester.tapAt(tester.getCenter(page));
      await tester.pump();
      expect(
        find.descendant(of: counter, matching: find.text('0')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await capture(tester, 'english-full-page-pinned-counter');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'English group search keeps canonical Arabic text and reading direction',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(tester, width: 320, scale: 1.3, localization: localization);
      expect(find.text('Muslim remembrances'), findsOneWidget);
      await searchIndex(tester, 'MORNING');
      await tester.pumpAndSettle();
      expect(find.text('Morning remembrances'), findsWidgets);
      expect(find.text('Evening remembrances'), findsNothing);
      final firstId = source.groups
          .firstWhere((group) => group.id == 'daily:morning')
          .itemIds
          .first;
      final original = source.items[firstId]!.text;
      unawaitedForTest(host.currentState!.openGroup('daily:morning'));
      await until(
        tester,
        () => find.byKey(ValueKey('count-$firstId')).evaluate().isNotEmpty,
      );
      expect(find.byKey(const ValueKey('adhkar-tools')), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(original).first).textDirection,
        TextDirection.rtl,
      );
      expect(source.items[firstId]!.text, original);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'English personal forms preserve Arabic text and group names through a language change and counting',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await pump(tester, width: 320, scale: 1.2, localization: localization);
      unawaitedForTest(host.currentState!.openPersonal());
      await until(
        tester,
        () => find
            .byKey(const ValueKey('add-personal-dhikr'))
            .evaluate()
            .isNotEmpty,
      );
      await tap(tester, find.byKey(const ValueKey('add-personal-dhikr')));
      const ownText = 'نص من إدخال المستخدم';
      await tester.enterText(find.byKey(const ValueKey('dhikr-text')), ownText);
      await tester.pump();
      final editor = find.descendant(
        of: find.byKey(const ValueKey('dhikr-text')),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(editor).textDirection,
        TextDirection.rtl,
      );
      await tester.enterText(find.byKey(const ValueKey('dhikr-target')), '٣');
      await tap(
        tester,
        find.byKey(const ValueKey('save-dhikr')),
        done: () => find.byKey(const ValueKey('save-dhikr')).evaluate().isEmpty,
      );
      expect(find.text(ownText), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('add-personal-group')));
      await tester.enterText(find.byKey(const ValueKey('group-title')), 'حفظ');
      await tap(
        tester,
        find.byKey(const ValueKey('save-group')),
        done: () => find.byKey(const ValueKey('save-group')).evaluate().isEmpty,
      );
      await tap(tester, find.widgetWithText(ChoiceChip, 'My groups'));
      expect(find.text('حفظ'), findsOneWidget);
      final personal = (await store.entities(
        activity.scope,
        kind: PersonalEntityKind.dhikr,
      )).whereType<PersonalDhikr>().single;
      expect(personal.text, ownText);
      expect(personal.target, 3);
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      final counter = find.byKey(ValueKey('count-${personal.key}'));
      await until(tester, () => counter.evaluate().isNotEmpty);
      await tap(tester, counter);
      final number = find
          .descendant(of: counter, matching: find.byType(Text))
          .first;
      expect(tester.widget<Text>(number).data, '2');
      final before = (await store.entities(
        activity.scope,
      )).map((entity) => entity.toJson()).toList();
      await localization.select('ar');
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(number).data, '2');
      expect(find.text(ownText), findsOneWidget);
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
    'morning card shows five completed entries outside the reader and survives reopening',
    (tester) async {
      final library = await source.library(store, activity.scope);
      final session = await AdhkarSessionController.open(
        activity: activity,
        group: library.groups.firstWhere((g) => g.id == 'daily:morning'),
        library: library,
        catalogVersion: source.version,
      );
      for (final item in session.items.take(5)) {
        await session.count(item.id, complete: true);
      }
      await session.flush();
      session.dispose();
      await pump(tester, width: 320, scale: 1.3);
      await until(
        tester,
        () => find
            .byKey(const ValueKey('progress-count-daily:morning'))
            .evaluate()
            .isNotEmpty,
      );
      final count = tester.widget<Text>(
        find.byKey(const ValueKey('progress-count-daily:morning')),
      );
      expect(count.data, startsWith('5 من 29 أذكار'));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('progress-bar-daily:morning')),
            )
            .value,
        greaterThan(0),
      );
      await capture(tester, 'index-five-completed');
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final daytime in [true, false]) {
    testWidgets(
      'home opens the matching daily reader ${daytime ? 'morning' : 'evening'}',
      (tester) async {
        appearance.dispose();
        appearance = AppAppearance(
          await SharedPreferences.getInstance(),
          clock: () => DateTime(2026, 10, 29, daytime ? 10 : 21),
        );
        await pump(tester, fullApp: true);
        final button = find.descendant(
          of: find.byType(DhikrCard),
          matching: find.text('عرض الأذكار'),
        );
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        final group = daytime ? 'daily:morning' : 'daily:evening';
        await until(
          tester,
          () =>
              find
                  .byKey(const ValueKey('adhkar-tools'))
                  .evaluate()
                  .isNotEmpty &&
              find.byType(AdhkarSectionPage).evaluate().isNotEmpty &&
              tester
                  .state<AdhkarSectionPageState>(find.byType(AdhkarSectionPage))
                  .navigator
                  .currentState!
                  .canPop(),
        );
        expect(find.byKey(const ValueKey('adhkar-tools')), findsOneWidget);
        final titleContext = tester.element(
          find.byKey(const ValueKey('adhkar-tools')),
        );
        expect(
          ModalRoute.of(titleContext)?.settings.name,
          '/adhkar/read/$group',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'a reminder surfaces its reader above an existing settings route',
    (tester) async {
      const reminders = MethodChannel('com.haqfoundation.haq_app/reminders');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reminders, (call) async {
            if (call.method == 'status') {
              return {
                'platform': 'android',
                'allowed': true,
                'exact': true,
                'fullScreen': true,
                'pending': 0,
              };
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(reminders, null),
      );
      await pump(tester, fullApp: true);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('المزيد'),
        ),
      );
      await tester.pumpAndSettle();
      tester
          .widget<MorePage>(find.byType(MorePage))
          .onFeature(AppFeature.settings);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsPage), findsOneWidget);
      tester.binding.channelBuffers.push(
        reminders.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('open', 'adhkar-morning'),
        ),
        (_) {},
      );
      await until(
        tester,
        () => find.byTooltip('العودة للأذكار').evaluate().isNotEmpty,
      );
      expect(find.byType(SettingsPage), findsNothing);
      expect(
        ModalRoute.of(
          tester.element(find.byKey(const ValueKey('adhkar-tools'))),
        )?.settings.name,
        '/adhkar/read/daily:morning',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  for (final kind in ['morning', 'evening', 'sleep']) {
    testWidgets('cold reminder opens the $kind reader directly', (
      tester,
    ) async {
      const reminders = MethodChannel('com.haqfoundation.haq_app/reminders');
      var delivered = false;
      final seen = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reminders, (call) async {
            seen.add(call.method);
            if (call.method == 'status') {
              return {
                'platform': 'android',
                'allowed': true,
                'exact': true,
                'fullScreen': true,
                'pending': 0,
              };
            }
            if (call.method == 'pendingOpen' && !delivered) {
              delivered = true;
              return 'adhkar-$kind';
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(reminders, null),
      );
      await pump(tester, fullApp: true);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(delivered, true, reason: 'Native calls: $seen');
      await until(
        tester,
        () => find.byTooltip('العودة للأذكار').evaluate().isNotEmpty,
      );
      expect(delivered, true);
      expect(
        ModalRoute.of(
          tester.element(find.byKey(const ValueKey('adhkar-tools'))),
        )?.settings.name,
        '/adhkar/read/daily:$kind',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('daily index and no-results ${mode.name}', (tester) async {
      await pump(tester, mode: mode);
      expect(find.byKey(const ValueKey('daily:morning')), findsOneWidget);
      await capture(tester, 'index-${mode.name}');
      await searchIndex(tester, 'عبارة غير موجودة');
      await tester.pumpAndSettle();
      expect(find.text('لا توجد مجموعات تطابق بحثك'), findsOneWidget);
      if (visualAudit) {
        await capture(tester, 'no-results-${mode.name}');
        await searchIndex(tester, '');
        await tester.pumpAndSettle();
        unawaitedForTest(host.currentState!.openGroup('daily:morning'));
        await until(
          tester,
          () => find
              .byKey(const ValueKey('count-azkari-000'))
              .evaluate()
              .isNotEmpty,
        );
        await capture(tester, 'morning-${mode.name}');
        await openReaderDisplay(tester);
        await tap(tester, find.byKey(const ValueKey('adhkar-mode-list')));
        await tap(tester, find.byKey(const ValueKey('adhkar-settings-close')));
        await capture(tester, 'morning-list-${mode.name}');
        await openReaderDisplay(tester);
        await until(
          tester,
          () => find
              .byKey(const ValueKey('adhkar-mode-focus'))
              .evaluate()
              .isNotEmpty,
        );
        await tap(tester, find.byKey(const ValueKey('adhkar-mode-focus')));
        await tap(tester, find.byKey(const ValueKey('adhkar-settings-close')));
        await until(
          tester,
          () =>
              find.byKey(const ValueKey('adhkar-tools')).evaluate().isNotEmpty,
        );
        await openReaderDisplay(tester);

        await capture(tester, 'display-${mode.name}');
      }
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('reader counter 3 to red zero, undo and exit ${mode.name}', (
      tester,
    ) async {
      final id = await fixture();
      await pump(tester, mode: mode);
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      final button = find.byKey(ValueKey('count-$id'));
      await until(tester, () => button.evaluate().isNotEmpty);
      await capture(tester, 'reader-3-${mode.name}');
      for (final value in [2, 1, 0]) {
        await tap(
          tester,
          button,
          done: () => find
              .descendant(of: button, matching: find.text('$value'))
              .evaluate()
              .isNotEmpty,
        );
        if (value == 0) {
          await until(
            tester,
            () => find.text('تقبّل الله منك').evaluate().isNotEmpty,
          );
          expect(find.textContaining('مدة الجلسة '), findsOneWidget);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
      }
      // The counter itself retains its completed color and cannot become negative.
      expect(
        tester.element(button).findAncestorWidgetOfExactType<Material>()!.color,
        const Color(0xFFB84949),
      );
      await tap(tester, button);
      expect(
        find.descendant(of: button, matching: find.text('0')),
        findsOneWidget,
      );
      await capture(tester, 'reader-0-${mode.name}');
      await openReadingActions(tester);
      await tap(
        tester,
        find.widgetWithText(ListTile, 'تراجع'),
        done: () => find
            .descendant(of: button, matching: find.text('1'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('مغادرة الأذكار؟'), findsOneWidget);
      expect(find.textContaining('مدة الجلسة '), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'مغادرة'));
      expect(
        find.byKey(const ValueKey('adhkar-index-settings')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'landscape morning reader shows the RTL endpoint and removes only the current group item',
    (tester) async {
      await pump(tester);
      tester.view.physicalSize = const Size(820, 420);
      await tester.pumpAndSettle();
      unawaitedForTest(host.currentState!.openGroup('daily:morning'));
      final toolbar = find.byKey(const ValueKey('adhkar-reader-toolbar'));
      await until(tester, () => toolbar.evaluate().isNotEmpty);
      final progress = find.byKey(const ValueKey('adhkar-group-progress'));
      final endpoint = find.byKey(const ValueKey('adhkar-progress-end'));
      expect(tester.getSize(progress).width, greaterThan(700));
      expect(
        tester.getCenter(endpoint).dx,
        lessThan(tester.getCenter(progress).dx),
      );

      final original = source.groups.firstWhere(
        (group) => group.id == 'daily:morning',
      );
      final first = original.itemIds.first;
      final next = original.itemIds[1];
      expect(find.byKey(ValueKey('count-$first')), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('adhkar-reader-overflow')));
      await tap(tester, find.text('إزالة من المجموعة'));
      await tap(tester, find.widgetWithText(FilledButton, 'إزالة'));
      await until(
        tester,
        () => find.byKey(ValueKey('count-$next')).evaluate().isNotEmpty,
      );
      final updated = await source.library(store, activity.scope);
      final morning = updated.groups.firstWhere(
        (group) => group.id == 'daily:morning',
      );
      expect(morning.itemIds, isNot(contains(first)));
      expect(morning.itemIds, hasLength(original.itemIds.length - 1));
      expect(updated.entries.containsKey(first), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'completion celebrates, supports undo and returns to the adhkar index',
    (tester) async {
      final id = await fixture();
      await pump(tester);
      unawaitedForTest(host.currentState!.openGroup('personal:all'));
      final count = find.byKey(ValueKey('count-$id'));
      final done = find.byKey(const ValueKey('adhkar-completion-done'));
      await until(tester, () => count.evaluate().isNotEmpty);
      for (var index = 0; index < 3; index++) {
        await tap(tester, count);
      }
      await until(tester, () => done.evaluate().isNotEmpty);
      expect(find.text('تقبّل الله منك'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsWidgets);
      await tap(tester, find.widgetWithText(TextButton, 'تراجع'));
      await until(
        tester,
        () => find
            .descendant(of: count, matching: find.text('1'))
            .evaluate()
            .isNotEmpty,
      );
      await tap(tester, count);
      await until(tester, () => done.evaluate().isNotEmpty);
      await tap(tester, done);
      await until(
        tester,
        () => find
            .byKey(const ValueKey('adhkar-index-settings'))
            .evaluate()
            .isNotEmpty,
      );
      expect(count, findsNothing);
      expect(find.text('مغادرة الأذكار؟'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'official dhikr text sharing and copying omit source metadata and text sharing carries Haq identity',
    (tester) async {
      final exported = <String>[];
      final copied = <String>[];
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(share, (call) async {
        if (call.method == 'share') {
          exported.add((call.arguments as Map)['text'] as String);
        }
        return 'com.whatsapp';
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(share, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      await pump(tester, width: 390, scale: 1);
      final group = source.groups.firstWhere((g) => g.id == 'daily:morning');
      final item = source.items[group.itemIds.first]!;
      unawaitedForTest(host.currentState!.openGroup(group.id));
      await until(
        tester,
        () => find.byKey(ValueKey('count-${item.id}')).evaluate().isNotEmpty,
      );
      await openReadingActions(tester);
      await tap(tester, find.text('نسخ النص'));
      expect(copied.single, item.text);
      await tap(tester, find.byKey(const ValueKey('adhkar-reader-share')));
      await tap(tester, find.text('مشاركة النص'));
      expect(exported.single, contains(item.text));
      expect(exported.single, contains('تطبيق حق'));
      expect(exported.single, isNot(contains('حصن المسلم')));
      expect(exported.single, isNot(contains(item.sourceUrl ?? 'https://')));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'personal editor normalizes digits; groups and empty group fit narrow enlarged RTL',
    (tester) async {
      await pump(tester, width: 320, scale: 1.2);
      unawaitedForTest(host.currentState!.openPersonal());
      await until(
        tester,
        () => find
            .byKey(const ValueKey('add-personal-dhikr'))
            .evaluate()
            .isNotEmpty,
      );
      await tap(tester, find.byKey(const ValueKey('add-personal-dhikr')));
      await tester.enterText(
        find.byKey(const ValueKey('dhikr-text')),
        'ذكر من إدخال المستخدم',
      );
      await tester.enterText(find.byKey(const ValueKey('dhikr-target')), '٣');
      await tap(
        tester,
        find.byKey(const ValueKey('save-dhikr')),
        done: () => find.byKey(const ValueKey('save-dhikr')).evaluate().isEmpty,
      );
      expect(find.text('ذكر من إدخال المستخدم'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('add-personal-group')));
      await tester.enterText(
        find.byKey(const ValueKey('group-title')),
        'مجموعة خالية',
      );
      await capture(tester, 'group-editor-narrow');
      await tap(
        tester,
        find.byKey(const ValueKey('save-group')),
        done: () => find.byKey(const ValueKey('save-group')).evaluate().isEmpty,
      );
      await tap(tester, find.widgetWithText(ChoiceChip, 'مجموعاتي'));
      expect(find.text('مجموعة خالية'), findsOneWidget);
      await tap(
        tester,
        find.text('مجموعة خالية'),
        done: () => find.text('هذه المجموعة خالية').evaluate().isNotEmpty,
      );
      await capture(tester, 'empty-group-narrow');
      await tap(tester, find.widgetWithText(FilledButton, 'إضافة ذكر'));
      await tap(tester, find.byType(CheckboxListTile).first);
      await tap(
        tester,
        find.byKey(const ValueKey('save-group')),
        done: () => find
            .byKey(const ValueKey('count-hisn-api-075'))
            .evaluate()
            .isNotEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'official reader modes, long titles and maximum font fit narrow enlarged RTL',
    (tester) async {
      await quran.preferences!.setString(
        'adhkar.display.v1.guest',
        jsonEncode({'size': 42, 'confirm_exit': false}),
      );
      await pump(tester, width: 320, scale: 1.2, mode: ThemeMode.dark);
      unawaitedForTest(host.currentState!.openGroup('daily:morning'));
      await until(
        tester,
        () => find
            .byKey(const ValueKey('count-azkari-000'))
            .evaluate()
            .isNotEmpty,
      );
      await capture(tester, 'official-reader-narrow-dark');
      await openReaderDisplay(tester);
      await tap(tester, find.byKey(const ValueKey('adhkar-mode-list')));
      await tap(tester, find.byKey(const ValueKey('adhkar-settings-close')));
      expect(find.byKey(const ValueKey('count-azkari-000')), findsOneWidget);
      await openReaderDisplay(tester);
      await until(
        tester,
        () => find
            .byKey(const ValueKey('adhkar-mode-focus'))
            .evaluate()
            .isNotEmpty,
      );
      await tap(tester, find.byKey(const ValueKey('adhkar-mode-focus')));
      await tap(tester, find.byKey(const ValueKey('adhkar-settings-close')));
      await until(
        tester,
        () => find.byKey(const ValueKey('adhkar-tools')).evaluate().isNotEmpty,
      );
      await openReaderDisplay(tester);

      expect(find.text('عرض الأذكار وطريقة القراءة'), findsOneWidget);
      await capture(tester, 'settings-narrow-dark');
      await tap(tester, find.byKey(const ValueKey('adhkar-settings-close')));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('adhkar-index-settings')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('volume bridge counts only in visible resumed focus route', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger,
        calls = <bool>[];
    messenger.setMockMethodCallHandler(AdhkarVolumeControls.channel, (
      call,
    ) async {
      calls.add(call.arguments as bool);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        AdhkarVolumeControls.channel,
        null,
      ),
    );
    final id = await fixture();
    await quran.preferences!.setString(
      'adhkar.display.v1.guest',
      jsonEncode({'mode': 'focus', 'volume_keys': true, 'confirm_exit': false}),
    );
    await pump(tester);
    unawaitedForTest(host.currentState!.openGroup('personal:all'));
    final counter = find.byKey(ValueKey('count-$id'));
    await until(tester, () => counter.evaluate().isNotEmpty);
    expect(calls.last, isTrue);
    await messenger.handlePlatformMessage(
      AdhkarVolumeControls.channel.name,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('count')),
      null,
    );
    await until(
      tester,
      () => find
          .descendant(of: counter, matching: find.text('2'))
          .evaluate()
          .isNotEmpty,
    );
    visible.value = false;
    await tester.pumpAndSettle();
    expect(calls.last, isFalse);
    visible.value = true;
    await tester.pumpAndSettle();
    expect(calls.last, isTrue);
    unawaitedForTest(host.currentState!.openPersonal());
    await until(
      tester,
      () => find
          .byKey(const ValueKey('add-personal-dhikr'))
          .evaluate()
          .isNotEmpty,
    );
    expect(calls.last, isFalse);
    await tap(tester, find.byTooltip('العودة للأذكار'));
    expect(calls.last, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(calls.last, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls.last, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('switching account removes private reader and editor routes', (
    tester,
  ) async {
    final id = await fixture();
    await pump(tester);
    unawaitedForTest(host.currentState!.openGroup('personal:all'));
    await until(
      tester,
      () => find.byKey(ValueKey('count-$id')).evaluate().isNotEmpty,
    );
    expect(find.text('ذكر شخصي للاختبار'), findsOneWidget);
    quran.account.profile = {'id': 2};
    activity.changed('account.2');
    await until(
      tester,
      () => find
          .byKey(const ValueKey('adhkar-index-settings'))
          .evaluate()
          .isNotEmpty,
    );
    expect(find.text('ذكر شخصي للاختبار'), findsNothing);
    final records = await tester.runAsync(() => store.entities('account.2'));
    expect(records, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'main app back confirms reader exit and More opens personal management',
    (tester) async {
      final id = await fixture();
      await pump(tester, fullApp: true);
      await tap(tester, find.widgetWithText(NavigationDestination, 'الأذكار'));
      final section = tester.state<AdhkarSectionPageState>(
        find.byType(AdhkarSectionPage),
      );
      unawaitedForTest(section.openGroup('personal:all'));
      await until(
        tester,
        () => find.byKey(ValueKey('count-$id')).evaluate().isNotEmpty,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('مغادرة الأذكار؟'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tap(tester, find.widgetWithText(TextButton, 'إلغاء'));
      expect(find.byKey(ValueKey('count-$id')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.widgetWithText(FilledButton, 'مغادرة'));
      expect(
        find.byKey(const ValueKey('adhkar-index-settings')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      await tap(tester, find.widgetWithText(NavigationDestination, 'المزيد'));
      await tester.drag(
        find.byKey(const PageStorageKey('more-directory')),
        const Offset(0, -450),
      );
      await tester.pumpAndSettle();
      final personalEntry = find.byKey(
        const ValueKey('feature-personalAdhkar'),
      );
      await Scrollable.ensureVisible(
        tester.element(personalEntry),
        alignment: .4,
      );
      await tester.pumpAndSettle();
      await tester.tap(personalEntry);
      await until(
        tester,
        () => find
            .byKey(const ValueKey('add-personal-dhikr'))
            .evaluate()
            .isNotEmpty,
      );
      expect(find.text('ذكر شخصي للاختبار'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

// Navigation futures complete only after the route is popped; the assertions
// below drive the route while it is open.
void unawaitedForTest(Future<void> value) {
  value.catchError((Object error) {
    throw error;
  });
}
