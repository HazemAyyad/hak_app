import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/important_days/important_days.dart';
import 'package:haq_app/features/important_days/important_days_page.dart';
import 'package:haq_app/features/prayer/data/prayer_controller.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'upcoming dates follow the applied correction and cross Hijri years',
    () {
      final today = DateTime(2026, 12, 5);
      final baseline = upcomingImportantDays(today, correction: 0);
      final corrected = upcomingImportantDays(today, correction: 1);
      expect(
        baseline.map((event) => event.occasion).toSet(),
        ImportantDay.values.toSet(),
      );
      expect(baseline.map((event) => event.hijriYear).toSet(), {1448, 1449});
      for (final (index, event) in corrected.indexed) {
        expect(event.occasion, baseline[index].occasion);
        expect(event.daysAway, baseline[index].daysAway - 1);
        expect(prayerHijriParts(event.date, correction: 1), (
          day: event.occasion.day,
          month: event.occasion.month,
          year: event.hijriYear,
        ));
      }
      final occurrence = baseline.first;
      expect(
        upcomingImportantDays(occurrence.date, correction: 0).first.daysAway,
        0,
      );
    },
  );

  test(
    'calendar export includes one all-day event and preserves Arabic notes',
    () {
      final file = importantDayCalendarFile(
        (
          occasion: ImportantDay.ramadan,
          date: DateTime.utc(2026, 12, 31),
          hijriYear: 1448,
          daysAway: 0,
        ),
        title: 'بداية رمضان',
        notes: 'تاريخ تقديري، راجع ثبوت الهلال. ' * 8 + '\nحق',
      );
      expect(file, contains('DTSTART;VALUE=DATE:20261231\r\n'));
      expect(file, contains('DTEND;VALUE=DATE:20270101\r\n'));
      expect(file.replaceAll('\r\n ', ''), contains(r'\nحق'));
      expect(
        file.split('\r\n').map((line) => utf8.encode(line).length),
        everyElement(lessThanOrEqualTo(75)),
      );
    },
  );

  testWidgets(
    'details open and send the corrected date to the calendar editor',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final appearance = AppAppearance(preferences);
      final today = DateTime(2026, 12, 5);
      final prayer = PrayerController(
        preferences,
        scopeOf: () => 'guest',
        clock: () => today,
        autoTick: false,
      );
      addTearDown(appearance.dispose);
      addTearDown(prayer.dispose);
      const channel = MethodChannel('com.haqfoundation.haq_app/calendar');
      MethodCall? request;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        request = call;
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        AppearanceScope(
          controller: appearance,
          child: MaterialApp(
            builder: (_, child) =>
                Directionality(textDirection: TextDirection.rtl, child: child!),
            home: ImportantDaysPage(prayer: prayer),
          ),
        ),
      );
      prayer.setPublishedCorrections(prayers: const {}, hijri: 1);
      await tester.pumpAndSettle();
      expect(find.text('أيام مهمة'), findsOneWidget);
      await tester.tap(find.text('المناسبة القادمة'));
      await tester.pumpAndSettle();
      expect(find.text('شارك'), findsOneWidget);
      final calendar = find.text('أضف إلى التقويم');
      await tester.ensureVisible(calendar);
      await tester.tap(calendar);
      await tester.pumpAndSettle();
      final expected = upcomingImportantDays(today, correction: 1).first;
      expect(request?.method, 'add');
      expect(
        request?.arguments,
        containsPair('utcStart', expected.date.millisecondsSinceEpoch),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
