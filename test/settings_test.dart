import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/localization/interface_messages.dart';
import 'package:haq_app/features/adhkar/data/adhkar_repository.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart';
import 'package:haq_app/features/religious_activity/data/activity_controller.dart';
import 'package:haq_app/features/religious_activity/data/activity_models.dart';
import 'package:haq_app/features/religious_activity/data/activity_store.dart';
import 'package:haq_app/features/settings/data/app_settings.dart';
import 'package:haq_app/features/settings/data/reminder_controller.dart';
import 'package:haq_app/features/settings/data/reminder_plan.dart';
import 'package:haq_app/features/prayer/data/prayer_controller.dart';
import 'package:haq_app/features/prayer/data/prayer_models.dart';
import 'package:haq_app/features/prayer/data/adhan_library.dart';
import 'package:haq_app/features/prayer/data/prayer_alert.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late SharedPreferences prefs;
  late AppSettings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    settings = AppSettings(prefs, 'guest');
  });
  tearDown(() => settings.dispose());
  test('fresh install never enables or requests notifications implicitly', () {
    expect(settings.flag('enabled'), false);
    expect(settings.flag('smart'), false);
    expect(settings.flag('friday'), true);
    expect(reminderPlan(settings, [], []), isEmpty);
  });
  test(
    'accepted writes finish in their original scope even if the page or account closes immediately',
    () async {
      final closing = AppSettings(prefs, 'account.91');
      final pending = [
        closing.set('morning', true),
        closing.set('morning.time', 500),
      ];
      closing.dispose();
      await Future.wait(pending);
      final reopened = AppSettings(prefs, 'account.91');
      expect(reopened.flag('morning'), true);
      expect(reopened.time('morning'), 500);
      expect(settings.flag('morning'), false);
      reopened.dispose();
    },
  );
  test(
    'concurrent changes serialize durably and reopen without losing other preferences',
    () async {
      await prefs.setString('quran.settings', 'preserve');
      await prefs.setString('sakinah.settings.guest', 'preserve');
      await Future.wait([
        settings.set('morning', true),
        settings.set('morning.time', 371),
        settings.set('snooze', 30),
        settings.set('showSmartSnooze', false),
      ]);
      await prefs.reload();
      final reopened = AppSettings(prefs, 'guest');
      expect(reopened.flag('morning'), true);
      expect(reopened.time('morning'), 371);
      expect(reopened.number('snooze', 10), 30);
      expect(reopened.flag('showSmartSnooze'), isFalse);
      final other = AppSettings(prefs, 'account.92');
      expect(other.flag('showSmartSnooze'), isTrue);
      other.dispose();
      expect(prefs.getString('quran.settings'), 'preserve');
      expect(prefs.getString('sakinah.settings.guest'), 'preserve');
      reopened.dispose();
    },
  );
  test(
    'guest and accounts have isolated settings; reset preserves religious data',
    () async {
      await settings.set('enabled', true);
      final account = AppSettings(prefs, 'account.42');
      expect(account.flag('enabled'), false);
      await account.set('hijriOffset', 3);
      await prefs.setString('religious.state.v1.guest', 'retained');
      await settings.reset();
      expect(settings.flag('enabled'), false);
      expect(account.number('hijriOffset', 0), 3);
      expect(prefs.getString('religious.state.v1.guest'), 'retained');
      account.dispose();
    },
  );
  test(
    'invalid values are rejected; damaged persisted values do not leak into native plan',
    () async {
      for (final (key, value) in [
        ('morning.time', 1440),
        ('hijriOffset', 4),
        ('frequency', 0),
        ('snooze', 0),
        ('fontSize', 100),
        ('content', ['bad/id']),
        ('type', 'fake'),
      ]) {
        expect(() => settings.set(key, value), throwsArgumentError);
      }
      await prefs.setString(
        'app.settings.v1.account.1',
        '{"frequency":-30,"type":"fake","content":["dhikr:1"],"sound":"yes"}',
      );
      final repaired = AppSettings(prefs, 'account.1');
      expect(repaired.number('frequency', 5), 5);
      expect(repaired.text('type', 'center'), 'center');
      expect(repaired.content, ['dhikr:1']);
      expect(repaired.flag('sound'), true);
      repaired.dispose();
    },
  );
  test('malformed JSON is retained until explicit reset', () async {
    await prefs.setString('app.settings.v1.account.2', '{broken');
    final corrupt = AppSettings(prefs, 'account.2');
    await corrupt.set('enabled', true);
    expect(corrupt.error, isNotNull);
    expect(prefs.getString('app.settings.v1.account.2'), '{broken');
    await corrupt.reset();
    expect(corrupt.error, isNull);
    await corrupt.set('enabled', true);
    expect(corrupt.flag('enabled'), true);
    corrupt.dispose();
  });
  test(
    'select all persists the full catalog beyond fifty without truncation',
    () async {
      final ids = List.generate(267, (i) => 'dhikr:$i');
      await settings.set('content', ids);
      await prefs.reload();
      final reopened = AppSettings(prefs, 'guest');
      expect(reopened.content, ids);
      expect(
        () => settings.set(
          'content',
          List.generate(AppSettings.maxContent + 1, (i) => 'dhikr:$i'),
        ),
        throwsArgumentError,
      );
      reopened.dispose();
    },
  );
  test(
    'daily and smart jobs retain stable identities across edits and toggles',
    () async {
      await settings.set('enabled', true);
      await settings.set('morning', true);
      await settings.set('friday', true);
      await settings.set('smart', true);
      expect(settings.content.length, 59);
      expect(reminderPlan(settings, [], []).length, 2);
      await settings.set('content', <String>[]);
      expect(reminderPlan(settings, [], []).length, 1);
      final before = reminderPlan(settings, [], []).map((e) => e.id).toList();
      await settings.set('morning.time', 720);
      final plan = reminderPlan(settings, [], []);
      expect(plan.map((e) => e.id), before);
      expect(plan.firstWhere((e) => e.title == 'أذكار الصباح').minute, 720);
      expect(plan.any((job) => job.route == 'friday'), isFalse);
      await settings.set('content', ['dhikr:1']);
      expect(
        reminderPlan(settings, [], []).where((e) => e.interval != null).length,
        1,
      );
      await settings.set('enabled', false);
      expect(reminderPlan(settings, [], []), isEmpty);
    },
  );
  test(
    'timed dhikr defaults to silent for morning and evening and keeps the matching reader',
    () async {
      await settings.set('enabled', true);
      for (final kind in [
        'morning',
        'evening',
        'sleep',
        'dailyWird',
        'friday',
      ]) {
        await settings.set(kind, true);
      }
      var plan = reminderPlan(settings, [], []);
      for (final kind in ['morning', 'evening', 'sleep']) {
        final job = plan.singleWhere((j) => j.id == 'guest:$kind');
        expect(job.route, 'adhkar-$kind');
        expect(job.alertMode, kind == 'sleep' ? 'dhikr' : 'silent');
        expect(job.voice, 'dhikr-$kind');
        expect(job.showAdhanScreen, kind == 'sleep');
        expect(job.volume, kind == 'sleep' ? 100 : 0);
        expect(job.at, isNull); // Must remain a daily wall-clock job.
      }
      expect(plan.singleWhere((j) => j.route == 'quran').alertMode, isNull);
      await settings.set('morning.delivery', 'voice');
      await settings.set('evening.delivery', 'recitation');
      plan = reminderPlan(settings, [], []);
      final morning = plan.singleWhere((j) => j.route == 'adhkar-morning');
      expect(morning.dhikrSound, 'shami');
      expect(morning.dhikrRecitation, isNull);
      expect(
        plan.singleWhere((j) => j.route == 'adhkar-evening').dhikrDelivery,
        'recitation',
      );
      await settings.set('morning.delivery', 'silent');
      await settings.set('evening.delivery', 'silent');
      await settings.set('sound', false);
      plan = reminderPlan(settings, [], []);
      expect(
        plan.where((j) => j.alertMode == 'dhikr').every((j) => j.volume == 0),
        true,
      );
      await settings.set('evening', false);
      expect(
        reminderPlan(settings, [], []).any((j) => j.voice == 'dhikr-evening'),
        false,
      );
    },
  );
  test(
    'each dhikr sound persists independently without changing alarm identity or time',
    () async {
      await settings.set('enabled', true);
      for (final kind in ['morning', 'evening', 'sleep']) {
        await settings.set(kind, true);
      }
      final before = reminderPlan(settings, [], []);
      await settings.set('morning.sound', 'light');
      await settings.set(
        'morning.recitation',
        'dhikr-0123456789abcdef-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      );
      await settings.set(
        'evening.sound',
        'dhikr-0123456789abcdef-0123456789abcdef0123456789abcdef',
      );
      final reopened = AppSettings(prefs, 'guest');
      final plan = reminderPlan(reopened, [], []);
      expect(plan.map((j) => j.id), before.map((j) => j.id));
      expect(plan.map((j) => j.minute), before.map((j) => j.minute));
      expect(
        plan
            .singleWhere((j) => j.voice == 'dhikr-morning')
            .toJson()['dhikrRecitation'],
        'dhikr-0123456789abcdef-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      );
      expect(
        plan.singleWhere((j) => j.voice == 'dhikr-evening').dhikrRecitation,
        'default',
      );
      expect(
        () => AppSettings.validate('sleep.recitation', 'light'),
        throwsArgumentError,
      );
      expect(
        plan
            .singleWhere((j) => j.voice == 'dhikr-morning')
            .toJson()['dhikrSound'],
        'light',
      );
      expect(
        plan.singleWhere((j) => j.voice == 'dhikr-evening').dhikrSound,
        startsWith('dhikr-'),
      );
      expect(
        plan.singleWhere((j) => j.voice == 'dhikr-sleep').dhikrSound,
        'default',
      );
      expect(
        () => AppSettings.validate('morning.sound', '../file.mp3'),
        throwsArgumentError,
      );
      expect(
        () => AppSettings.validate('friday.sound', 'light'),
        throwsArgumentError,
      );
      reopened.dispose();
    },
  );
  test(
    'khatma schedule expires, archives and completes by cycle, and can be cancelled',
    () async {
      await settings.set('enabled', true);
      final id = operationId(), epoch = operationId();
      QuranKhatma khatma({bool? archived, int? time = 480}) => QuranKhatma(
        id: id,
        title: 'ختمتي',
        startDate: '2026-10-26',
        endDate: '2026-11-26',
        epoch: epoch,
        archived: archived,
        reminderMinutes: time,
      );
      final plan = reminderPlan(settings, [khatma()], []);
      expect(plan.single.start, '2026-10-26');
      expect(plan.single.end, '2026-11-26');
      expect(reminderPlan(settings, [khatma(archived: true)], []), isEmpty);
      expect(reminderPlan(settings, [khatma(time: null)], []), isEmpty);
      final event = ReligiousActivityEvent(
        id: operationId(),
        deviceId: operationId(),
        sessionId: id,
        subjectId: 'khatma:complete',
        epoch: epoch,
        kind: ActivityKind.complete,
        amount: 0,
        occurredAt: DateTime.utc(2026, 10, 26),
        day: '2026-10-26',
        utcOffsetMinutes: 120,
      );
      expect(reminderPlan(settings, [khatma()], [event]), isEmpty);
      final restarted = QuranKhatma(
        id: id,
        title: 'دورة جديدة',
        startDate: '2026-10-26',
        endDate: '2026-11-26',
        epoch: operationId(),
        reminderMinutes: 480,
      );
      expect(
        reminderPlan(settings, [restarted], [event]).single.id,
        isNot(plan.single.id),
      );
    },
  );
  test(
    'khatma weekday reminders carry an independent overlay choice',
    () async {
      await settings.set('enabled', true);
      final k = QuranKhatma(
        id: operationId(),
        title: 'ختمتي',
        startDate: '2026-10-26',
        endDate: '2026-11-26',
        reminderMinutes: 450,
        reminderWeekdays: [1, 3, 7],
        reminderOverlay: true,
      );
      final jobs = reminderPlan(settings, [k], []);
      expect(jobs.map((j) => j.weekday).toSet(), {1, 3, 7});
      expect(jobs.map((j) => j.id).toSet().length, 3);
      expect(
        jobs.every((j) => j.minute == 450 && j.toJson()['overlay'] == true),
        true,
      );
      expect(
        jobs.every((j) => j.start == k.startDate && j.end == k.endDate),
        true,
      );
      expect(reminderPlan(settings, [k.copyWith(archived: true)], []), isEmpty);
      final daily = reminderPlan(settings, [
        k.copyWith(
          reminderWeekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderOverlay: false,
        ),
      ], []);
      expect(daily, hasLength(1));
      expect(daily.single.weekday, isNull);
      expect(daily.single.toJson().containsKey('overlay'), false);
    },
  );
  test(
    'time appearance persists, crosses midnight, and manual mode overrides schedule',
    () async {
      var now = DateTime(2026, 10, 26, 5, 59);
      final appearance = AppAppearance(prefs, clock: () => now);
      await appearance.setTimed(true);
      expect(appearance.effectiveMode, ThemeMode.dark);
      now = DateTime(2026, 10, 26, 6);
      expect(appearance.effectiveMode, ThemeMode.light);
      await appearance.setSchedule(day: 1200, night: 360);
      expect(appearance.effectiveMode, ThemeMode.dark);
      now = DateTime(2026, 10, 26, 23);
      expect(appearance.effectiveMode, ThemeMode.light);
      final reopened = AppAppearance(prefs, clock: () => now);
      expect(reopened.timed, true);
      expect(reopened.dayStart, 1200);
      await reopened.setMode(ThemeMode.system);
      expect(reopened.timed, false);
      expect(reopened.effectiveMode, ThemeMode.system);
      expect(
        () => appearance.setSchedule(day: 500, night: 500),
        throwsArgumentError,
      );
      appearance.dispose();
      reopened.dispose();
    },
  );

  group('native-channel reconciliation using real account-scoped SQLite', () {
    const channel = MethodChannel('test.haq.reminders');
    late QuranController quran;
    late ReligiousActivityStore store;
    late ReligiousActivityController activity;
    late ReminderController c;
    late List<MethodCall> calls;
    late bool reject;
    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      final repo = QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      quran = QuranController(initialRepository: repo, preferences: prefs);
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
      calls = [];
      reject = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'replace' && reject) {
              throw PlatformException(code: 'schedule');
            }
            if (call.method == 'status') {
              return {
                'platform': 'android',
                'allowed': false,
                'overlay': false,
                'pending': 0,
              };
            }
            return null;
          });
      final catalog = AdhkarRepository.fromJson(
        jsonDecode(File('assets/religious/adhkar.json').readAsStringSync())
            as Map<String, dynamic>,
        repo,
      );
      c = ReminderController(activity, catalog, channel: channel);
      await c.initialize();
    });
    tearDown(() async {
      await c.flush();
      c.dispose();
      activity.dispose();
      quran.dispose();
      await store.close();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
    test(
      'startup never prompts; denial remains real and repeated refresh is idempotent',
      () async {
        expect(calls.any((e) => e.method == 'requestPermission'), false);
        expect(c.device.allowed, false);
        final before = calls.where((e) => e.method == 'replace').length;
        await c.reconcile();
        await c.reconcile();
        expect(calls.where((e) => e.method == 'replace').length, before);
        expect(c.content.length, greaterThan(200));
      },
    );
    test(
      'floating preview sends current appearance without replacing reminders',
      () async {
        await c.settings.set('showSmartSnooze', false);
        await c.settings.set('animation', 'vertical');
        await c.settings.set('position', 'bottom');
        await c.settings.set('effects', true);
        final before = calls.length;
        expect(await c.previewFloating('رَبِّ اشْرَحْ لِي صَدْرِي'), isTrue);
        final call = calls.skip(before).single;
        expect(call.method, 'previewFloating');
        expect(call.arguments, containsPair('animation', 'vertical'));
        expect(call.arguments, containsPair('showSmartSnooze', false));
        expect(call.arguments, containsPair('position', 'bottom'));
        expect(call.arguments, containsPair('effects', true));
        expect(
          call.arguments,
          containsPair('text', 'رَبِّ اشْرَحْ لِي صَدْرِي'),
        );
        expect(c.device.allowed, isFalse);
      },
    );
    test(
      'language replacement persists native labels and retains smart scripture bytes',
      () async {
        await c.settings.set('enabled', true);
        await c.settings.set('morning', true);
        final id = c.content.keys.first;
        final originalText = c.content[id];
        await c.settings.set('smart', true);
        await c.settings.set('content', [id]);
        await c.reconcile();
        final before =
            calls.lastWhere((call) => call.method == 'replace').arguments
                as Map;
        c.setInterfaceMessages(InterfaceMessages.bundled('en'));
        await c.reconcile();
        final after =
            calls.lastWhere((call) => call.method == 'replace').arguments
                as Map;
        expect((after['ui'] as Map)['locale'], 'en');
        expect(
          ((after['ui'] as Map)['strings'] as Map)['native.stopAdhan'],
          'Stop adhan',
        );
        expect(
          (after['jobs'] as List).map((job) => job['id']),
          (before['jobs'] as List).map((job) => job['id']),
        );
        expect(after['smartItems'], [originalText]);
        final replacements = calls
            .where((call) => call.method == 'replace')
            .length;
        c.setInterfaceMessages(InterfaceMessages.bundled('en'));
        await c.reconcile();
        expect(
          calls.where((call) => call.method == 'replace').length,
          replacements,
        );
      },
    );
    test(
      'saving settings and active khatma produces a replacement, archive cancels it',
      () async {
        await c.settings.set('enabled', true);
        final k = QuranKhatma(
          id: operationId(),
          title: 'ختمتي',
          startDate: '2026-10-26',
          endDate: '2026-10-30',
          reminderMinutes: 480,
        );
        await activity.save(k);
        await c.reconcile();
        final payload =
            calls.lastWhere((e) => e.method == 'replace').arguments as Map;
        expect((payload['jobs'] as List).single['title'], 'ورد الختمة');
        await activity.save(
          QuranKhatma(
            id: k.id,
            title: k.title,
            startDate: k.startDate,
            endDate: k.endDate,
            archived: true,
          ),
        );
        await c.reconcile();
        expect(
          (calls.lastWhere((e) => e.method == 'replace').arguments
              as Map)['jobs'],
          isEmpty,
        );
      },
    );
    test(
      'native failure preserves durable settings and retries rather than claiming success',
      () async {
        reject = true;
        await c.settings.set('enabled', true);
        await c.settings.set('morning', true);
        await c.reconcile();
        expect(c.error, isNotNull);
        expect(c.settings.flag('morning'), true);
        reject = false;
        await c.reconcile();
        expect(c.error, isNull);
      },
    );
    test(
      'published smart order reaches the scheduler while personal choices stay saved',
      () async {
        final items = c.catalog.items.values.take(3).toList();
        await c.settings.set('enabled', true);
        await c.settings.set('smart', true);
        await c.settings.set('ordered', false);
        await c.settings.set('content', [items[0].id]);
        await c.settings.set('snooze', 30);
        await c.settings.set('showSmartSnooze', false);
        c.setPublishedContent(c.catalog, [
          items[2].id,
          items[1].id,
        ], floatingSnoozeMinutes: 7);
        await c.reconcile();
        final published =
            calls.lastWhere((e) => e.method == 'replace').arguments as Map;
        expect(published['smartItems'], [items[2].text, items[1].text]);
        expect(published['ordered'], true);
        expect(published['floatingSnoozeMinutes'], 30);
        expect(published['snooze'], 30);
        expect(published['showSmartSnooze'], false);
        expect(c.settings.content, [items[0].id]);
        c.restoreBundledContent();
        await c.reconcile();
        final restored =
            calls.lastWhere((e) => e.method == 'replace').arguments as Map;
        expect(restored['smartItems'], [items[0].text]);
        expect(restored['ordered'], false);
        expect(restored['floatingSnoozeMinutes'], 30);
      },
    );
    test(
      'switch account clears old scope before replacing private content',
      () async {
        final personal = PersonalDhikr(
          id: operationId(),
          text: 'نص شخصي للاختبار',
          target: 1,
        );
        await activity.save(personal);
        await c.settings.set('enabled', true);
        await c.settings.set('smart', true);
        await c.settings.set('content', [personal.id]);
        await c.reconcile();
        expect(
          (calls.lastWhere((e) => e.method == 'replace').arguments
              as Map)['smartItems'],
          [personal.text],
        );
        quran.account.profile = {'id': 42};
        activity.changed(activity.scope);
        await c.reconcile();
        expect(c.settings.scope, 'account.42');
        expect(c.settings.flag('enabled'), false);
        final latest =
            calls.lastWhere((e) => e.method == 'replace').arguments as Map;
        expect(latest['scope'], 'account.42');
        expect(latest['smartItems'], isEmpty);
        expect(latest['jobs'], isEmpty);
        expect(c.content.containsKey(personal.id), false);
      },
    );
    test(
      'prayer UTC jobs require general enable and disappear when the location is cleared',
      () async {
        c.dispose();
        final prayer = PrayerController(
          prefs,
          scopeOf: () => activity.scope,
          account: quran.account,
          autoTick: false,
          clock: () => DateTime.utc(2026, 10, 26, 10),
        );
        addTearDown(prayer.dispose);
        final catalog = AdhkarRepository.fromJson(
          jsonDecode(File('assets/religious/adhkar.json').readAsStringSync())
              as Map<String, dynamic>,
          quran.repository!,
        );
        final audioFolder = await Directory.systemTemp.createTemp(
          'haq-default-adhan-',
        );
        final prepared = <String>[];
        final adhan = AdhanLibrary(
          directory: () async => audioFolder,
          preparePair: (id, full, short) async {
            prepared.add(id);
            return File(full).existsSync() &&
                short != null &&
                File(short).existsSync();
          },
        );
        addTearDown(() async {
          adhan.dispose();
          await audioFolder.delete(recursive: true);
        });
        c = ReminderController(
          activity,
          catalog,
          channel: channel,
          prayer: prayer,
          adhanLibrary: adhan,
        );
        await c.initialize();
        await prayer.save(
          PrayerConfig(
            location: PrayerLocation(
              latitude: 31.53,
              longitude: 35.1,
              zone: 'Asia/Hebron',
              label: 'اختبار',
            ),
            notifications: true,
            beforeMinutes: 10,
            afterMinutes: 5,
          ),
        );
        await c.reconcile();
        expect(
          (calls.lastWhere((e) => e.method == 'replace').arguments
              as Map)['jobs'],
          isEmpty,
        );
        await c.settings.set('enabled', true);
        await c.reconcile();
        final jobs =
            (calls.lastWhere((e) => e.method == 'replace').arguments
                    as Map)['jobs']
                as List;
        expect(
          jobs.where((e) => (e as Map)['route'] == 'friday'),
          hasLength(10),
        );
        expect(jobs.length, 220);
        expect(prayer.config.defaultAlert.mode, PrayerAlertMode.adhan);
        expect(prayer.config.defaultAlert.voice, 'nusuk-7');
        expect(prepared, contains('nusuk-7'));
        expect(jobs.every((e) => (e as Map)['at'] is int), true);
        await prayer.save(prayer.config.copyWith(clearLocation: true));
        await c.reconcile();
        expect(
          (calls.lastWhere((e) => e.method == 'replace').arguments
              as Map)['jobs'],
          isEmpty,
        );
      },
    );
    test(
      'unsupported native platform reports unavailable without losing configuration',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        await c.settings.set('enabled', true);
        await c.reconcile();
        expect(c.device.supported, false);
        expect(c.settings.flag('enabled'), true);
      },
    );
  });
}
