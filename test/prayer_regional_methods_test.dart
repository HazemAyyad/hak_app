import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';

void main() {
  PrayerLocation place(
    String zone,
    double lat,
    double lng, {
    String? country,
  }) => PrayerLocation(
    latitude: lat,
    longitude: lng,
    zone: zone,
    label: zone,
    countryCode: country,
  );

  test(
    'automatic calculation follows the location and preserves manual choice',
    () {
      final gaza = place('Asia/Gaza', 31.5140924, 34.4284996);
      final islamabad = place(
        'Asia/Karachi',
        33.72148,
        73.04329,
        country: 'PK',
      );
      expect(PrayerMethod.automatic.resolve(gaza), PrayerMethod.palestine);
      expect(PrayerMethod.automatic.resolve(islamabad), PrayerMethod.karachi);
      final date = DateTime.utc(2026, 11, 21, 12);
      for (final location in [gaza, islamabad]) {
        final auto = PrayerConfig(location: location);
        final explicit = auto.copyWith(method: auto.method.resolve(location));
        expect(
          calculatePrayerDay(auto, date).moments.map((p) => p.time),
          calculatePrayerDay(explicit, date).moments.map((p) => p.time),
        );
      }
      final saved = PrayerConfig(
        location: islamabad,
        method: PrayerMethod.worldLeague,
      );
      final restored = PrayerConfig.fromJson(saved.toJson());
      expect(restored.method.resolve(gaza), PrayerMethod.worldLeague);
      expect(restored.location!.countryCode, 'PK');
    },
  );

  test(
    'Palestine profile separates regional corrections from personal minutes',
    () {
      final gaza = place('Asia/Gaza', 31.5140924, 34.4284996);
      final date = DateTime.utc(2026, 11, 21, 12);
      final regional = PrayerConfig(
        location: gaza,
        method: PrayerMethod.palestine,
      );
      final world = calculatePrayerDay(
        regional.copyWith(method: PrayerMethod.worldLeague),
        date,
      );
      final palestine = calculatePrayerDay(regional, date);
      expect(
        palestine.moments.first.time.isBefore(world.moments.first.time),
        isTrue,
      );
      expect(palestine.moments[1].time.isBefore(world.moments[1].time), isTrue);
      expect(palestine.moments[4].time.isAfter(world.moments[4].time), isTrue);
      final adjusted = calculatePrayerDay(
        regional.copyWith(adjustments: {'maghrib': 2}),
        date,
      );
      expect(
        adjusted.moments[4].time.difference(palestine.moments[4].time),
        const Duration(minutes: 2),
      );
      for (var i = 1; i < palestine.moments.length; ++i) {
        expect(
          palestine.moments[i].time.isAfter(palestine.moments[i - 1].time),
          isTrue,
        );
      }
      // Record the concrete comparison used in the device review.
      // ignore: avoid_print
      print(
        'Gaza regional 2026-11-21: ${palestine.moments.map((p) => '${p.name.name} ${p.time.hour}:${p.time.minute.toString().padLeft(2, '0')}').join(', ')}',
      );
    },
  );
}
