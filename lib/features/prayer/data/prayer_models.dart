import 'dart:convert';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'package:adhan_dart/adhan_dart.dart' as adhan;
import 'package:hijri/hijri_calendar.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;
import 'prayer_alert.dart';

enum PrayerReminderDialect {
  palestinian('فلسطينية', 'ar-ps'),
  egyptian('مصرية', 'ar-eg'),
  gulf('خليجية', 'ar-gulf');

  const PrayerReminderDialect(this.label, this.assetKey);
  final String label, assetKey;
}

enum PrayerReminderSound {
  defaultVoice(null),
  prayerNow('pn-current'),
  prayerNowOld('pn-old'),
  intro('pn-intro'),
  yarab('pn-yarab'),
  yarabRoad('pn-road'),
  salaty('pn-salaty'),
  light('pn-light'),
  knock('pn-knock'),
  wake('pn-wake');

  const PrayerReminderSound(this.variant);
  final String? variant;
}

/// The same finite catalog is used by the native background audio players.
String prayerReminderAsset(String variant, PrayerName prayer) {
  if (prayer == PrayerName.sunrise) {
    throw const FormatException('No sunrise recording');
  }
  final String relative;
  if ([
    'ar-ps',
    'ar-eg',
    'ar-gulf',
    'en',
    'pn-current',
    'pn-old',
  ].contains(variant)) {
    relative = '$variant/${prayer.name}.mp3';
  } else if (['pn-current-friday', 'pn-old-friday'].contains(variant) &&
      prayer == PrayerName.dhuhr) {
    relative = '${variant.replaceFirst('-friday', '')}/friday.mp3';
  } else {
    const general = {
      'pn-intro': 'intro.mp3',
      'pn-yarab': 'yarab.mp3',
      'pn-road': 'road.mp3',
      'pn-salaty': 'salaty.mp3',
      'pn-light': 'light.wav',
      'pn-knock': 'knock.wav',
      'pn-wake': 'wake.mp3',
    };
    final file = general[variant];
    if (file == null) throw const FormatException('Unknown reminder sound');
    relative = 'pn-general/$file';
  }
  return 'assets/prayer/reminders/$relative';
}

/// Existing Palestinian-slot imports keep their ID; other languages cannot reuse them.
String prayerReminderVoiceId(
  String scope,
  PrayerName prayer, {
  String variant = 'ar-ps',
}) {
  final hash = sha256.convert(utf8.encode(scope)).toString().substring(0, 16);
  return 'reminder-$hash-${variant == 'ar-ps' ? '' : '$variant-'}${prayer.name}';
}

bool _zonesReady = false;
void initializePrayerZones() {
  if (!_zonesReady) {
    data.initializeTimeZones();
    _zonesReady = true;
  }
}

enum PrayerMethod {
  automatic('تلقائي حسب الموقع'),
  palestine('فلسطين'),
  worldLeague('رابطة العالم الإسلامي'),
  egyptian('الهيئة المصرية للمساحة'),
  karachi('جامعة كراتشي'),
  ummAlQura('أم القرى'),
  northAmerica('أمريكا الشمالية'),
  dubai('دبي'),
  jordan('الأردن'),
  kuwait('الكويت'),
  moonsighting('لجنة رؤية الهلال'),
  qatar('قطر'),
  turkey('تركيا'),
  singapore('سنغافورة'),
  indonesia('إندونيسيا'),
  morocco('المغرب'),
  algeria('الجزائر'),
  tunisia('تونس'),
  france('فرنسا'),
  russia('روسيا'),
  custom('حساب مخصص');

