import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/core/device/haq_vibration.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/core/localization/religious_translation_library.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/religious_activity/data/activity_controller.dart';
import 'package:haq_app/features/religious_activity/data/activity_store.dart';
import 'package:haq_app/features/religious_activity/data/activity_models.dart';
import 'package:haq_app/features/tasbih/data/tasbih_controller.dart';
import 'package:haq_app/features/tasbih/presentation/tasbih_page.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'tasbih_test.dart' show FakeSpeech;
import 'support/visual_audit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late QuranRepository repository;
  late QuranController quran;
  late ReligiousActivityStore store;
  late ReligiousActivityController activity;
  late TasbihController counter;
  late FakeSpeech speech;
  final boundary = GlobalKey();
  setUpAll(() async {
    await loadVisualAuditFonts();
    await Future.wait([
      for (final locale in ['en', 'tr'])
        ReligiousTranslationLibrary.shared.load(locale, 'dhikr'),
    ]);
    repository = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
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
    for (final (family, path) in [
      ('QuranUI', 'assets/fonts/Cairo.ttf'),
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
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    quran = QuranController(
      initialRepository: repository,
      preferences: await SharedPreferences.getInstance(),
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
    counter = await TasbihController.open(
      activity,
      (await TasbihController.library(activity)).first,
    );
    speech = FakeSpeech();
  });
  tearDown(() async {
    if (!activity.syncClient.disposed) activity.dispose();
    quran.dispose();
    await store.close();
  });
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    bool dark = false,
    double width = 426,
    AppLocalization? localization,
  }) async {
    tester.view.physicalSize = visualSize(Size(width, 1100));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final screen = RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          fontFamily: 'QuranUI',
          brightness: dark ? Brightness.dark : Brightness.light,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2A8C82),
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(visualScale(width == 320 ? 1.2 : 1)),
          ),
          child: Directionality(
            textDirection:
                localization?.language.direction ?? TextDirection.rtl,
            child: child!,
          ),
        ),
        home: TasbihReaderPage(
          counter: counter,
          routes: RouteObserver<ModalRoute<dynamic>>(),
          speech: speech,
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
    await prepareVisualAuditCapture(tester, boundary);
    await tester.pump();
    await tester.runAsync(() async {
      final node =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await node.toImage();
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final file = File(visualPath('build/tasbih-preview/$name.png'));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  testWidgets(
    'translated built-in counter keeps stored Arabic, personal notes and counts across locales',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      final original = counter.definition.text;
      await pump(tester, width: 320, localization: localization);
      expect(
        find.text('How perfect Allah is and I praise Him.'),
        findsOneWidget,
      );
      expect(counter.definition.text, original);
      expect(
        tester
            .widget<Text>(find.text('How perfect Allah is and I praise Him.'))
            .textDirection,
        TextDirection.ltr,
      );
      await localization.select('tr');
      await settle(tester);
      expect(
        find.text(
          "Allah'a hamd ederek O'nu tüm noksanlıklardan tenzih ederim.",
        ),
        findsOneWidget,
      );
      expect(counter.definition.text, original);
      await localization.select('en');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tasbih-face')));
      await settle(tester);
      expect(counter.total, 1);
      await tester.tap(find.byKey(const ValueKey('tasbih-more')));
      await settle(tester);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      const personal = 'ذكري الشخصي {count}';
      const note = 'ملاحظتي العربية';
      await tester.enterText(find.byType(TextFormField).first, personal);
      await tester.enterText(find.byType(TextFormField).at(1), note);
      await tester.enterText(find.byType(TextFormField).last, '٢٥');
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(counter.definition.text, personal);
      expect(counter.definition.benefit, note);
      expect(counter.definition.goal, 25);
      expect(counter.total, 1);
      final before = (await store.entities(
        activity.scope,
      )).map((entity) => entity.toJson()).toList();
      await localization.select('ar');
      await settle(tester);
      expect(counter.definition.text, personal);
      expect(counter.definition.benefit, note);
      expect(counter.total, 1);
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

  for (final dark in [false, true]) {
    testWidgets(
      'six styles preserve live counter and render ${dark ? 'dark' : 'light'} without overflow',
      (tester) async {
        await pump(tester, dark: dark);
        for (var i = 0; i < 44; i++) {
          unawaited(counter.increment());
          await settle(tester);
        }
        for (final style in TasbihStyle.values) {
          unawaited(counter.style(style));
          await settle(tester);
          expect(find.text('11'), findsOneWidget);
          expect(counter.total, 44);
          await capture(tester, '${style.name}-${dark ? 'dark' : 'light'}');
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'toolbar stays above the counter and voice controls stay below it',
    (tester) async {
      await pump(tester, width: 320);
      final toolbar = find.byKey(const ValueKey('tasbih-toolbar'));
      final face = find.byKey(const ValueKey('tasbih-face'));
      expect(
        tester.getBottomRight(toolbar).dy,
        lessThan(tester.getTopLeft(face).dy),
      );
      for (final label in ['الشكل', 'الإعدادات', 'تصفير الحالي']) {
        expect(
          find.descendant(of: toolbar, matching: find.byTooltip(label)),
          findsOneWidget,
        );
      }
      final mic = find.byKey(const ValueKey('tasbih-mic'));
      await tester.ensureVisible(mic);
      expect(
        tester.getTopLeft(mic).dy,
        greaterThan(tester.getBottomRight(face).dy),
      );
      final toolbarTop = tester.getTopLeft(toolbar).dy;
      expect(toolbarTop, greaterThanOrEqualTo(0));
      expect(tester.getBottomRight(toolbar).dy, lessThan(80));
      await tester.tap(find.byTooltip('الإعدادات'));
      await settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('the bead counter shows progress and fills at the goal', (
    tester,
  ) async {
    for (var i = 0; i < 32; i++) {
      await tester.runAsync(counter.increment);
    }
    await pump(tester, width: 320);
    final face = find.byKey(const ValueKey('tasbih-face'));
    final ring = find.descendant(
      of: face,
      matching: find.byType(CircularProgressIndicator),
    );
    double? progress() => tester.widget<CircularProgressIndicator>(ring).value;
    expect(ring, findsNothing);
    final shapePicker = find.byIcon(Icons.palette_outlined);
    await tester.tap(shapePicker);
    await settle(tester);
    final moving = find.byKey(const ValueKey('style-movingBeads'));
    await tester.ensureVisible(moving);
    await tester.tap(moving);
    await settle(tester);
    expect(counter.definition.style, TasbihStyle.circular);
    expect(progress(), closeTo(32 / 33, .0001));
    await tester.tap(face);
    await settle(tester);
    expect(counter.rounds, 1);
    expect(progress(), 1);
    await tester.tap(face);
    await settle(tester);
    expect(progress(), closeTo(1 / 33, .0001));
    await tester.tap(shapePicker);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('style-circular')));
    await settle(tester);
    expect(ring, findsNothing);
    expect(counter.current, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'touch, long press undo, swipes and buttons update exactly once at narrow width',
    (tester) async {
      await pump(tester, width: 320);
      await tester.tap(find.byKey(const ValueKey('tasbih-face')));
      await settle(tester);
      expect(counter.total, 1);
      await tester.longPress(find.byKey(const ValueKey('tasbih-face')));
      await settle(tester);
      expect(counter.total, 0);
      unawaited(counter.style(TasbihStyle.horizontal));
      await settle(tester);
      await tester.fling(
        find.byKey(const ValueKey('tasbih-face')),
        const Offset(140, 0),
        600,
      );
      await settle(tester);
      expect(counter.total, 1);
      await tester.fling(
        find.byKey(const ValueKey('tasbih-face')),
        const Offset(-140, 0),
        600,
      );
      await settle(tester);
      expect(counter.total, 0);
      unawaited(counter.style(TasbihStyle.buttons));
      await settle(tester);
      await tester.tap(find.byTooltip('زيادة'));
      await settle(tester);
      expect(counter.total, 1);
      await tester.tap(find.byTooltip('نقصان'));
      await settle(tester);
      expect(counter.total, 0);
      await capture(tester, 'buttons-narrow');
      expect(tester.takeException(), isNull);
      for (final style in TasbihStyle.values) {
        unawaited(counter.style(style));
        await settle(tester);
        await capture(tester, '${style.name}-narrow');
        expect(tester.takeException(), isNull);
      }
      unawaited(counter.increment());
      await settle(tester);
      await tester.tap(find.byTooltip('تصفير الحالي').first);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'تصفير'));
      await settle(tester);
      expect([counter.total, counter.current], [1, 0]);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'auto hold counts until release and is canceled when the application becomes inactive',
    (tester) async {
      await quran.preferences!.setBool('tasbih.settings.v1.guest.auto', true);
      await pump(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tasbih-face'))),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await settle(tester);
      expect(counter.total, greaterThan(0));
      await gesture.up();
      await settle(tester);
      final after = counter.total;
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(counter.total, after);
      final second = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('tasbih-face'))),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await settle(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await settle(tester);
      final paused = counter.total;
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(counter.total, paused);
      await second.up();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'reset confirmation separates total and current; settings and max-length edit remain scrollable',
    (tester) async {
      await pump(tester, width: 320, dark: true);
      for (var i = 0; i < 44; i++) {
        unawaited(counter.increment());
        await settle(tester);
      }
      await tester.ensureVisible(find.byTooltip('تصفير الحالي').first);
      await tester.tap(find.byTooltip('تصفير الحالي').first);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'تصفير'));
      await settle(tester);
      expect([counter.total, counter.current, counter.rounds], [44, 0, 1]);
      await tester.ensureVisible(find.byTooltip('الإعدادات'));
      await tester.tap(find.byTooltip('الإعدادات'));
      await settle(tester);
      await capture(tester, 'settings-narrow-dark');
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('تم'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tasbih-more')));
      await settle(tester);
      if (find.text('تعديل').evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.text('تعديل'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
      }
      await tester.ensureVisible(find.text('تعديل'));
      await tester.tap(find.text('تعديل'));
      await settle(tester);
      await tester.enterText(
        find.byType(TextFormField).first,
        List.filled(70, 'ذكر ').join(),
      );
      await capture(tester, 'edit-narrow-dark');
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('إلغاء'));
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'microphone renews an ended recognition and background cancellation blocks a late result',
    (tester) async {
      await pump(tester);
      final mic = find.byKey(const ValueKey('tasbih-mic'));
      if (mic.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          mic,
          250,
          scrollable: find.byType(Scrollable).last,
        );
      }
      await tester.ensureVisible(mic);
      await tester.tap(mic);
      await settle(tester);
      expect(speech.starts, 1);
      final firstResult = speech.result!;
      firstResult(counter.definition.text, true);
      await settle(tester);
      expect(counter.total, 1);
      firstResult(counter.definition.text, true);
      await settle(tester);
      expect(counter.total, 1);
      expect(speech.starts, 2);
      final stale = speech.result!;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await settle(tester);
      expect(speech.owner, isNotNull);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await settle(tester);
      stale(counter.definition.text, true);
      await settle(tester);
      expect(counter.total, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'fullscreen voice feedback counts across rounds and reminds once per silence',
    (tester) async {
      await tester.runAsync(() async {
        await counter.style(TasbihStyle.fullscreen);
        await counter.edit(text: counter.definition.text, benefit: '', goal: 2);
      });
      final platform =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final sounds = <MethodCall>[];
      platform.setMockMethodCallHandler(HaqVibration.channel, (call) async {
        sounds.add(call);
        return null;
      });
      addTearDown(
        () => platform.setMockMethodCallHandler(HaqVibration.channel, null),
      );
      platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate' ||
            call.arguments == SystemSoundType.alert.toString()) {
          sounds.add(call);
        }
        return null;
      });
      addTearDown(
        () => platform.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await pump(tester);
      final mic = find.byKey(const ValueKey('tasbih-mic'));
      await tester.tap(mic);
      await settle(tester);
      expect(find.byTooltip('إيقاف الاستماع'), findsOneWidget);

      speech.segment!('كلام مختلف');
      await tester.pump();
      Color? phraseColor() =>
          (tester
                      .widget<Container>(
                        find.byKey(const ValueKey('tasbih-reading-phrase')),
                      )
                      .decoration
                  as BoxDecoration)
              .color;
      expect(phraseColor(), const Color(0xFFB42318));
      expect(counter.total, 0);

      final phrase = counter.definition.text;
      speech.segment!('كلام مختلف $phrase $phrase $phrase');
      await settle(tester);
      expect(phraseColor(), const Color(0xFF166534));
      expect([counter.total, counter.rounds, counter.current], [3, 1, 1]);
      expect(find.text('اكتملت الجولة 1'), findsOneWidget);
      expect(sounds.where((call) => call.method == 'pulse'), hasLength(3));
      expect(
        sounds.where((call) => call.method == 'HapticFeedback.vibrate'),
        isEmpty,
      );

      await tester.pump(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(
        sounds.where((call) => call.method == 'SystemSound.play'),
        hasLength(1),
      );
      await tester.tap(mic);
      await settle(tester);
      expect(speech.owner, isNull);
      expect(find.byTooltip('العدّ بالصوت'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'goal completion is visible and continuation counts in the next round',
    (tester) async {
      await pump(tester);
      unawaited(
        counter.edit(text: counter.definition.text, benefit: '', goal: 2),
      );
      await settle(tester);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byKey(const ValueKey('tasbih-face')));
        await settle(tester);
      }
      expect(find.text('اكتملت الجولة 1'), findsOneWidget);
      await tester.ensureVisible(find.text('متابعة التسبيح'));
      await tester.tap(find.text('متابعة التسبيح'));
      await settle(tester);
      expect([counter.total, counter.rounds, counter.current], [3, 1, 1]);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'account change closes private counter/editor and does not leak its library or writes',
    (tester) async {
      tester.view.physicalSize = visualSize(const Size(426, 1100));
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final private = counter.definition.copyWith(
        text: 'ذكر خاص لا يظهر للحساب الآخر',
      );
      await store.save('guest', private);
      final religious = ReligiousController(
        quran: quran,
        activityFactory: () async => activity,
        initialCatalog: ReligiousCatalog.fromJson(
          jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
              as Map<String, dynamic>,
        ),
      );
      await religious.load();
      await tester.pumpWidget(
        MaterialApp(
          home: TasbihPage(controller: religious, speech: speech),
        ),
      );
      await settle(tester);
      await tester.tap(find.text(private.text));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tasbih-more')));
      await settle(tester);
      if (find.text('تعديل').evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.text('تعديل'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
      }
      await tester.ensureVisible(find.text('تعديل'));
      await tester.tap(find.text('تعديل'));
      await settle(tester);
      expect(find.byType(TextFormField), findsNWidgets(3));
      quran.account.profile = {'id': 7};
      activity.changed('account.7');
      await settle(tester);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text(private.text), findsNothing);
      final other = await tester.runAsync(
        () => store.entities('account.7', kind: PersonalEntityKind.tasbih),
      );
      expect(
        other!.cast<PersonalTasbih>().any((e) => e.text == private.text),
        false,
      );
      await tester.pumpWidget(const SizedBox());
      religious.dispose();
      await settle(tester);
      // This counter was created in setUp and never owned by the page above.
      counter.dispose();
    },
  );
  if (visualAudit) {
    testWidgets('visual review tasbih library in both appearances', (
      tester,
    ) async {
      final religious = ReligiousController(
        quran: quran,
        activityFactory: () async => activity,
        initialCatalog: ReligiousCatalog.fromJson(
          jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
              as Map<String, dynamic>,
        ),
      );
      await religious.load();
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                fontFamily: 'QuranUI',
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF2A8C82),
                  primary: const Color(0xFF2A8C82),
                  secondary: const Color(0xFFC7A45A),
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
              home: TasbihPage(controller: religious, speech: speech),
            ),
          ),
        );
        await settle(tester);
        await capture(tester, 'library-${dark ? 'dark' : 'light'}');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await settle(tester);
      }
      religious.dispose();
      await settle(tester);
      counter.dispose();
    });
  }
}
