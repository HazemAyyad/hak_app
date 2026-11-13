import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import 'prayer_models.dart';

// Include yesterday because a high-latitude Isha can fall after midnight.
List<List<Object?>> buildPrayerDisplaySchedule(
  ({String config, int start}) args,
) {
  initializePrayerZones();
  final prayer = PrayerConfig.fromJson(jsonDecode(args.config) as Map);
  final zone = prayer.location!.timeZone;
  final local = tz.TZDateTime.fromMillisecondsSinceEpoch(zone, args.start);
  final days = <List<Object?>>[];
  for (var offset = -1; offset <= 90; offset++) {
    final date = tz.TZDateTime(
      zone,
      local.year,
      local.month,
      local.day + offset,
      12,
    );
    try {
      final day = calculatePrayerDay(prayer, date);
      days.add([
        date.year * 10000 + date.month * 100 + date.day,
        for (final moment in day.moments) moment.time.millisecondsSinceEpoch,
        for (final time in additionalPrayerTimes(prayer, date).values)
          time.millisecondsSinceEpoch,
      ]);
    } on Exception {
      // Leave this civil day unavailable instead of displaying invented times.
    }
  }
  return days;
}