  const PrayerMethod(this.label);
  final String label;
  PrayerMethod resolve(PrayerLocation? location) {
    if (this != automatic) return this;
    // Country codes survive translation. Zone aliases also cover old saved
    // locations, which predate the ISO country field.
    final country = location?.countryCode?.toUpperCase();
    final byCountry = switch (country) {
      'PS' => palestine,
      'PK' || 'BD' || 'AF' || 'IN' => karachi,
      'SA' || 'YE' || 'BH' => ummAlQura,
      'EG' || 'SY' => egyptian,
      'AE' => dubai,
      'JO' => jordan,
      'KW' => kuwait,
      'QA' => qatar,
      'TR' => turkey,
      'SG' || 'MY' => singapore,
      'ID' => indonesia,
      'MA' => morocco,
      'DZ' => algeria,
      'TN' => tunisia,
      'FR' => france,
      'RU' => russia,
      'US' || 'CA' => northAmerica,
      _ => null,
    };
    if (byCountry != null) return byCountry;
    return switch (location?.zone) {
      'Asia/Gaza' || 'Asia/Hebron' => palestine,
      'Asia/Karachi' ||
      'Asia/Dhaka' ||
      'Asia/Kabul' ||
      'Asia/Kolkata' ||
      'Asia/Calcutta' => karachi,
      'Asia/Riyadh' || 'Asia/Aden' || 'Asia/Bahrain' => ummAlQura,
      'Africa/Cairo' || 'Asia/Damascus' => egyptian,
      'Asia/Dubai' => dubai,
      'Asia/Amman' => jordan,
      'Asia/Kuwait' => kuwait,
      'Asia/Qatar' => qatar,
      'Europe/Istanbul' || 'Asia/Istanbul' => turkey,
      'Asia/Singapore' || 'Asia/Kuala_Lumpur' || 'Asia/Kuching' => singapore,
      'Asia/Jakarta' ||
      'Asia/Pontianak' ||
      'Asia/Makassar' ||
      'Asia/Jayapura' => indonesia,
      'Africa/Casablanca' || 'Africa/El_Aaiun' => morocco,
      'Africa/Algiers' => algeria,
      'Africa/Tunis' => tunisia,
      'Europe/Paris' => france,
      'Europe/Moscow' => russia,
      _ => worldLeague,
    };
  }

  adhan.CalculationParameters parameters({PrayerLocation? location}) =>
      switch (this) {
        automatic => resolve(location).parameters(),
        // Parameters observed independently in Salatuk 3.7.73, not a claim of
        // official certification. Keep personal minute adjustments separate.
        palestine => adhan.CalculationParameters(
          method: adhan.CalculationMethod.other,
          fajrAngle: 20.11,
          ishaAngle: 17.9,
          methodAdjustments: {
            adhan.Prayer.fajr: 0,
            adhan.Prayer.sunrise: -5,
            adhan.Prayer.dhuhr: 0,
            adhan.Prayer.asr: 0,
            adhan.Prayer.maghrib: 4,
            adhan.Prayer.isha: 0,
          },
        ),
        worldLeague => adhan.CalculationMethodParameters.muslimWorldLeague(),
        egyptian => adhan.CalculationMethodParameters.egyptian(),
        karachi => adhan.CalculationMethodParameters.karachi(),
        ummAlQura => adhan.CalculationMethodParameters.ummAlQura(),
        northAmerica => adhan.CalculationMethodParameters.northAmerica(),
        dubai => adhan.CalculationMethodParameters.dubai(),
        jordan => adhan.CalculationMethodParameters.jordan(),
        kuwait => adhan.CalculationMethodParameters.kuwait(),
        moonsighting =>
          adhan.CalculationMethodParameters.moonsightingCommittee(),
        qatar => adhan.CalculationMethodParameters.qatar(),
        turkey => adhan.CalculationMethodParameters.turkiye(),
        singapore => adhan.CalculationMethodParameters.singapore(),
        indonesia => adhan.CalculationMethodParameters.indonesian(),
        morocco => adhan.CalculationMethodParameters.morocco(),
        algeria => adhan.CalculationMethodParameters.algerian(),
        tunisia => adhan.CalculationMethodParameters.tunisia(),
        france => adhan.CalculationMethodParameters.france(),
        russia => adhan.CalculationMethodParameters.russia(),
        custom => adhan.CalculationParameters(
          method: adhan.CalculationMethod.other,
          fajrAngle: 18,
          ishaAngle: 17,
        ),
      };
}

