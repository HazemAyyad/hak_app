import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:timezone/timezone.dart' as tz;

import '../prayer/data/prayer_models.dart';

class HomeWidgetBridge {
  HomeWidgetBridge(this.onOpen);

  static const channel = MethodChannel(
    'com.haqfoundation.haq_app/home_widgets',
  );
  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final void Function(String) onOpen;
  Map<String, Object?>? _metadata;
  String? _scheduleKey;
  String? _configKey;
  int _revision = 0;
  bool _disposed = false;
  bool _ready = false;

  void start() {
    if (!available) return;
    channel.setMethodCallHandler((call) async {
      if (_ready && call.method == 'routeAvailable') await openPending();
    });
  }

  Future<void> openPending() async {
    if (!available || _disposed) return;
    _ready = true;
    final route = await _invoke<String>('takeRoute');
    if (!_disposed && route != null) onOpen(route);
  }

  void publish({
    required String language,
    required String scope,
    required String? surah,
    required int? page,
    required int dayStart,
    required int nightStart,
    required int hijriOffset,
    required PrayerConfig? prayer,
    required DateTime now,
  }) {
    if (!available || _disposed) return;
    final location = prayer?.location;
    final metadata = <String, Object?>{
      'language': language,
      'scope': scope,
      'surah': surah,
      'page': page,
      'dayStart': dayStart,
      'nightStart': nightStart,
      'hijriOffset': hijriOffset,
      'zone': location?.zone,
      'city': location?.city ?? location?.label,
    };
    if (!mapEquals(_metadata, metadata)) {
      _metadata = metadata;
      unawaited(_invoke<void>('metadata', jsonEncode(metadata)));
    }
    final local = location == null
        ? now
        : tz.TZDateTime.from(now, location.timeZone);
    final key = jsonEncode([
      scope,
      if (location != null) ...[
        local.year,
        local.month,
        local.day,
        location.zone,
        location.latitude,
        location.longitude,
        prayer!.method.name,
        prayer.hanafi,
        prayer.highLatitude,
        prayer.customFajrAngle,
        prayer.customIshaAngle,
        prayer.customIshaInterval,
        for (final name in PrayerName.values)
          prayer.adjustments[name.name] ?? 0,
      ],
    ]);
    if (key == _scheduleKey) return;
    _scheduleKey = key;
    final revision = ++_revision;
    if (location == null) {
      _configKey = null;
      unawaited(
        _invoke<void>('schedule', jsonEncode({'scope': scope, 'days': []})),
      );
      return;
    }
    unawaited(_publishSchedule(prayer!, scope, now, revision));
  }

  Future<void> _publishSchedule(
    PrayerConfig prayer,
    String scope,
    DateTime now,
    int revision,
  ) async {
    // Old times belong to the previous calculation/location until the new
    // snapshot has finished. Clear them immediately for that configuration.
    final location = prayer.location!;
    final config = jsonEncode({
      ...PrayerConfig().toJson(),
      'location': {
        'lat': location.latitude,
        'lng': location.longitude,
        'zone': location.zone,
        'label': 'Haq',
      },
      'method': prayer.method.name,
      'hanafi': prayer.hanafi,
      'highLatitude': prayer.highLatitude,
      'adjustments': {
        for (final name in PrayerName.values)
          name.name: prayer.adjustments[name.name] ?? 0,
      },
      'customFajrAngle': prayer.customFajrAngle,
      'customIshaAngle': prayer.customIshaAngle,
      'customIshaInterval': prayer.customIshaInterval,
    });
    final configKey = '$scope:$config';
    if (configKey != _configKey) {
      _configKey = configKey;
      await _invoke<void>(
        'schedulePending',
        jsonEncode({'scope': scope, 'config': config}),
      );
    }
    if (_disposed || revision != _revision) return;
    try {
      final days = await compute(buildHomeWidgetSchedule, (
        config: config,
        start: now.millisecondsSinceEpoch,
      ));
      if (!_disposed && revision == _revision) {
        await _invoke<void>(
          'schedule',
          jsonEncode({'scope': scope, 'config': config, 'days': days}),
        );
      }
    } catch (_) {
      if (!_disposed && revision == _revision) _scheduleKey = null;
    }
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void dispose() {
    _disposed = true;
    if (available) channel.setMethodCallHandler(null);
  }
}

// Include yesterday because a high-latitude Isha can fall after midnight.
List<List<Object?>> buildHomeWidgetSchedule(({String config, int start}) args) {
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

@pragma('vm:entry-point')
Future<void> refreshHomeWidgetSchedule() async {
  // The native widget host supplies the stored calculation configuration.
  // No account, location or plugin initialization is needed in this isolate.
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final args = await HomeWidgetBridge.channel
        .invokeMapMethod<String, Object?>('refreshArgs');
    if (args == null) return;
    final config = args['config'] as String;
    final days = await compute(buildHomeWidgetSchedule, (
      config: config,
      start: args['now'] as int,
    ));
    await HomeWidgetBridge.channel.invokeMethod<void>(
      'refreshDone',
      jsonEncode({'scope': args['scope'], 'config': config, 'days': days}),
    );
  } catch (_) {
    await HomeWidgetBridge.channel.invokeMethod<void>('refreshDone');
  }
}
