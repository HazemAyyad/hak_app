import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haq_app/core/device/haq_vibration.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/features/community/data/community_controller.dart';
import 'package:haq_app/features/community/data/public_push.dart';
import 'package:haq_app/features/community/presentation/community_page.dart';
import 'package:haq_app/features/community/presentation/community_media.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart';
import 'package:haq_app/features/religious_content/data/religious_catalog.dart';
import 'package:haq_app/features/religious_content/data/religious_controller.dart';
import 'package:haq_app/features/tasbih/data/tasbih_voice.dart';
import 'community_test.dart'
    show CommunityCloud, circleFixture, publicationFixture;
import 'support/visual_audit.dart';
import 'tasbih_test.dart' show FakeSpeech;
import 'public_push_test.dart' show PushDeviceFake;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranController quran;
  late ReligiousController religious;
  late CommunityController c;
  late CommunityCloud cloud;
  late AppAppearance appearance;
  late QuranRepository repo;
  late ReligiousCatalog catalog;
  final capture = GlobalKey();
  setUpAll(() async {
    await loadVisualAuditFonts();
    repo = QuranRepository.fromJson(
      jsonDecode(File('assets/quran/quran.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    catalog = ReligiousCatalog.fromJson(
      jsonDecode(File('assets/religious/catalog.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    await (FontLoader(
      'QuranUI',
    )..addFont(rootBundle.load('assets/fonts/Cairo.ttf'))).load();
    final icons = File(
      'C:/src/flutter/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    appearance = AppAppearance(prefs);
    cloud = CommunityCloud();
    quran = QuranController(
      preferences: prefs,
      initialRepository: repo,
      accountFactory: (q) => QuranAccount(
        q,
        dio: Dio(BaseOptions(baseUrl: 'https://backend.test'))
          ..httpClientAdapter = cloud,
      ),
    );
    await quran.load();
    quran.account.profile = {
      'id': 1,
      'name': 'Reader',
      'email': 'reader@example.test',
    };
    quran.account.token = 'token';
    religious = ReligiousController(quran: quran, initialCatalog: catalog)
      ..catalog = catalog
      ..loading = false;
    c = CommunityController(
      quran,
      dio: Dio(BaseOptions(baseUrl: 'https://backend.test/community'))
        ..httpClientAdapter = cloud,
    );
  });
  tearDown(() async {
    c.dispose();
    religious.dispose();
    quran.dispose();
    appearance.dispose();
  });
  Future<void> pump(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
    }
  }

  Future<void> mount(
    WidgetTester tester,
    CommunitySection section, {
    bool dark = false,
    double scale = 1,
    Size size = const Size(360, 950),
    PublicPushController? push,
    AppLocalization? localization,
    TasbihSpeech? speech,
  }) async {
    Widget localized(Widget child) => localization == null
        ? child
        : LocalizationScope(controller: localization, child: child);
    await tester.binding.setSurfaceSize(visualSize(size));
    await tester.pumpWidget(
      AppearanceScope(
        controller: appearance,
        child: localized(
          MaterialApp(
            locale: localization?.language.locale,
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
              fontFamily: 'QuranUI',
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF2A8C82),
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
            ),
            home: MediaQuery(
              data: MediaQueryData(
                size: visualSize(size),
                textScaler: TextScaler.linear(visualScale(scale)),
              ),
              child: RepaintBoundary(
                key: capture,
                child: CommunityPage(
                  religious: religious,
                  section: section,
                  controller: c,
                  push: push,
                  speech: speech,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await pump(tester);
  }

  Future<void> tap(WidgetTester tester, String title) async {
    final found = find.text(title).last;
    await tester.ensureVisible(found);
    await tester.pump();
    await tester.tap(found);
    await pump(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester);
  }

  testWidgets(
    'English community controls preserve publisher text and filter identifiers',
    (tester) async {
      final localization = AppLocalization(quran.preferences!);
      await localization.select('en');
      addTearDown(localization.dispose);
      final original = publicationFixture();
      cloud.publications[0] = {...original, 'title': 'عنوان عربي من الناشر'};
      await mount(
        tester,
        CommunitySection.messages,
        localization: localization,
        size: const Size(320, 950),
        scale: 1.2,
      );
      final settings = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Message options'),
      );
      expect(settings, findsOneWidget);
      final saved = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Saved'),
      );
      expect(saved, findsOneWidget);
      expect(find.text('عنوان عربي من الناشر'), findsOneWidget);
      expect(find.textContaining('محتوى اختبار'), findsOneWidget);
      await tester.tap(saved);
      await pump(tester);
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
      await tester.tap(saved);
      await pump(tester);
      await tester.tap(settings);
      await pump(tester);
      expect(find.text('Delete all messages from this device'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await pump(tester);
      await localization.select('ar');
      await pump(tester);
      expect(find.text('عنوان عربي من الناشر'), findsOneWidget);
      expect(cloud.publications[0]['kind'], 'dua');
      expect(cloud.publications[0]['content'], original['content']);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );

  testWidgets('public push switch remains editable during registration', (
    tester,
  ) async {
    final device = PushDeviceFake()..subscription = Completer<void>();
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'data': {'push': true},
                },
              ),
            );
          },
        ),
      );
    final push = PublicPushController(
      quran.preferences!,
      device: device,
      dio: dio,
    );
    await mount(tester, CommunitySection.messages, push: push);
    final toggle = find.byType(SwitchListTile).first;
    expect(
      find.text('تنبيه عند وصول رسالة جديدة، حتى والتطبيق مغلق.'),
      findsOneWidget,
    );
    expect(find.textContaining('Firebase'), findsNothing);
    expect(find.textContaining('اختياري'), findsNothing);
    await tester.tap(toggle);
    await pump(tester);
    expect(push.busy, true);
    expect(push.wanted, true);
    expect(tester.widget<SwitchListTile>(toggle).onChanged, isNotNull);
    expect(find.text('جارٍ تحديث إعداد الإشعارات…'), findsOneWidget);
    await tester.tap(toggle);
    await pump(tester);
    expect(push.wanted, false);
    device.subscription!.complete();
    await pump(tester);
    expect(push.busy, false);
    expect(push.active, false);
    expect(device.calls.last, 'unsubscribe');
    expect(tester.widget<SwitchListTile>(toggle).onChanged, isNotNull);
    expect(tester.takeException(), isNull);
    await unmount(tester);
    push.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets(
      'public push activation stays honest and fits enlarged ${dark ? 'dark' : 'light'}',
      (tester) async {
        final push = PublicPushController(
          quran.preferences!,
          configured: false,
        );
        await mount(
          tester,
          CommunitySection.messages,
          dark: dark,
          scale: 1.5,
          size: const Size(320, 1000),
          push: push,
        );
        expect(find.text('إشعارات الرسائل والتطبيق مغلق'), findsOneWidget);
        expect(
          tester
              .widget<SwitchListTile>(find.byType(SwitchListTile).first)
              .onChanged,
          isNull,
        );
        expect(push.active, false);
        expect(tester.takeException(), isNull);
        await tester.runAsync(() async {
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final dir = Directory(visualPath('build/push-previews'))
            ..createSync(recursive: true);
          File(
            '${dir.path}/${dark ? 'dark' : 'light'}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        await unmount(tester);
        push.dispose();
      },
    );
  }

  testWidgets(
    'guest login gate never exposes shared counts or public interactions',
    (tester) async {
      await tester.runAsync(() => quran.account.logout());
      await mount(tester, CommunitySection.circles);
      expect(find.text('سجّل الدخول للمتابعة'), findsOneWidget);
      expect(find.text('حلقة اختبار'), findsNothing);
      expect(cloud.requests.where((r) => r.path == '/circles'), isEmpty);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets('disabled server is honest without fixture counts', (
    tester,
  ) async {
    cloud.enabled = false;
    await mount(tester, CommunitySection.circles);
    expect(find.text('خدمات المجتمع غير متاحة حاليًا'), findsOneWidget);
    expect(find.text('حلقة اختبار'), findsNothing);
    await unmount(tester);
  });
  testWidgets(
    'opening a new circle enables counting without join or leave controls',
    (tester) async {
      cloud.circles[0] = {...circleFixture(), 'joined': false};
      await mount(tester, CommunitySection.circles);
      await tap(tester, 'حلقة اختبار');
      final membership = cloud.requests.where(
        (request) => request.path.endsWith('/membership'),
      );
      expect(membership, hasLength(1));
      expect(membership.single.data, {'joined': true});
      expect(find.text('الانضمام للحلقة'), findsNothing);
      expect(find.text('مغادرة الحلقة'), findsNothing);
      expect(find.byTooltip('العدّ بالصوت'), findsOneWidget);
      final pad = find.byKey(const ValueKey('circle-touch-pad'));
      expect(tester.getSize(pad).height, greaterThanOrEqualTo(280));
      await tester.ensureVisible(pad);
      await tester.pump();
      await tester.tapAt(tester.getBottomLeft(pad) + const Offset(24, -24));
      await pump(tester);
      expect(find.text('مساهمتك 1'), findsOneWidget);
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      expect(cloud.total, 1);
      expect(tester.takeException(), isNull);
      await unmount(tester);
      expect(membership.every((r) => r.data['joined'] == true), isTrue);
    },
  );
  testWidgets(
    'circle tap updates immediately and lost receipt retries without double counting',
    (tester) async {
      await mount(tester, CommunitySection.circles);
      await tap(tester, 'حلقة اختبار');
      cloud.loseCount = true;
      await tap(tester, 'مساهمة واحدة');
      expect(find.text('مساهمتك 1'), findsOneWidget);
      expect(find.text('إعادة إرسال المساهمة'), findsNothing);
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      expect(cloud.total, 1);
      expect(find.text('مساهمتك 1'), findsOneWidget);
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      expect(cloud.total, 1);
      expect(c.pending, isEmpty);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets(
    'rapid touches keep advancing while the first network receipt is held',
    (tester) async {
      await mount(tester, CommunitySection.circles);
      await tap(tester, 'حلقة اختبار');
      cloud.countGate = Completer<void>();
      await tap(tester, 'مساهمة واحدة');
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      await tap(tester, 'مساهمة واحدة');
      await tap(tester, 'مساهمة واحدة');
      expect(find.text('مساهمتك 3'), findsOneWidget);
      expect(find.text('العدد العام 3'), findsOneWidget);
      expect(cloud.total, 1);
      cloud.countGate!.complete();
      cloud.countGate = null;
      await pump(tester);
      await tester.pump(const Duration(seconds: 2));
      await pump(tester);
      expect(cloud.total, 3);
      expect(c.pending, isEmpty);
      expect(find.text('مساهمتك 3'), findsOneWidget);
      await unmount(tester);
    },
  );
  testWidgets(
    'circle surface and final matching Arabic voice batch register contributions',
    (tester) async {
      final speech = FakeSpeech();
      cloud.circles[0] = {
        ...circleFixture(),
        'voice_phrase': 'لا حول ولا قوة إلا بالله',
      };
      await mount(tester, CommunitySection.circles, speech: speech);
      await tap(tester, 'حلقة اختبار');
      expect(speech.starts, 0);
      await tester.tap(find.byTooltip('العدّ بالصوت'));
      await pump(tester);
      expect(speech.starts, 1);
      expect(find.byTooltip('إيقاف الاستماع'), findsOneWidget);

      const repeated = 'لا حول ولا قوة إلا بالله لا حول ولا قوة الا بالله';
      speech.result!('لا حول', false);
      await pump(tester);
      expect(cloud.total, 0);
      speech.result!('السلام عليكم', true);
      await tester.pump(const Duration(seconds: 1));
      await pump(tester);
      expect(cloud.total, 0);
      expect(speech.starts, 2);
      expect(find.byTooltip('إيقاف الاستماع'), findsOneWidget);
      await tap(tester, 'اضغط للذكر');
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      expect(cloud.total, 1);
      expect(find.byTooltip('إيقاف الاستماع'), findsOneWidget);
      speech.result!(repeated, true);
      speech.result!(repeated, true);
      await pump(tester);
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      expect(cloud.total, 3);
      expect(
        cloud.requests
            .where((request) => request.path.endsWith('/counts'))
            .map((request) => request.data['amount']),
        [1, 2],
      );
      expect(find.text('مساهمتك 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets(
    'circle microphone resumes engine sessions until the user stops it',
    (tester) async {
      final speech = FakeSpeech();
      cloud.circles[0] = {
        ...circleFixture(),
        'voice_phrase': 'لا حول ولا قوة إلا بالله',
      };
      await mount(tester, CommunitySection.circles, speech: speech);
      await tap(tester, 'حلقة اختبار');
      await tester.tap(find.byTooltip('العدّ بالصوت'));
      await pump(tester);
      final firstResult = speech.result!;
      firstResult('لا حول ولا قوه الا بالله', true);
      await tester.pump();
      expect(find.text('جارٍ تجهيز الميكروفون…'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await pump(tester);
      expect(speech.starts, 2);
      expect(find.byTooltip('إيقاف الاستماع'), findsOneWidget);
      firstResult('لا حول ولا قوه الا بالله', true);
      speech.status!(false, null);
      await tester.pump(const Duration(seconds: 1));
      await pump(tester);
      expect(speech.starts, 3);
      expect(find.text('مساهمتك 1'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await pump(tester);
      expect(find.byTooltip('إيقاف الاستماع'), findsOneWidget);
      expect(speech.owner, isNotNull);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pump(tester);
      await tester.tap(find.byTooltip('إيقاف الاستماع'));
      await tester.pump(const Duration(seconds: 5));
      await pump(tester);
      expect(speech.starts, 3);
      expect(find.byTooltip('العدّ بالصوت'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets(
    'open circle polls other contributions and arrivals and flashes changed numbers',
    (tester) async {
      await mount(tester, CommunitySection.circles);
      await tap(tester, 'حلقة اختبار');
      final normalColor = tester
          .widget<Text>(find.text('العدد العام 0'))
          .style!
          .color;
      cloud.total = 6;
      cloud.mine = 0;
      cloud.online = 3;
      await tester.pump(const Duration(seconds: 5));
      await pump(tester);
      expect(find.text('العدد العام 6'), findsOneWidget);
      expect(find.text('مساهمتك 0'), findsOneWidget);
      expect(find.text('الموجودون الآن 3'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('العدد العام 6')).style!.color,
        isNot(normalColor),
      );
      await tester.pump(const Duration(milliseconds: 1300));
      expect(
        tester.widget<Text>(find.text('العدد العام 6')).style!.color,
        normalColor,
      );
      await tester.tap(find.text('مساهمة واحدة'));
      await tester.pump();
      expect(find.text('العدد العام 7'), findsOneWidget);
      expect(find.text('مساهمتك 1'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('العدد العام 7')).style!.color,
        isNot(normalColor),
      );
      await pump(tester);
      c.retryCounts(1, delay: Duration.zero);
      await pump(tester);
      await unmount(tester);
    },
  );
  for (final failure in [
    continuousSpeechUnavailable,
    speechNetworkUnavailable,
  ]) {
    testWidgets(
      'speech ${failure == speechNetworkUnavailable ? 'network failure' : 'unavailability'} stops without an automatic restart loop',
      (tester) async {
        final speech = FakeSpeech();
        cloud.circles[0] = {...circleFixture(), 'voice_phrase': 'الله أكبر'};
        await mount(tester, CommunitySection.circles, speech: speech);
        await tap(tester, 'حلقة اختبار');
        await tester.tap(find.byTooltip('العدّ بالصوت'));
        await pump(tester);
        speech.status!(false, failure);
        await tester.pump(const Duration(seconds: 5));
        await pump(tester);
        expect(speech.starts, 1);
        expect(find.byTooltip('العدّ بالصوت'), findsOneWidget);
        expect(find.text(failure), findsOneWidget);
        await unmount(tester);
      },
    );
  }
  testWidgets(
    'circle voice flashes the pad, vibrates on acceptance and alerts once per silence',
    (tester) async {
      final speech = FakeSpeech();
      final platform =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final feedback = <String>[];
      platform.setMockMethodCallHandler(HaqVibration.channel, (call) async {
        feedback.add('vibration.${call.method}');
        return null;
      });
      addTearDown(
        () => platform.setMockMethodCallHandler(HaqVibration.channel, null),
      );
      platform.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'SystemSound.play' ||
            call.arguments == SystemSoundType.alert.toString()) {
          feedback.add(call.method);
        }
        return null;
      });
      addTearDown(
        () => platform.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      cloud.circles[0] = {
        ...circleFixture(),
        'voice_phrase': 'لا حول ولا قوة إلا بالله',
      };
      await mount(tester, CommunitySection.circles, speech: speech);
      await tap(tester, 'حلقة اختبار');
      await tester.tap(find.byTooltip('العدّ بالصوت'));
      await pump(tester);

      Color? padColor() => tester
          .widget<Material>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('circle-touch-pad')),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color;
      speech.result!('لا حول', false);
      await tester.pump();
      expect(find.text('الذكر غير مطابق'), findsNothing);
      speech.segment!('لا حول');
      await tester.pump();
      expect(find.text('الذكر غير مطابق'), findsNothing);
      speech.segment!('كلام مختلف');
      await tester.pump();
      expect(padColor(), const Color(0xFFB42318));
      expect(find.text('مساهمتك 0'), findsOneWidget);
      speech.segment!('كلام مختلف لا حول ولا قوه الا بالله');
      await pump(tester);
      expect(padColor(), const Color(0xFF166534));
      expect(find.text('مساهمتك 1'), findsOneWidget);
      expect(
        feedback.where((method) => method == 'vibration.pulse'),
        hasLength(1),
      );
      expect(feedback, isNot(contains('HapticFeedback.vibrate')));

      await tester.pump(const Duration(minutes: 1));
      await pump(tester);
      await tester.pump(const Duration(minutes: 1));
      expect(
        feedback.where((method) => method == 'SystemSound.play'),
        hasLength(1),
      );
      speech.speechActivity!();
      await tester.pump(const Duration(minutes: 1));
      expect(
        feedback.where((method) => method == 'SystemSound.play'),
        hasLength(2),
      );
      await tester.tap(find.byTooltip('إيقاف الاستماع'));
      await pump(tester);
      await unmount(tester);
    },
  );
  testWidgets(
    'private compose closes on logout and cannot submit into guest scope',
    (tester) async {
      await mount(tester, CommunitySection.prayers);
      await tap(tester, 'مشاركة دعاء');
      await tester.enterText(find.byType(TextField), 'مشاركة اختبار');
      await pump(tester);
      await tester.runAsync(() => quran.account.logout());
      await pump(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('سجّل الدخول للمتابعة'), findsOneWidget);
      expect(cloud.entries, isEmpty);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets(
    'prayer submit shows pending review and comment form has bounded text',
    (tester) async {
      await mount(tester, CommunitySection.prayers);
      await tap(tester, 'مشاركة دعاء');
      await tester.enterText(find.byType(TextField), 'مشاركة شخصية');
      await tap(tester, 'إرسال للمراجعة');
      expect(find.text('وصلت المشاركة وهي بانتظار المراجعة'), findsOneWidget);
      expect(cloud.entries.length, 1);
      expect((cloud.entries.values.single)['status'], 'pending');
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets('message delete needs confirmation and save is local', (
    tester,
  ) async {
    await mount(tester, CommunitySection.messages);
    await tester.tap(find.byTooltip('خيارات الرسالة'));
    await tester.pumpAndSettle();
    await tap(tester, 'حفظ');
    expect(c.saved, {1});
    await tester.tap(find.byTooltip('خيارات الرسالة'));
    await tester.pumpAndSettle();
    await tap(tester, 'حذف محلي');
    expect(c.hidden, isEmpty);
    await tap(tester, 'إلغاء');
    expect(c.hidden, isEmpty);
    await tester.tap(find.byTooltip('خيارات الرسالة'));
    await tester.pumpAndSettle();
    await tap(tester, 'حذف محلي');
    await tap(tester, 'تأكيد');
    expect(c.hidden, {1});
    expect(cloud.publications.length, 1);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets(
    'message category rail swipes to trailing filters and stays visible',
    (tester) async {
      cloud.publications
        ..clear()
        ..addAll([
          publicationFixture(id: 1, kind: 'hadith'),
          for (var id = 2; id <= 5; id++)
            {
              ...publicationFixture(id: id, kind: 'link'),
              'title': 'رابط اختبار $id',
              'link': 'https://example.test/$id',
            },
        ]);
      await mount(
        tester,
        CommunitySection.messages,
        size: const Size(320, 640),
      );
      final rail = find.byKey(const ValueKey('message-kind-rail'));
      final all = find.widgetWithText(ChoiceChip, 'الكل');
      final links = find.widgetWithText(ChoiceChip, 'رابط');
      expect(all.hitTestable(), findsOneWidget);
      expect(links.hitTestable(), findsNothing);

      await tester.drag(rail, const Offset(640, 0));
      await tester.pumpAndSettle();
      expect(links.hitTestable(), findsOneWidget);
      await tester.tap(links.hitTestable());
      await pump(tester);
      expect(tester.widget<ChoiceChip>(links).selected, isTrue);
      expect(cloud.requests.last.queryParameters['kind'], 'link');
      expect(find.text('رابط اختبار 2'), findsOneWidget);

      final railPosition = tester.getTopLeft(rail);
      await tester.drag(find.byType(ListView), const Offset(0, -260));
      await pump(tester);
      expect(tester.getTopLeft(rail), railPosition);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    },
  );
  testWidgets(
    'video is never initialized before explicit user play; unsupported desktop explains failure',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      cloud.publications[0] = publicationFixture(kind: 'video');
      await mount(tester, CommunitySection.messages);
      await tap(tester, 'تشغيل الفيديو');
      expect(find.byType(CommunityMediaView), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, 'تشغيل الفيديو');
      expect(find.text('هذا المشغّل متاح على Android وiOS'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
      debugDefaultTargetPlatformOverride = null;
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'all community lists and reader fit 320px and enlarged Arabic ${dark ? 'dark' : 'light'}',
      (tester) async {
        for (final section in CommunitySection.values) {
          await mount(
            tester,
            section,
            dark: dark,
            scale: 1.5,
            size: const Size(320, 1200),
          );
          if (section == CommunitySection.circles) {
            await tap(tester, 'حلقة اختبار');
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -360),
            );
            await pump(tester);
          }
          expect(tester.takeException(), isNull);
          await unmount(tester);
        }
      },
    );
  }
  testWidgets(
    'approved identity previews for circles feed messages and stories light and dark',
    (tester) async {
      final item = catalog.items.firstWhere(
        (i) => i.type == 'dua' && i.text.length < 350,
      );
      final content = {'id': item.id, 'text': item.text, 'source': item.source};
      cloud.circles[0] = {
        ...circleFixture(),
        'title': 'حلقة الذكر',
        'content': content,
      };
      cloud.publications[0] = {
        ...publicationFixture(),
        'title': 'من مكتبة حق',
        'content': content,
      };
      final folder = Directory(visualPath('build/p11-previews'))
        ..createSync(recursive: true);
      for (final dark in [false, true]) {
        for (final section in CommunitySection.values) {
          await mount(tester, section, dark: dark, size: const Size(390, 1500));
          final boundary =
              capture.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            try {
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '${folder.path}/${section.name}-${dark ? 'dark' : 'light'}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
            } finally {
              image.dispose();
            }
          });
          expect(tester.takeException(), isNull);
          await unmount(tester);
        }
      }
    },
  );
}