enum PrayerName {
  fajr('الفجر'),
  sunrise('الشروق'),
  dhuhr('الظهر'),
  asr('العصر'),
  maghrib('المغرب'),
  isha('العشاء');

  const PrayerName(this.label);
  final String label;
}

class PrayerLocation {
  static final _nearPrefix = RegExp(r'^قرب\s+');
  PrayerLocation({
    required this.latitude,
    required this.longitude,
    required this.zone,
    required String label,
    this.fromDevice = false,
    this.accuracy,
    this.altitude,
    this.measuredAt,
    this.city,
    this.country,
    this.countryCode,
    this.district,
    bool approximateName = false,
  }) : label = label.replaceFirst(_nearPrefix, ''),
       approximateName = approximateName || _nearPrefix.hasMatch(label) {
    initializePrayerZones();
    tz.getLocation(zone);
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        this.label.trim().isEmpty ||
        this.label.length > 100 ||
        (accuracy != null && (!accuracy!.isFinite || accuracy! < 0)) ||
        (altitude != null && !altitude!.isFinite)) {
      throw const FormatException('Invalid location');
    }
  }
  final double latitude, longitude;
  final String zone, label;
  final String? city, country, countryCode, district;
  final bool approximateName;
  final bool fromDevice;
  final double? accuracy;

  /// Approximate metres above mean sea level, when supplied by the device.
  final double? altitude;
  final DateTime? measuredAt;
  tz.Location get timeZone => tz.getLocation(zone);
  Map<String, Object?> toJson() => {
    'lat': latitude,
    'lng': longitude,
    'zone': zone,
    'label': label,
    'device': fromDevice,
    if (city != null) 'city': city,
    if (country != null) 'country': country,
    if (countryCode != null) 'countryCode': countryCode,
    if (district != null) 'district': district,
    if (approximateName) 'approximateName': true,
    'accuracy': accuracy,
    if (altitude != null) 'altitude': altitude,
    'measured': measuredAt?.toUtc().toIso8601String(),
  };
  factory PrayerLocation.fromJson(Map data) => PrayerLocation(
    latitude: (data['lat'] as num).toDouble(),
    longitude: (data['lng'] as num).toDouble(),
    zone: data['zone'] as String,
    label: data['label'] as String,
    fromDevice: data['device'] == true,
    city: data['city'] as String?,
    country: data['country'] as String?,
    countryCode: data['countryCode'] as String?,
    district: data['district'] as String?,
    approximateName: data['approximateName'] == true,
    accuracy: (data['accuracy'] as num?)?.toDouble(),
    altitude: (data['altitude'] as num?)?.toDouble(),
    measuredAt: data['measured'] == null
        ? null
        : DateTime.parse(data['measured'] as String),
  );
}

bool validPrayerAngle(double value) => value > 0 && value <= 30;

class PrayerConfig {
  static const maxAdjustmentMinutes = 180;

  static bool validAdjustment(int minutes) =>
      minutes >= -maxAdjustmentMinutes && minutes <= maxAdjustmentMinutes;

