import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:haq_app/core/device/haq_vibration.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/prayer/data/heading_controller.dart';
import 'package:haq_app/features/prayer/data/prayer_controller.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:haq_app/features/prayer/presentation/home_prayer_compass.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/visual_audit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadVisualAuditFonts();
    await (FontLoader(
      'QuranUI',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
  });

  testWidgets('the expansion hint pulses and stops when home is inactive', (
    tester,
  ) async {
    final active = ValueNotifier(true);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: active,
          builder: (_, enabled, _) => Scaffold(
            body: HomePrayerCompass(active: enabled, onOpen: () {}),
          ),
        ),
      ),
    );
    final hint = find.byKey(const ValueKey('home-prayer-chevron-motion'));
    double offset() => tester.widget<Transform>(hint).transform.storage[13];
    await tester.pump(const Duration(milliseconds: 300));
    expect(offset(), greaterThan(0));
    active.value = false;
    await tester.pump();
    expect(offset(), 0);
    await tester.pump(const Duration(seconds: 10));
    expect(offset(), 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    active.dispose();
  });

  test(
    'sea-level altitude survives persistence without inventing a missing reading',
    () {
      final old = {
        'lat': 31.53,
        'lng': 35.1,
        'zone': 'Asia/Hebron',
        'label': 'الخليل',
      };
      expect(PrayerLocation.fromJson(old).altitude, isNull);
      final cached = PrayerLocation.fromJson({
        ...old,
        'label': 'قرب الشيخ عجلين، غزة، فلسطين',
      });
      expect(cached.label, 'الشيخ عجلين، غزة، فلسطين');
      expect(cached.approximateName, isTrue);
      final belowSea = PrayerLocation.fromJson({...old, 'altitude': -230.5});
      expect(PrayerLocation.fromJson(belowSea.toJson()).altitude, -230.5);
      expect(
        () => PrayerLocation.fromJson({...old, 'altitude': double.nan}),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'compact and expanded home compass follow readings, alignment and stale data',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final place = PrayerLocation(
        latitude: 31.53,
        longitude: 35.1,
        zone: 'Asia/Hebron',
        label: 'الخليل',
        altitude: 920,
      );
      final controller = PrayerController(
        prefs,
        scopeOf: () => 'guest',
        autoTick: false,
      );
      await controller.save(PrayerConfig(location: place));
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final pulses = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(HaqVibration.channel, (call) async {
        pulses.add(call);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(HaqVibration.channel, null);
        debugDefaultTargetPlatformOverride = null;
      });
      var listens = 0, cancels = 0, opened = 0;
      final readings = StreamController<dynamic>.broadcast(
        onListen: () => listens++,
        onCancel: () => cancels++,
      );
      final heading = HeadingController(readings: (_) => readings.stream);
      final active = ValueNotifier(true), capture = GlobalKey();
      tester.view.physicalSize = const Size(390, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'QuranUI'),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: SingleChildScrollView(
                child: RepaintBoundary(
                  key: capture,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: active,
                    builder: (context, value, _) => Material(
                      child: HomePrayerCompass(
                        controller: controller,
                        heading: heading,
                        details: const Column(
                          children: [
                            Text("الجمعة"),
                            Text("27 نوفمبر 2026"),
                            Text("الموقع"),
                          ],
                        ),
                        active: value,
                        onOpen: () => opened++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      HomeQiblaIndicatorPainter indicator() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('home-qibla-live-indicator')),
                  )
                  .painter!
              as HomeQiblaIndicatorPainter;
      Future<void> reading(double error) async {
        readings.add({
          'degrees': (qiblaBearing(place) - error + 360) % 360,
          'accuracy': 3,
          'trueNorth': true,
        });
        await tester.pump();
        await tester.pump();
      }

      expect(listens, 1);
      await reading(50);
      await tester.pump();
      expect(indicator().angle, closeTo(50, .001));
      expect(indicator().aligned, isFalse);
      await reading(2);
      await tester.pump();
      expect(indicator().aligned, isTrue);
      expect(pulses.map((call) => call.method), ['pulse']);
      final collapsedHandle = tester
          .getTopLeft(find.byKey(const ValueKey('home-prayer-expand-handle')))
          .dy;
      await tester.tap(find.byKey(const ValueKey('home-prayer-expand-handle')));
      await tester.pumpAndSettle();
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('home-prayer-expand-handle')))
            .dy,
        greaterThan(collapsedHandle),
      );
      expect(
        find.byKey(const ValueKey('home-qibla-live-indicator')),
        findsNothing,
      );
      expect(find.byIcon(Icons.expand_less_rounded), findsOneWidget);
      expect(find.byKey(const ValueKey('home-prayer-countdown')), findsNothing);
      expect(
        find.byKey(const ValueKey('home-prayer-expanded-countdown')),
        findsOneWidget,
      );
      HomePrayerArcPainter arc() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('home-prayer-expanded-arc')),
                  )
                  .painter!
              as HomePrayerArcPainter;
      expect(arc().aligned, isTrue);
      if (visualAudit) {
        await tester.runAsync(() async {
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/nusuk-reference/home-aligned.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.tap(find.byKey(const ValueKey('home-prayer-kaaba')));
      expect(opened, 1);
      await reading(7);
      await tester.pump();
      expect(arc().aligned, isTrue);
      expect(pulses, hasLength(1));
      await reading(9);
      await tester.pump();
      expect(arc().aligned, isFalse);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(arc().angle, isNull);
      expect(arc().aligned, isFalse);
      tester.view.physicalSize = const Size(320, 850);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-prayer-expand-handle')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('home-prayer-expanded-arc')),
        findsNothing,
      );
      active.value = false;
      await tester.pump();
      expect(cancels, 1);
      active.value = true;
      await tester.pump();
      await tester.pump();
      expect(listens, 2);
      await reading(1);
      await tester.pump();
      expect(indicator().aligned, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(cancels, 2);
      heading.dispose();
      controller.dispose();
      active.dispose();
      await readings.close();
      debugDefaultTargetPlatformOverride = null;
      expect(tester.takeException(), isNull);
    },
  );
}
