import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/prayer/data/next_prayer_notification.dart';
import 'package:haq_app/features/prayer/data/prayer_display_schedule.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    're-enabling the notification republishes the same day timetable',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var completed = Completer<void>();
      final packets = <Map>[];
      messenger.setMockMethodCallHandler(NextPrayerNotificationBridge.channel, (
        call,
      ) async {
        if (call.method == 'schedule') {
          final packet = jsonDecode(call.arguments as String) as Map;
          packets.add(packet);
          if ((packet['days'] as List).isNotEmpty && !completed.isCompleted) {
            completed.complete();
          }
        }
        return null;
      });
      final bridge = NextPrayerNotificationBridge((_) {});
      addTearDown(() {
        bridge.dispose();
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(
          NextPrayerNotificationBridge.channel,
          null,
        );
      });
      final location = PrayerLocation(
        latitude: 31.53,
        longitude: 35.1,
        zone: 'Asia/Hebron',
        label: 'الخليل',
      );
      final enabled = PrayerConfig(
        location: location,
        ongoingNotification: true,
      );
      void publish(PrayerConfig prayer) => bridge.publish(
        language: 'ar',
        scope: 'guest',
        hijriOffset: 0,
        prayer: prayer,
        now: DateTime.utc(2026, 11, 13, 18),
      );
      publish(enabled);
      await completed.future.timeout(const Duration(seconds: 15));
      publish(enabled.copyWith(ongoingNotification: false));
      await Future<void>.delayed(Duration.zero);
      expect(packets.last['days'], isEmpty);
      completed = Completer<void>();
      publish(enabled);
      await completed.future.timeout(const Duration(seconds: 15));
      expect(packets.last['days'], hasLength(92));
    },
  );

  test(
    'notification timetable uses adjusted prayers through local midnight and DST',
    () {
      final location = PrayerLocation(
        latitude: 31.53,
        longitude: 35.1,
        zone: 'Asia/Hebron',
        label: 'الخليل',
      );
      final config = PrayerConfig(
        location: location,
        method: PrayerMethod.jordan,
        adjustments: {'fajr': 7, 'maghrib': -2},
      );
      final start = tz.TZDateTime(location.timeZone, 2026, 3, 27, 23, 50);
      final days = buildPrayerDisplaySchedule((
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
      for (final row in days.take(5)) {
        final key = row.first! as int;
        final date = tz.TZDateTime(
          location.timeZone,
          key ~/ 10000,
          key ~/ 100 % 100,
          key % 100,
          12,
        );
        expect(row.skip(1).take(6), [
          for (final prayer in calculatePrayerDay(config, date).moments)
            prayer.time.millisecondsSinceEpoch,
        ]);
      }
    },
  );
}