  PrayerConfig({
    this.location,
    this.method = PrayerMethod.automatic,
    this.customFajrAngle = 18,
    this.customIshaAngle = 17,
    this.customIshaInterval = 0,
    this.hanafi = false,
    this.highLatitude = 'recommended',
    Map<String, int> adjustments = const {},
    this.notifications = false,
    this.fridayEnabled,
    this.ongoingNotification = false,
    this.ongoingCountdown = true,
    this.beforeMinutes = 15,
    this.afterMinutes = 0,
    this.adhanVolume = 100,
    this.showAdhanScreen = true,
    this.stopAdhanOnFlip = true,
    this.stopAdhanOnKey = true,
    this.iqamaMinutes = 15,
    this.defaultAlert = const PrayerAlert(),
    this.reminderLanguage = 'auto',
    this.reminderDialect = PrayerReminderDialect.palestinian,
    PrayerReminderSound reminderSound = PrayerReminderSound.prayerNow,
    Map<String, PrayerAlert> alerts = const {},
    List<String> enabledPrayers = const [
      'fajr',
      'dhuhr',
      'asr',
      'maghrib',
      'isha',
    ],
  }) : reminderSound = reminderSound == PrayerReminderSound.defaultVoice
           ? PrayerReminderSound.prayerNow
           : reminderSound,
       alerts = Map.unmodifiable(alerts),
       adjustments = Map.unmodifiable(adjustments),
       enabledPrayers = List.unmodifiable(enabledPrayers) {
    if (!validPrayerAngle(customFajrAngle) ||
        !validPrayerAngle(customIshaAngle) ||
        customIshaInterval < 0 ||
        customIshaInterval > 180 ||
        !['auto', 'ar', 'en'].contains(reminderLanguage) ||
        iqamaMinutes < 0 ||
        iqamaMinutes > 60 ||
        adhanVolume < 0 ||
        adhanVolume > 100 ||
        alerts.keys.any((k) => !PrayerName.values.any((p) => p.name == k)) ||
        !['recommended', 'middle', 'seventh', 'angle'].contains(highLatitude) ||
        beforeMinutes < 0 ||
        beforeMinutes > 60 ||
        afterMinutes < 0 ||
        afterMinutes > 30 ||
        adjustments.entries.any(
          (e) =>
              !PrayerName.values.any((p) => p.name == e.key) ||
              !validAdjustment(e.value),
        ) ||
        enabledPrayers.toSet().length != enabledPrayers.length ||
        enabledPrayers.any(
          (key) => !PrayerName.values.any((p) => p.name == key),
        )) {
      throw const FormatException('Invalid prayer preferences');
    }
  }
  final PrayerLocation? location;
  final PrayerMethod method;
  final double customFajrAngle, customIshaAngle;
  final int customIshaInterval;
  final bool hanafi, notifications;
  final bool? fridayEnabled;
  bool get fridayActive =>
      fridayEnabled ?? enabledPrayers.contains(PrayerName.dhuhr.name);
  final bool ongoingNotification, ongoingCountdown;
  final String highLatitude;
  final Map<String, int> adjustments;
  final int beforeMinutes, afterMinutes, adhanVolume, iqamaMinutes;
  final bool showAdhanScreen, stopAdhanOnFlip, stopAdhanOnKey;
  final PrayerAlert defaultAlert;
  final String reminderLanguage;
  final PrayerReminderDialect reminderDialect;
  final PrayerReminderSound reminderSound;
  final List<String> enabledPrayers;
  final Map<String, PrayerAlert> alerts;
  PrayerAlert alert(PrayerName name) =>
      alerts[name.name] ??
      (name == PrayerName.sunrise
          ? const PrayerAlert(mode: PrayerAlertMode.chime, full: false)
          : defaultAlert);
  PrayerConfig copyWith({
    PrayerLocation? location,
    bool clearLocation = false,
    PrayerMethod? method,
    double? customFajrAngle,
    double? customIshaAngle,
    int? customIshaInterval,
    bool? hanafi,
    String? highLatitude,
    Map<String, int>? adjustments,
    bool? notifications,
    bool? fridayEnabled,
    bool? ongoingNotification,
    bool? ongoingCountdown,
    int? beforeMinutes,
    int? afterMinutes,
    int? adhanVolume,
    int? iqamaMinutes,
    bool? showAdhanScreen,
    bool? stopAdhanOnFlip,
    bool? stopAdhanOnKey,
    PrayerAlert? defaultAlert,
    String? reminderLanguage,
    PrayerReminderDialect? reminderDialect,
    PrayerReminderSound? reminderSound,
    List<String>? enabledPrayers,
    Map<String, PrayerAlert>? alerts,
  }) => PrayerConfig(
    location: clearLocation ? null : location ?? this.location,
    method: method ?? this.method,
    customFajrAngle: customFajrAngle ?? this.customFajrAngle,
    customIshaAngle: customIshaAngle ?? this.customIshaAngle,
    customIshaInterval: customIshaInterval ?? this.customIshaInterval,
    hanafi: hanafi ?? this.hanafi,
    highLatitude: highLatitude ?? this.highLatitude,
    adjustments: adjustments ?? this.adjustments,
    fridayEnabled: fridayEnabled ?? this.fridayEnabled,
    notifications: notifications ?? this.notifications,
    ongoingNotification: ongoingNotification ?? this.ongoingNotification,
    ongoingCountdown: ongoingCountdown ?? this.ongoingCountdown,
    beforeMinutes: beforeMinutes ?? this.beforeMinutes,
    afterMinutes: afterMinutes ?? this.afterMinutes,
    adhanVolume: adhanVolume ?? this.adhanVolume,
    iqamaMinutes: iqamaMinutes ?? this.iqamaMinutes,
    showAdhanScreen: showAdhanScreen ?? this.showAdhanScreen,
    stopAdhanOnFlip: stopAdhanOnFlip ?? this.stopAdhanOnFlip,
    stopAdhanOnKey: stopAdhanOnKey ?? this.stopAdhanOnKey,
    defaultAlert: defaultAlert ?? this.defaultAlert,
    reminderLanguage: reminderLanguage ?? this.reminderLanguage,
    reminderDialect: reminderDialect ?? this.reminderDialect,
    reminderSound: reminderSound ?? this.reminderSound,
    enabledPrayers: enabledPrayers ?? this.enabledPrayers,
    alerts: alerts ?? this.alerts,
  );
  Map<String, Object?> toJson() => {
    'location': location?.toJson(),
    'method': method.name,
    'customFajrAngle': customFajrAngle,
    'customIshaAngle': customIshaAngle,
    'customIshaInterval': customIshaInterval,
    'hanafi': hanafi,
    'highLatitude': highLatitude,
    'adjustments': adjustments,
    'fridayEnabled': fridayEnabled,
    'notifications': notifications,
    'ongoingNotification': ongoingNotification,
    'ongoingCountdown': ongoingCountdown,
    'before': beforeMinutes,
    'after': afterMinutes,
    'adhanVolume': adhanVolume,
    'iqamaMinutes': iqamaMinutes,
    'showAdhanScreen': showAdhanScreen,
    'stopAdhanOnFlip': stopAdhanOnFlip,
    'stopAdhanOnKey': stopAdhanOnKey,
    'defaultAlert': defaultAlert.toJson(),
    'reminderLanguage': reminderLanguage,
    'reminderDialect': reminderDialect.name,
    'reminderSound': reminderSound.name,
    'prayers': enabledPrayers,
    'alerts': alerts.map((key, value) => MapEntry(key, value.toJson())),
  };
  factory PrayerConfig.fromJson(Map data) => PrayerConfig(
    location: data['location'] == null
        ? null
        : PrayerLocation.fromJson(data['location'] as Map),
    method: PrayerMethod.values.byName(data['method'] as String),
    customFajrAngle: (data['customFajrAngle'] as num?)?.toDouble() ?? 18,
    customIshaAngle: (data['customIshaAngle'] as num?)?.toDouble() ?? 17,
    customIshaInterval: data['customIshaInterval'] as int? ?? 0,
    hanafi: data['hanafi'] as bool,
    highLatitude: data['highLatitude'] as String,
    adjustments: Map<String, int>.from(data['adjustments'] as Map),
    fridayEnabled: data['fridayEnabled'] as bool?,
    notifications: data['notifications'] as bool,
    ongoingNotification: data['ongoingNotification'] as bool? ?? false,
    ongoingCountdown: data['ongoingCountdown'] as bool? ?? true,
    beforeMinutes: data['before'] as int,
    afterMinutes: data['after'] as int,
    reminderLanguage: data['reminderLanguage'] as String? ?? 'auto',
    reminderDialect: PrayerReminderDialect.values.byName(
      data['reminderDialect'] as String? ?? 'palestinian',
    ),
    reminderSound: PrayerReminderSound.values.byName(
      data['reminderSound'] as String? ?? 'prayerNow',
    ),
    adhanVolume: data['adhanVolume'] as int? ?? 100,
    iqamaMinutes: data['iqamaMinutes'] as int? ?? 15,
    showAdhanScreen: data['showAdhanScreen'] as bool? ?? true,
    stopAdhanOnFlip: data['stopAdhanOnFlip'] as bool? ?? true,
    stopAdhanOnKey: data['stopAdhanOnKey'] as bool? ?? true,
    defaultAlert: data['defaultAlert'] == null
        ? const PrayerAlert(
            mode: PrayerAlertMode.chime,
            voice: 'nusuk-1',
            full: false,
          )
        : PrayerAlert.fromJson(data['defaultAlert'] as Map),
    enabledPrayers: List<String>.from(data['prayers'] as List),
    alerts: (data['alerts'] as Map? ?? {}).map(
      (key, value) =>
          MapEntry(key as String, PrayerAlert.fromJson(value as Map)),
    ),
  );
}

