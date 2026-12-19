import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/device/haq_vibration.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/features/prayer/data/prayer_controller.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:haq_app/features/prayer/data/place_catalog.dart';
import 'package:haq_app/features/prayer/data/prayer_alert.dart';
import 'package:haq_app/features/prayer/data/heading_controller.dart';
import 'package:haq_app/features/prayer/data/mosque_repository.dart';
import 'package:haq_app/features/prayer/data/adhan_library.dart';
import 'package:haq_app/features/prayer/presentation/prayer_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/visual_audit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PrayerController c;
  late AppAppearance appearance;
  late ValueNotifier<String> owner;
  const channel = MethodChannel('test.haq.prayer.screens');
  final preview = GlobalKey();
  final calls = <MethodCall>[];
  setUpAll(() async {
    await loadVisualAuditFonts();
    initializePrayerZones();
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
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    owner = ValueNotifier('guest');
    appearance = AppAppearance(prefs);
    c = PrayerController(
      prefs,
      scopeOf: () => owner.value,
      account: owner,
      autoTick: false,
      channel: channel,
      clock: () => DateTime.utc(2026, 10, 26, 10),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'requestLocation') {
            throw PlatformException(code: 'denied');
          }
          return null;
        });
  });
  tearDown(() {
    c.dispose();
    appearance.dispose();
    owner.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    bool dark = false,
    double scale = 1.3,
    AppLocalization? localization,
  }) async {
    tester.view.physicalSize = visualSize(const Size(320, 1000));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final screen = AppearanceScope(
      controller: appearance,
      child: RepaintBoundary(
        key: preview,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorObservers: [prayerRoutes],
          theme: ThemeData(
            fontFamily: 'QuranUI',
            brightness: dark ? Brightness.dark : Brightness.light,
            colorSchemeSeed: const Color(0xFF2A8C82),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(visualScale(scale)),
            ),
            child: child!,
          ),
          home: page,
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
    await tester.runAsync(() async {
      final image =
          await (preview.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final dir = Directory(visualPath('build/qibla-video-previews'))
        ..createSync(recursive: true);
      File(
        '${dir.path}/$name.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final matches = find.text(label);
    if (matches.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        matches,
        350,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 30,
      );
    }
    final target = matches.first;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await settle(tester);
  }

  testWidgets(
    'ongoing prayer notification works independently of adhan alerts',
    (tester) async {
      final requested = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AdhanLibrary.bridge, (call) async {
        if (call.method == 'status') {
          return {'platform': 'android', 'allowed': requested.isNotEmpty};
        }
        if (call.method == 'requestAdhanPermission') {
          requested.add(call.arguments as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(AdhanLibrary.bridge, null),
      );
      await pump(
        tester,
        PrayerAdhanSettingsPage(
          controller: c,
          enableReminders: () async => throw StateError('Adhan must stay off'),
        ),
      );
      final toggle = find.byKey(const ValueKey('ongoing-prayer-notification'));
      final countdown = find.byKey(const ValueKey('ongoing-prayer-countdown'));
      await tester.scrollUntilVisible(toggle, 350);
      await tester.tap(toggle);
      await settle(tester);
      expect(c.config.ongoingNotification, isTrue);
      expect(c.config.notifications, isFalse);
      expect(requested, ['notifications']);

      await tester.ensureVisible(countdown);
      await tester.pumpAndSettle();
      await tester.tap(countdown);
      await settle(tester);
      expect(
        PrayerConfig.fromJson(c.config.toJson()).ongoingCountdown,
        isFalse,
      );

      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await settle(tester);
      expect(c.config.ongoingNotification, isFalse);
      expect(
        find.byKey(const ValueKey('ongoing-prayer-countdown')),
        findsNothing,
      );
    },
  );

  testWidgets('Xiaomi autostart opens separately from alarm permissions', (
    tester,
  ) async {
    final opened = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AdhanLibrary.bridge, (call) async {
          if (call.method == 'status') return {'allowed': true};
          if (call.method == 'adhanStatus')
            return {
              'platform': 'android',
              'vendor': 'xiaomi',
              'exact': true,
              'fullScreen': true,
            };
          opened.add(call.method);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AdhanLibrary.bridge, null),
    );
    await pump(tester, PrayerAdhanSettingsPage(controller: c));
    final tile = find.byKey(const ValueKey('adhan-autostart-settings'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await settle(tester);
    expect(opened, ['autoStartSettings']);
    expect(c.config.notifications, false);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'one permission action requests each missing grant in sequence and settings persist',
    (tester) async {
      final granted = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AdhanLibrary.bridge, (call) async {
            if (call.method == 'requestAdhanPermission') {
              granted.add(call.arguments as String);
              return null;
            }
            if (call.method == 'status') {
              return {'allowed': granted.contains('notifications')};
            }
            if (call.method == 'adhanStatus') {
              return {
                'platform': 'android',
                'exact': granted.contains('exact'),
                'fullScreen': granted.contains('fullScreen'),
              };
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AdhanLibrary.bridge, null),
      );
      await pump(tester, PrayerAdhanSettingsPage(controller: c));
      await tester.tap(find.text('إعداد أذونات الأذان'));
      await settle(tester);
      expect(granted, ['notifications', 'exact', 'fullScreen']);
      expect(find.text('إعداد أذونات الأذان'), findsNothing);
      expect(find.text('أذونات الأذان المطلوبة مفعّلة'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('adhan-master')));
      await settle(tester);
      expect(c.config.notifications, true);
      await tap(tester, 'إيقاف الأذان عند قلب الهاتف على وجهه');
      await tap(tester, 'إيقاف الأذان بأزرار الهاتف');
      expect(c.config.stopAdhanOnFlip, isFalse);
      expect(c.config.stopAdhanOnKey, isFalse);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('adhan-enabled-fajr')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('adhan-enabled-fajr')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('adhan-enabled-fajr')));
      await settle(tester);
      expect(c.config.enabledPrayers, isNot(contains('fajr')));
      final saved = PrayerConfig.fromJson(c.config.toJson());
      expect(saved.enabledPrayers, c.config.enabledPrayers);
      await capture(tester, 'adhan-global-settings');
      await pump(tester, AdhanScreenPreview(controller: c));
      await tester.pump(const Duration(seconds: 11));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsNothing);
      expect(find.text('أذكار بعد الصلاة'), findsOneWidget);
      await capture(tester, 'adhan-screen-preview');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'animated adhan title has no scrolling and preview buttons return precise destinations',
    (tester) async {
      for (final entry in {
        'أذكار بعد الصلاة': 'adhkar-after-prayer',
        'القرآن': 'quran',
        'القبلة': 'qibla',
        'إعدادات الأذان': 'prayer-settings',
      }.entries) {
        String? destination;
        await pump(
          tester,
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('فتح المعاينة'),
                onPressed: () async {
                  destination = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AdhanScreenPreview(controller: c),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('فتح المعاينة'));
        await settle(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await settle(tester);
        expect(
          find.byKey(const ValueKey('adhan-animated-title')),
          findsOneWidget,
        );
        expect(find.text('الله أكبر'), findsOneWidget);
        expect(find.byType(Scrollable), findsNothing);
        if (entry.key == 'إعدادات الأذان') {
          await tester.tap(find.byTooltip(entry.key));
        } else {
          await tester.ensureVisible(find.text(entry.key));
          await tester.pumpAndSettle();
          await tester.tap(find.text(entry.key));
        }
        await settle(tester);
        expect(destination, entry.value);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'all five Haq reminder recordings stay readable with large Arabic text',
    (tester) async {
      await pump(tester, PrayerReminderRecordingsPage(controller: c));
      expect(find.textContaining('مولّد اصطناعيًا'), findsNothing);
      expect(find.text('تطبيق حق — الحالي'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('قرب وقت صلاة العشاء'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await capture(tester, 'bundled-reminder-voices');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Haq reminder picker defaults to current recordings and hides generated voices',
    (tester) async {
      await pump(tester, PrayerReminderRecordingsPage(controller: c));
      expect(c.config.reminderSound, PrayerReminderSound.prayerNow);
      expect(c.reminderVariant, 'pn-current');
      final dropdown = find.byKey(const ValueKey('reminder-sound-prayerNow'));
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await settle(tester);
      expect(find.text('تطبيق حق — الحالي'), findsWidgets);
      expect(find.text('تطبيق حق — القديم'), findsOneWidget);
      expect(find.text('أصوات حق الحالية'), findsNothing);
      expect(
        find.byKey(const ValueKey('reminder-language-auto')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('reminder-dialect-palestinian')),
        findsNothing,
      );
      await tester.tap(find.text('تطبيق حق — القديم').last);
      await settle(tester);
      expect(c.reminderVariant, 'pn-old');
      expect(tester.takeException(), isNull);
      await capture(tester, 'haq-reminder-recordings');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Qibla top settings icon opens the shared adhan settings', (
    tester,
  ) async {
    await pump(tester, QiblaPage(controller: c));
    await tester.tap(find.byKey(const ValueKey('qibla-adhan-settings')));
    await settle(tester);
    expect(find.byType(PrayerAdhanSettingsPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'adhan settings expose the location form and persist Hijri correction',
    (tester) async {
      await pump(tester, PrayerAdhanSettingsPage(controller: c));
      expect(find.text('اختيار صوت الأذان لكل الصلوات'), findsOneWidget);
      expect(find.byType(PrayerSettingsPage), findsOneWidget);
      expect(
        tester
            .widget<PrayerSettingsPage>(find.byType(PrayerSettingsPage))
            .embedded,
        isTrue,
      );
      final correction = find.byKey(const ValueKey('prayer-hijri-correction'));
      await tester.ensureVisible(correction);
      await settle(tester);
      expect(tester.widget<Text>(correction).data, '0');
      await tester.tap(find.byTooltip('اليوم التالي'));
      await settle(tester);
      expect(tester.widget<Text>(correction).data, '1');
      await tester.pumpWidget(const SizedBox());
      await pump(tester, PrayerAdhanSettingsPage(controller: c));
      await tester.ensureVisible(correction);
      await settle(tester);
      expect(tester.widget<Text>(correction).data, '1');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'adhan screen has no scrolling at phone height and enlarged text',
    (tester) async {
      await pump(tester, AdhanScreenPreview(controller: c), scale: 1.5);
      tester.view.physicalSize = const Size(320, 568);
      await settle(tester);
      expect(find.byType(Scrollable), findsNothing);
      expect(
        find.byKey(const ValueKey('adhan-animated-title')),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.text('أذكار بعد الصلاة')).bottom,
        lessThan(568),
      );
      expect(tester.getRect(find.text('إغلاق المعاينة')).bottom, lessThan(568));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  PrayerLocation place() => PrayerLocation(
    latitude: 31.53,
    longitude: 35.1,
    zone: 'Asia/Hebron',
    label: 'موقع يدوي للاختبار',
  );
  testWidgets(
    'English prayer page preserves times and stored Arabic location',
    (tester) async {
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await tester.runAsync(() => c.save(PrayerConfig(location: place())));
      final originalTimes = c.today!.moments.map((p) => p.time).toList();
      await pump(tester, PrayerPage(controller: c), localization: localization);
      expect(find.text('Prayer times'), findsWidgets);
      expect(find.text('موقع يدوي للاختبار'), findsOneWidget);
      expect(find.textContaining(' AH'), findsOneWidget);
      expect(find.text('Fajr'), findsOneWidget);
      expect(find.text('Muslim World League'), findsNothing);
      expect(c.today!.moments.map((p) => p.time).toList(), originalTimes);
      expect(calls.where((call) => call.method == 'requestLocation'), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'video compass and per-prayer alert preserve identity ${dark ? 'dark' : 'light'}',
      (tester) async {
        await tester.runAsync(
          () => c.save(PrayerConfig(location: place(), beforeMinutes: 15)),
        );
        final stream = StreamController<dynamic>.broadcast();
        final heading = HeadingController(readings: (_) => stream.stream);
        await pump(
          tester,
          QiblaPage(controller: c, heading: heading),
          dark: dark,
          scale: 1,
        );
        tester.view.physicalSize = visualSize(const Size(390, 1800));
        stream.add({'degrees': 100.0, 'accuracy': 3, 'trueNorth': true});
        await settle(tester);
        await capture(tester, 'video-qibla-${dark ? 'dark' : 'light'}');
        stream.add({'degrees': 150.0, 'accuracy': 3, 'trueNorth': true});
        await tester.pump(const Duration(milliseconds: 80));
        await capture(tester, 'video-motion-${dark ? 'dark' : 'light'}');
        await tester.pumpWidget(const SizedBox());
        heading.dispose();
        await stream.close();
        final temp = await tester.runAsync(
          () => Directory.systemTemp.createTemp('haq-alert-screen-'),
        );
        final library = AdhanLibrary(
          directory: () async => temp!,
          prepare: (_, _) async => true,
        );
        await tester.runAsync(library.initialize);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AdhanLibrary.bridge, (call) async {
              if (call.method == 'adhanStatus') {
                return {
                  'platform': 'android',
                  'exact': true,
                  'fullScreen': true,
                };
              }
              return null;
            });
        await pump(
          tester,
          PrayerAlertPage(
            controller: c,
            prayer: PrayerName.fajr,
            library: library,
          ),
          dark: dark,
        );
        await tester.tap(find.byType(Switch).first);
        await tester.pump();
        await tap(tester, 'صوت الأذان');
        await capture(tester, 'video-alert-${dark ? 'dark' : 'light'}');
        expect(find.text('الأذان الكامل'), findsOneWidget);
        // An unbundled choice must still be downloaded explicitly before saving.
        await tester.enterText(find.byType(TextField).last, 'كاتب');
        await tester.pump();
        await tester.ensureVisible(
          find.byKey(const ValueKey('adhan-voice-nusuk-49')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('adhan-voice-nusuk-49')));
        await tester.pump();
        await tap(tester, 'احفظ التغييرات');
        expect(
          c.config.notifications,
          false,
        ); // No downloaded sound: no false success.
        expect(library.error, contains('نزّل'));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        library.dispose();
        await tester.runAsync(() => temp!.delete(recursive: true));
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(AdhanLibrary.bridge, null);
      },
    );
  }
  testWidgets(
    'large adhan catalog is a compact bounded list with searchable selection and independent scrolling',
    (tester) async {
      await tester.runAsync(() => c.save(PrayerConfig(location: place())));
      final temp = await tester.runAsync(
        () => Directory.systemTemp.createTemp('haq-voices-'),
      );
      final library = AdhanLibrary(
        directory: () async => temp!,
        preparePair: (_, _, _) async => true,
      );
      await tester.runAsync(library.initialize);
      await pump(
        tester,
        PrayerAlertPage(
          controller: c,
          prayer: PrayerName.fajr,
          library: library,
        ),
        scale: 1,
      );
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      await tap(tester, 'صوت الأذان');
      final list = find.byKey(const ValueKey('compact-adhan-voices'));
      expect(list, findsNothing);
      expect(
        find.byKey(const ValueKey('selected-adhan-preview')),
        findsOneWidget,
      );
      expect(find.text('مصدر التسجيل المختار'), findsNothing);
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.tap(find.byType(TextField).last);
      await settle(tester);
      await tester.ensureVisible(list);
      await settle(tester);
      expect(tester.getSize(list).height, lessThanOrEqualTo(360));
      expect(
        find.byKey(ValueKey('adhan-voice-${adhanVoices.last.id}')),
        findsNothing,
      );
      await tester.enterText(find.byType(TextField).last, 'نحاس');
      await tester.pump();
      final voice = adhanVoices.firstWhere((v) => v.name.contains('نحاس'));
      await tester.tap(find.byKey(ValueKey('adhan-voice-${voice.id}')));
      await tester.pump();
      expect(list, findsNothing);
      expect(find.text('المختار: ${voice.name}'), findsOneWidget);
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.physicalSize = visualSize(const Size(390, 844));
      await tester.pumpAndSettle();
      await capture(tester, 'compact-voices-default');
      await tap(tester, 'احفظ التغييرات');
      expect(c.config.alert(PrayerName.fajr).voice, defaultAdhanVoiceId);
      expect(c.config.alert(PrayerName.fajr).mode, PrayerAlertMode.adhan);
      expect(c.config.notifications, true);
      expect(library.error, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      library.dispose();
      await tester.runAsync(() => temp!.delete(recursive: true));
    },
  );
  testWidgets(
    'opening an unknown compass locates once and denial remains retryable without a fake direction',
    (tester) async {
      await pump(tester, QiblaPage(controller: c));
      expect(calls.where((e) => e.method == 'requestLocation').length, 1);
      expect(find.text('الموقع غير متاح'), findsOneWidget);
      await tap(tester, 'السماح بالموقع / إعادة المحاولة');
      expect(calls.where((e) => e.method == 'requestLocation').length, 2);
      expect(c.config.location, isNull);
      expect(find.textContaining('لم يُسمح'), findsOneWidget);
      expect(
        find.bySemanticsLabel('اتجاه القبلة من قراءة الحساس'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'inactive Qibla waits for entry and does not repeat a denied request on rebuild',
    (tester) async {
      final active = ValueNotifier(false);
      addTearDown(active.dispose);
      await pump(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: active,
          builder: (_, value, _) => QiblaPage(controller: c, active: value),
        ),
      );
      expect(calls.where((e) => e.method == 'requestLocation'), isEmpty);
      active.value = true;
      await settle(tester);
      expect(calls.where((e) => e.method == 'requestLocation').length, 1);
      c.notifyListeners();
      await settle(tester);
      expect(calls.where((e) => e.method == 'requestLocation').length, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'city search returns draft to prayer settings and persists with final save without GPS permission',
    (tester) async {
      await tester.runAsync(PlaceCatalog.load);
      await pump(tester, PrayerSettingsPage(controller: c));
      await tap(tester, 'بحث عن دولة أو مدينة');
      await tester.enterText(
        find.byKey(const ValueKey('prayer-place-query')),
        'نابلس',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('نابلس').last);
      await settle(tester);
      await tester.tap(find.text('اعتماد هذا الموقع'));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(c.config.location, isNull);
      expect(find.text('نابلس، فلسطين'), findsOneWidget);
      await tap(tester, 'حفظ إعدادات الصلاة');
      expect(c.config.location?.label, 'نابلس، فلسطين');
      expect(c.config.location?.zone, 'Asia/Hebron');
      expect(c.today, isNotNull);
      expect(calls, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'saving a time draft keeps adhan changes made in a nested screen',
    (tester) async {
      await tester.runAsync(() => c.save(PrayerConfig(location: place())));
      await pump(tester, PrayerSettingsPage(controller: c));
      await tester.runAsync(
        () => c.save(
          c.config.copyWith(
            notifications: true,
            fridayEnabled: false,
            defaultAlert: c.config.defaultAlert.copyWith(voice: 'nusuk-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'حفظ إعدادات الصلاة');
      c.reloadBackup();
      expect(c.config.notifications, isTrue);
      expect(c.config.fridayEnabled, isFalse);
      expect(c.config.defaultAlert.voice, 'nusuk-1');
    },
  );

  testWidgets('Asr correction beyond 30 minutes saves and moves the adhan', (
    tester,
  ) async {
    await tester.runAsync(
      () => c.save(
        PrayerConfig(
          location: PrayerLocation(
            latitude: 31.53,
            longitude: 35.1,
            zone: 'Asia/Hebron',
            label: 'الخليل',
          ),
          notifications: true,
        ),
      ),
    );
    DateTime asrTime() =>
        c.today!.moments.firstWhere((m) => m.name == PrayerName.asr).time;
    final expected = asrTime().subtract(const Duration(minutes: 60));

    await pump(tester, PrayerSettingsPage(controller: c));
    final asr = find.text('العصر');
    await tester.scrollUntilVisible(asr, 350);
    final row = find.ancestor(of: asr, matching: find.byType(Row)).first;
    final offset = find.descendant(of: row, matching: find.text('0'));
    await tester.ensureVisible(offset);
    await tester.pumpAndSettle();
    await tester.tap(offset);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      '-٦١',
    );
    await tap(tester, 'تطبيق');
    await tester.tap(
      find.descendant(of: row, matching: find.byIcon(Icons.add_circle_outline)),
    );
    await tap(tester, 'حفظ إعدادات الصلاة');

    c.reloadBackup();
    expect(c.config.adjustments['asr'], -60);
    expect(asrTime(), expected);
    final adhan = c
        .reminderJobs(days: 1)
        .singleWhere(
          (job) => job.id.contains(':asr:') && job.id.endsWith(':0'),
        );
    expect(adhan.at, expected.millisecondsSinceEpoch);
  });
  testWidgets(
    'manual form saves verified coordinates and timezone, independent of location permission',
    (tester) async {
      await pump(tester, PrayerSettingsPage(controller: c));
      await tap(tester, 'ضبط الإحداثيات والمنطقة الزمنية يدويًا');
      await tester.enterText(find.byType(TextFormField).at(0), 'موقعي اليدوي');
      await tester.enterText(find.byType(TextFormField).at(1), '31.53');
      await tester.enterText(find.byType(TextFormField).at(2), '35.1');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tap(tester, 'المنطقة الزمنية للموقع');
      await tester.enterText(find.byType(TextField).last, 'Asia/Hebron');
      await tester.pump();
      await tester.tap(find.text('Asia/Hebron').last);
      await settle(tester);
      await tap(tester, 'حفظ إعدادات الصلاة');
      expect(c.config.location?.zone, 'Asia/Hebron');
      expect(c.config.location?.latitude, 31.53);
      expect(c.today, isNotNull);
      expect(calls, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'real heading rotates only when reliable, then hides after stale sample and inactive tab',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final vibrationCalls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(HaqVibration.channel, (call) async {
        vibrationCalls.add(call);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(HaqVibration.channel, null);
      });
      await tester.runAsync(() => c.save(PrayerConfig(location: place())));
      final stream = StreamController<dynamic>.broadcast();
      final heading = HeadingController(readings: (_) => stream.stream);
      final bearing = qiblaBearing(place());
      Future<void> read(double offset, {int accuracy = 3}) async {
        stream.add({
          'degrees': (bearing + offset + 360) % 360,
          'accuracy': accuracy,
          'trueNorth': true,
        });
        await tester.pump();
        await tester.pump();
      }

      await pump(
        tester,
        QiblaPage(controller: c, heading: heading),
        dark: true,
      );
      await read(7);
      expect(heading.usable, true);
      expect(vibrationCalls, isEmpty);
      expect(
        find.bySemanticsLabel('اتجاه القبلة من قراءة الحساس'),
        findsOneWidget,
      );
      await read(4);
      await settle(tester);
      expect(vibrationCalls.single.method, 'pulse');
      expect(vibrationCalls.single.arguments, {'strong': true});
      await read(7);
      await read(4, accuracy: 1);
      await read(0);
      expect(vibrationCalls, hasLength(1));
      await read(9);
      await read(0);
      expect(vibrationCalls, hasLength(2));
      final dial = find.byKey(const ValueKey('qibla-dial'));
      final guidance = find.text('استقبال القبلة');
      expect(guidance, findsOneWidget);
      expect(
        tester.getCenter(guidance).dy,
        greaterThan(tester.getCenter(dial).dy),
      );
      expect(tester.getRect(dial).contains(tester.getCenter(guidance)), isTrue);
      await capture(tester, 'qibla-reading');
      await tap(tester, 'إعدادات الأذان');
      expect(heading.degrees, isNull);
      await tester.tap(find.byTooltip('رجوع').last);
      await settle(tester);
      stream.add({'degrees': 160.0, 'accuracy': 3, 'trueNorth': true});
      await settle(tester);
      expect(heading.usable, true);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(heading.usable, false);
      expect(
        find.bySemanticsLabel('اتجاه القبلة من قراءة الحساس'),
        findsNothing,
      );
      await pump(
        tester,
        QiblaPage(controller: c, heading: heading, active: false),
      );
      expect(heading.degrees, isNull);
      await tester.pumpWidget(const SizedBox());
      heading.dispose();
      await stream.close();
      semantics.dispose();
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
  testWidgets(
    'mosque search is explicit, empty results are honest and account change clears results',
    (tester) async {
      await tester.runAsync(() => c.save(PrayerConfig(location: place())));
      var requests = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests++;
            handler.resolve(
              Response(requestOptions: options, data: {'places': []}),
            );
          },
        ),
      );
      final repository = MosqueRepository(dio: dio);
      await pump(tester, MosquesPage(controller: c, repository: repository));
      expect(requests, 0);
      await tap(tester, 'البحث عن المساجد');
      expect(requests, 1);
      expect(find.textContaining('لا يعني عدم وجود'), findsOneWidget);
      owner.value = 'account.2';
      await settle(tester);
      expect(find.textContaining('لا يعني عدم وجود'), findsNothing);
      expect(c.config.location, isNull);
      await tester.pumpWidget(const SizedBox());
      repository.dispose();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'mosque rows and directions buttons open routes, nearby map opens search and launch failures are visible',
    (tester) async {
      await tester.runAsync(() => c.save(PrayerConfig(location: place())));
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response(
              requestOptions: options,
              data: {
                'places': [
                  {
                    'id': 'mosque-1',
                    'displayName': {'text': 'مسجد الاختبار'},
                    'location': {
                      'latitude': place().latitude,
                      'longitude': place().longitude,
                    },
                  },
                ],
              },
            ),
          ),
        ),
      );
      final repository = MosqueRepository(dio: dio);
      await pump(tester, MosquesPage(controller: c, repository: repository));
      await tap(tester, 'البحث عن المساجد');
      await tap(tester, 'عرض المساجد على الخريطة');
      var opened = Uri.parse(
        calls.lastWhere((c) => c.method == 'openMap').arguments as String,
      );
      expect(opened.path, '/maps/search/');
      expect(opened.queryParameters['query'], startsWith('mosques near '));
      await tap(tester, 'مسجد الاختبار');
      opened = Uri.parse(
        calls.lastWhere((c) => c.method == 'openMap').arguments as String,
      );
      expect(opened.path, '/maps/dir/');
      expect(opened.queryParameters['destination_place_id'], 'mosque-1');
      expect(opened.queryParameters.containsKey('origin'), isFalse);
      final directions = find.byTooltip('اتجاهات الوصول');
      await tester.ensureVisible(directions);
      await tester.tap(directions);
      await settle(tester);
      expect(calls.where((c) => c.method == 'openMap'), hasLength(3));
      expect(tester.takeException(), isNull);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'openMap') {
              throw PlatformException(code: 'device');
            }
            return null;
          });
      await tester.tap(directions);
      await settle(tester);
      expect(find.text('تعذّر فتح الخريطة على هذا الجهاز'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      repository.dispose();
      expect(tester.takeException(), isNull);
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'prayer location and mosque pages fit narrow enlarged ${dark ? 'dark' : 'light'}',
      (tester) async {
        for (final (name, page) in [
          ('qibla-empty', QiblaPage(controller: c)),
          ('settings', PrayerSettingsPage(controller: c)),
          ('prayer', PrayerPage(controller: c)),
          ('mosques', MosquesPage(controller: c)),
        ]) {
          await pump(tester, page, dark: dark);
          await capture(tester, '$name-${dark ? 'dark' : 'light'}');
          for (var i = 0; i < 12; i++) {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -650),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$name $i');
          }
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  }
}
