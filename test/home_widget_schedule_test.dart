import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/home_widgets/home_widget_bridge.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  test(
    'widget data uses Haq’s adjusted schedule across civil dates and DST',
    () {
      final place = PrayerLocation(
        latitude: 31.53,
        longitude: 35.1,
        zone: 'Asia/Hebron',
        label: 'الخليل',
      );
      final config = PrayerConfig(
        location: place,
        method: PrayerMethod.jordan,
        adjustments: {'fajr': 7, 'maghrib': -2},
      );
      final start = tz.TZDateTime(place.timeZone, 2026, 3, 27, 23, 50);
      final days = buildHomeWidgetSchedule((
        config: jsonEncode(config.toJson()),
        start: start.millisecondsSinceEpoch,
      ));
      expect(days, hasLength(92));
      expect(days.take(4).map((day) => day.first), [
        20260326,
        20260327,
        20260328,
        20260329,
      ]);
      for (final day in days.take(5)) {
        final key = day.first! as int;
        final noon = tz.TZDateTime(
          place.timeZone,
          key ~/ 10000,
          key ~/ 100 % 100,
          key % 100,
          12,
        );
        expect(day.skip(1).take(6), [
          for (final prayer in calculatePrayerDay(config, noon).moments)
            prayer.time.millisecondsSinceEpoch,
        ]);
        expect(day.skip(7), [
          for (final time in additionalPrayerTimes(config, noon).values)
            time.millisecondsSinceEpoch,
        ]);
      }
      expect(days.first.last, isA<int>());
    },
  );
}