class PrayerMoment {
  const PrayerMoment(this.name, this.time);
  final PrayerName name;
  final tz.TZDateTime time;
  String get label => prayerClockLabel(time);
}

class PrayerDay {
  const PrayerDay(this.date, this.moments);
  final tz.TZDateTime date;
  final List<PrayerMoment> moments;
  Iterable<PrayerMoment> get obligatory =>
      moments.where((m) => m.name != PrayerName.sunrise);
}

PrayerDay calculatePrayerDay(PrayerConfig config, DateTime instant) {
  final place = config.location;
  if (place == null) throw StateError('Location required');
  final local = tz.TZDateTime.from(instant, place.timeZone);
  final coordinates = adhan.Coordinates(place.latitude, place.longitude);
  final params = config.method.parameters(location: place)
    ..madhab = config.hanafi ? adhan.Madhab.hanafi : adhan.Madhab.shafi
    ..highLatitudeRule = switch (config.highLatitude) {
      'middle' => adhan.HighLatitudeRule.middleOfTheNight,
      'seventh' => adhan.HighLatitudeRule.seventhOfTheNight,
      'angle' => adhan.HighLatitudeRule.twilightAngle,
      _ => adhan.HighLatitudeRule.recommended(coordinates),
    };
  if (config.method == PrayerMethod.custom) {
    params.fajrAngle = config.customFajrAngle;
    params.ishaAngle = config.customIshaAngle;
    params.ishaInterval = config.customIshaInterval;
  }
  for (final prayer in PrayerName.values) {
    params.adjustments[adhan.Prayer.values.byName(prayer.name)] =
        config.adjustments[prayer.name] ?? 0;
  }
  final times = adhan.PrayerTimes(
    coordinates: coordinates,
    date: DateTime(local.year, local.month, local.day),
    calculationParameters: params,
  );
  final raw = [
    times.fajr,
    times.sunrise,
    times.dhuhr,
    times.asr,
    times.maghrib,
    times.isha,
  ];
  final moments = List.generate(
    6,
    (i) => PrayerMoment(
      PrayerName.values[i],
      tz.TZDateTime.from(raw[i], place.timeZone),
    ),
  );
  // A polar calculation may be unresolved. Never fill gaps with another city.
  if (moments.any((p) => p.time.difference(local).inDays.abs() > 2)) {
    throw const FormatException('Unresolved prayer day');
  }
  return PrayerDay(
    tz.TZDateTime(place.timeZone, local.year, local.month, local.day),
    List.unmodifiable(moments),
  );
}

PrayerMoment nextPrayer(PrayerConfig config, DateTime instant) {
  final today = calculatePrayerDay(config, instant);
  final candidates = [...today.obligatory];
  // The previous civil day's Isha can fall after midnight at high latitudes.
  for (final offset in [-1, 1]) {
    final date = tz.TZDateTime(
      today.date.location,
      today.date.year,
      today.date.month,
      today.date.day + offset,
      12,
    );
    candidates.addAll(calculatePrayerDay(config, date).obligatory);
  }
  candidates.sort((a, b) => a.time.compareTo(b.time));
  return candidates.firstWhere((m) => m.time.isAfter(instant));
}

double qiblaBearing(PrayerLocation place) {
  if (distanceMetres(place.latitude, place.longitude, 21.4225241, 39.8261818) <
      20) {
    throw const FormatException('At Kaaba: bearing is undefined');
  }
  return adhan.Qibla.qibla(adhan.Coordinates(place.latitude, place.longitude));
}

double headingDifference(double target, double heading) =>
    ((target - heading + 540) % 360) - 180;

String prayerClockLabel(DateTime time) =>
    '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')} ${time.hour < 12 ? 'ص' : 'م'}';

String prayerGregorianDate(DateTime time) {
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  return '${time.day} ${months[time.month - 1]} ${time.year}';
}

Map<String, tz.TZDateTime> additionalPrayerTimes(
  PrayerConfig config,
  DateTime now,
) {
  if (config.location == null) return {};
  try {
    final day = calculatePrayerDay(config, now),
        zone = config.location!.timeZone;
    final next = calculatePrayerDay(
      config,
      tz.TZDateTime(zone, day.date.year, day.date.month, day.date.day + 1, 12),
    );
    final sunset = day.moments
        .firstWhere((m) => m.name == PrayerName.maghrib)
        .time;
    final fajr = next.moments.firstWhere((m) => m.name == PrayerName.fajr).time;
    final sunrise = day.moments
        .firstWhere((m) => m.name == PrayerName.sunrise)
        .time;
    final night = fajr.difference(sunset);
    if (night <= Duration.zero) return {};
    return {
      'الضحى (تقريبي)': sunrise.add(const Duration(minutes: 20)),
      'منتصف الليل': sunset.add(
        Duration(milliseconds: night.inMilliseconds ~/ 2),
      ),
      'الثلث الأخير من الليل': sunset.add(
        Duration(milliseconds: night.inMilliseconds * 2 ~/ 3),
      ),
    };
  } catch (_) {
    return {};
  }
}

double distanceMetres(double lat1, double lng1, double lat2, double lng2) {
  double r(double d) => d * math.pi / 180;
  final a =
      math.pow(math.sin(r(lat2 - lat1) / 2), 2) +
      math.cos(r(lat1)) *
          math.cos(r(lat2)) *
          math.pow(math.sin(r(lng2 - lng1) / 2), 2);
  return 6371000 *
      2 *
      math.atan2(math.sqrt(a.clamp(0, 1)), math.sqrt((1 - a).clamp(0, 1)));
}

String prayerHijriDate(DateTime date, {int correction = 0}) {
  const months = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];
  final parts = prayerHijriParts(date, correction: correction);
  return parts == null
      ? '${date.year}/${date.month}/${date.day}'
      : '${parts.day} ${months[parts.month - 1]} ${parts.year} هـ';
}

({int day, int month, int year})? prayerHijriParts(
  DateTime date, {
  int correction = 0,
}) {
  try {
    final civil = DateTime.utc(
      date.year,
      date.month,
      date.day + correction.clamp(-3, 3),
    );
    final h = HijriCalendar.fromDate(civil);
    if (h.hMonth < 1 || h.hMonth > 12 || h.hDay < 1 || h.hDay > 30) {
      return null;
    }
    return (day: h.hDay, month: h.hMonth, year: h.hYear);
  } catch (_) {
    return null;
  }
}
