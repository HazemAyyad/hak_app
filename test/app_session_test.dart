import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:haq_app/main.dart';
import 'package:haq_app/app_appearance.dart';
import 'package:haq_app/core/localization/app_localization.dart';
import 'package:haq_app/features/admin/presentation/admin_page.dart';
import 'package:haq_app/features/admin/presentation/admin_translation_exchange_page.dart';
import 'package:haq_app/features/association/presentation/association_home.dart';
import 'package:haq_app/features/association/presentation/association_permissions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:haq_app/features/account/data/app_session.dart';
import 'package:haq_app/features/quran/data/quran_controller.dart';
import 'package:haq_app/features/quran/data/quran_repository.dart';
import 'package:haq_app/features/quran/data/quran_sync.dart';
import 'package:haq_app/features/quran/presentation/quran_account.dart';
import 'quran_media_test.dart' show StubHttp;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranController quran;
  late AppSession session;
  var admin = false, beneficiary = false, deny = false;
  var locationRequired = false;
  var publicEligibility = false;
  var conflict = false, rootOwnsSession = false;
  var invalidLogin = false;
  var offlineRefresh = false;
  final requests = <RequestOptions>[];
  final languageRows = <Map<String, dynamic>>[];
  var permissions = <String>['admin.enter', 'translations.edit'];
  var rejectContentPublish = false;
  var sourceLinks = false;
  var sourceNames = false, translationFootnotes = false;
  var settingsRevision = 0;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    admin = false;
    beneficiary = false;
    locationRequired = false;
    publicEligibility = false;
    deny = false;
    conflict = false;
    invalidLogin = false;
    offlineRefresh = false;
    rootOwnsSession = false;
    requests.clear();
    languageRows.clear();
    permissions = ['admin.enter', 'translations.edit'];
    rejectContentPublish = false;
    sourceLinks = false;
    sourceNames = false;
    translationFootnotes = false;
    settingsRevision = 0;
    final personal = Dio(BaseOptions(baseUrl: 'https://backend.test/api/v1'))
      ..httpClientAdapter = StubHttp(
        (request) => ResponseBody.fromString(
          jsonEncode({
            'data': request.path == '/quran/sync'
                ? {
                    'entities': {},
                    'acknowledged': [],
                    'conflicts': [],
                    'revision': 0,
                  }
                : {},
          }),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        ),
      );
    quran = QuranController(
      preferences: await SharedPreferences.getInstance(),
      initialRepository: QuranRepository.fromJson(
        jsonDecode(File('assets/quran/quran.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
      accountFactory: (c) => QuranAccount(c, dio: personal),
    );
    await quran.load();
    final dio = Dio(BaseOptions(baseUrl: 'https://backend.test/api/v2'))
      ..httpClientAdapter = StubHttp((request) {
        requests.add(request);
        if (offlineRefresh && request.path == '/account/session') {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.connectionError,
          );
        }
        if (invalidLogin && request.path == '/account/login') {
          return ResponseBody.fromString(
            jsonEncode({
              'errors': {
                'email': ['invalid_credentials'],
              },
            }),
            422,
            headers: {
              'content-type': ['application/json'],
            },
          );
        }
        if (rejectContentPublish && request.path.endsWith('/publish')) {
          return ResponseBody.fromString(
            jsonEncode({
              'errors': {
                'locale': ['reviewed_content_required'],
              },
            }),
            422,
            headers: {
              'content-type': ['application/json'],
            },
          );
        }
        if (conflict && request.method == 'PUT') {
          return ResponseBody.fromString(
            '{}',
            409,
            headers: {
              'content-type': ['application/json'],
            },
          );
        }
        if (deny) {
          return ResponseBody.fromString(
            '{}',
            403,
            headers: {
              'content-type': ['application/json'],
            },
          );
        }
        final account = {
          'id': 4,
          'name': 'Test',
          'areas': ['association'],
          'account_type': 'association',
          'beneficiary_access': beneficiary && !locationRequired,
          'beneficiary_location_required': locationRequired,
          'admin_access': admin,
          'permissions': admin ? permissions : [],
        };
        final Object data;
        if (request.path == '/account/login') {
          data = {'token': 'root-token', 'account': account};
        } else if (request.path == '/account/session') {
          data = account;
        } else if (request.path == '/account/association-location') {
          locationRequired = false;
          data = {
            ...account,
            'beneficiary_access': true,
            'beneficiary_location_required': false,
          };
        } else if (request.path == '/account/association-eligibility') {
          data = {'eligible': publicEligibility, 'location_required': false};
        } else if (request.path == '/admin/session') {
          data = {
            'token': 'admin-token',
            'expires_at': DateTime.now()
                .add(const Duration(minutes: 30))
                .toIso8601String(),
            'permissions': permissions,
          };
        } else if (request.path.endsWith('/translations/import')) {
          data = {
            'count': 1,
            'dry_run': (request.data as Map)['dry_run'],
            'status': 'draft',
          };
        } else if (request.path == '/admin/settings') {
          if (request.method == 'PUT') {
            expect((request.data as Map)['revision'], settingsRevision);
            final update = request.data as Map;
            if (update.containsKey('show_translation_source_links')) {
              sourceLinks = update['show_translation_source_links'] == true;
            }
            if (update.containsKey('show_translation_source_names')) {
              sourceNames = update['show_translation_source_names'] == true;
            }
            if (update.containsKey('show_translation_footnotes')) {
              translationFootnotes =
                  update['show_translation_footnotes'] == true;
            }
            settingsRevision++;
          }
          data = {
            'show_translation_source_links': sourceLinks,
            'show_translation_source_names': sourceNames,
            'show_translation_footnotes': translationFootnotes,
            'revision': settingsRevision,
          };
        } else if (request.path == '/admin/languages') {
          data = languageRows;
        } else {
          data = <String, dynamic>{};
        }
        return ResponseBody.fromString(
          jsonEncode({'data': data}),
          200,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });
    session = AppSession(quran.account, dio: dio);
    await session.initialize();
  });
  tearDown(() {
    if (!rootOwnsSession) session.dispose();
    quran.dispose();
  });

  test(
    'invalid email credentials have a clear error without creating a session',
    () async {
      invalidLogin = true;
      expect(
        await session.login('reader@example.test', 'wrong-password'),
        isFalse,
      );
      expect(session.error, 'account.invalidCredentials');
      expect(
        requests
            .singleWhere((r) => r.path == '/account/login')
            .headers['Accept'],
        'application/json',
      );
      expect(session.profile, isNull);
      expect(quran.account.profile, isNull);
    },
  );

  testWidgets(
    'administrator changes source visibility through app settings and failed writes do not enable it',
    (tester) async {
      admin = true;
      permissions = ['admin.enter', 'languages.manage'];
      await tester.runAsync(
        () => session.login('test@example.test', 'password'),
      );
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: MaterialApp(home: AdminAppSettingsPage(session: session)),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('admin-show-source-links'));
      expect(tester.widget<SwitchListTile>(toggle).value, false);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(sourceLinks, true);
      expect(localization.showSourceLinks, true);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(sourceLinks, false);
      expect(localization.showSourceLinks, false);
      final names = find.byKey(const ValueKey('admin-show-source-names'));
      final footnotes = find.byKey(
        const ValueKey('admin-show-translation-footnotes'),
      );
      await tester.tap(names);
      await tester.pumpAndSettle();
      expect(localization.showSourceNames, true);
      expect(localization.showTranslationFootnotes, false);
      await tester.tap(footnotes);
      await tester.pumpAndSettle();
      expect(localization.showSourceNames, true);
      expect(localization.showTranslationFootnotes, true);
      expect(localization.showSourceLinks, false);
      deny = true;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(sourceLinks, false);
      expect(localization.showSourceLinks, false);
      expect(find.text(localization.text('admin.denied')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      localization.dispose();
    },
  );

  test(
    'association-only user does not become a religious sync account or an administrator',
    () async {
      expect(await session.login('test@example.test', 'password'), true);
      expect(session.areas, ['association']);
      expect(session.admin, false);
      expect(quran.account.profile, isNull);
      expect(quran.account.token, isNull);
      await expectLater(
        session.adminRequest('GET', 'languages'),
        throwsStateError,
      );
    },
  );

  test(
    'admin receives a separate short session and loses access immediately on rejection',
    () async {
      admin = true;
      expect(await session.login('test@example.test', 'password'), true);
      expect(session.admin, true);
      await session.adminRequest('GET', 'languages');
      expect(
        requests
            .firstWhere((r) => r.path == '/admin/session')
            .headers['Authorization'],
        'Bearer root-token',
      );
      expect(
        requests
            .firstWhere((r) => r.path == '/admin/languages')
            .headers['Authorization'],
        'Bearer admin-token',
      );
      deny = true;
      await expectLater(
        session.adminRequest('GET', 'languages'),
        throwsA(isA<DioException>()),
      );
      expect(session.admin, false);
      expect(quran.account.token, isNull);
    },
  );

  test('unverified cached role never authorizes administration', () async {
    admin = true;
    await session.login('test@example.test', 'password');
    session.verified = false;
    expect(session.admin, false);
    await expectLater(
      session.adminRequest('GET', 'languages'),
      throwsStateError,
    );
  });

  test(
    'verified association access survives network refresh failure and is revoked on denial',
    () async {
      admin = true;
      permissions = [
        'admin.enter',
        'association.enter',
        'association.attendance.scan',
      ];
      await session.login('test@example.test', 'password');
      expect(session.can('association.attendance.scan'), true);
      offlineRefresh = true;
      await session.refresh();
      expect(session.verified, true);
      expect(session.can('association.attendance.scan'), true);

      session.verified = false;
      await session.refresh();
      expect(session.admin, false);

      offlineRefresh = false;
      await session.refresh();
      expect(session.admin, true);
      deny = true;
      await session.refresh();
      expect(session.verified, false);
      expect(session.permissions, isEmpty);
    },
  );

  test(
    'simultaneous administrative reads exchange the short session only once',
    () async {
      admin = true;
      await session.login('test@example.test', 'password');
      await Future.wait([
        session.adminRequest('GET', 'languages'),
        session.adminRequest('GET', 'languages'),
      ]);
      expect(
        requests.where((request) => request.path == '/admin/session').length,
        1,
      );
    },
  );

  test(
    'logout clears aggregate secrets without moving Quran guest data',
    () async {
      quran.toggleFavorite('2:3');
      await session.login('test@example.test', 'password');
      await session.logout();
      expect(session.profile, isNull);
      expect(session.permissions, isEmpty);
      expect(
        await const FlutterSecureStorage().read(key: AppSession.storageKey),
        isNull,
      );
      expect(quran.favorites.containsKey('2:3'), true);
    },
  );

  test('location verification reuses the existing device permission', () async {
    beneficiary = true;
    locationRequired = true;
    const channel = MethodChannel('com.haqfoundation.haq_app/prayer');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var granted = false;
    var locationRequests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status')
        return {'permission': granted, 'enabled': true};
      if (call.method == 'requestLocation') {
        locationRequests++;
        return {
          'lat': 31.5,
          'lng': 34.5,
          'accuracy': 10.0,
          'measured': DateTime.now().millisecondsSinceEpoch,
        };
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await session.login('test@example.test', 'password');
    expect(await verifyAssociationLocationIfGranted(session), isFalse);
    expect(locationRequests, 0);
    granted = true;
    expect(await verifyAssociationLocationIfGranted(session), isTrue);
    expect(locationRequests, 1);
    expect(session.beneficiary, isTrue);
    expect(await verifyAssociationLocationIfGranted(session), isTrue);
    expect(locationRequests, 1);
  });

  testWidgets('registration and recovery appear only when eligible', (
    tester,
  ) async {
    final appearance = AppAppearance(await SharedPreferences.getInstance());
    addTearDown(appearance.dispose);
    Future<void> openAccount(Key key) async {
      await tester.pumpWidget(
        AppearanceScope(
          controller: appearance,
          child: MaterialApp(
            home: Scaffold(
              body: QuranAccountPage(
                key: key,
                controller: quran,
                appSession: session,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await openAccount(const ValueKey('outside'));
    expect(find.text('First-time beneficiary registration'), findsNothing);
    expect(find.text('Recover beneficiary account'), findsNothing);
    publicEligibility = true;
    await openAccount(const ValueKey('inside'));
    expect(find.text('First-time beneficiary registration'), findsOneWidget);
    expect(find.text('Recover beneficiary account'), findsOneWidget);
  });

  testWidgets(
    'beneficiary can sign out from association services and the account page',
    (tester) async {
      beneficiary = true;
      rootOwnsSession = true;
      final appearance = AppAppearance(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        HaqApp(
          showStartup: false,
          appearance: appearance,
          quranController: quran,
          appSessionFactory: (_) => session,
        ),
      );
      await tester.pumpAndSettle();

      Future<void> signIn() async {
        await tester.runAsync(
          () => session.login('test@example.test', 'password'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AssociationHome), findsOneWidget);
      }

      Future<void> signOut() async {
        final button = find.widgetWithIcon(FilledButton, Icons.logout);
        if (find.byType(AssociationHome).evaluate().isNotEmpty) {
          await tester.scrollUntilVisible(
            button,
            250,
            scrollable: find
                .descendant(
                  of: find.byType(AssociationHome),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        expect(button, findsOneWidget);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final complete = Completer<void>();
          void onSession() {
            if (!session.busy && !complete.isCompleted) complete.complete();
          }

          session.addListener(onSession);
          try {
            await tester.tap(button);
            await complete.future.timeout(const Duration(seconds: 5));
          } finally {
            session.removeListener(onSession);
          }
        });
        await tester.pumpAndSettle();
        expect(session.profile, isNull);
        expect(find.byType(AssociationHome), findsNothing);
      }

      await signIn();
      await signOut();
      expect(find.byType(HomePage), findsOneWidget);

      await signIn();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final navigator = Navigator.of(tester.element(find.byType(HomePage)));
      unawaited(
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) =>
                QuranAccountPage(controller: quran, appSession: session),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await signOut();
      expect(find.widgetWithIcon(FilledButton, Icons.login), findsOneWidget);
      expect(requests.where((r) => r.path == '/account/logout'), hasLength(2));
    },
  );

  testWidgets(
    'administrator enters the in-app dashboard once and can return to the app',
    (tester) async {
      admin = true;
      rootOwnsSession = true;
      final appearance = AppAppearance(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        HaqApp(
          showStartup: false,
          appearance: appearance,
          quranController: quran,
          appSessionFactory: (_) => session,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('الحساب'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      await tester.enterText(fields.at(0), 'test@example.test');
      await tester.enterText(fields.at(1), 'password');
      final signIn = find.widgetWithIcon(FilledButton, Icons.login);
      await tester.ensureVisible(signIn);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final complete = Completer<void>();
        void onSession() {
          if (!session.busy && !complete.isCompleted) complete.complete();
        }

        session.addListener(onSession);
        try {
          await tester.tap(signIn);
          await complete.future.timeout(const Duration(seconds: 5));
        } finally {
          session.removeListener(onSession);
        }
      });
      final login = requests.singleWhere((r) => r.path == '/account/login');
      expect((login.data as Map).containsKey('provider'), isFalse);
      expect(session.admin, true);
      await tester.pumpAndSettle();
      expect(find.byType(AdminPage), findsOneWidget);
      expect(find.byKey(const ValueKey('haq-bottom-navigation')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('admin-open-haq')));
      await tester.pumpAndSettle();
      expect(find.byType(AdminPage), findsNothing);
      await tester.runAsync(session.refresh);
      await tester.pumpAndSettle();
      expect(find.byType(AdminPage), findsNothing);
      expect(find.byType(HomePage), findsOneWidget);
      await tester.tap(find.byTooltip('الحساب'));
      await tester.pumpAndSettle();
      expect(find.text('ملفي لدى الجمعية ورمزي'), findsNothing);
      final openAdmin = find.widgetWithIcon(
        ListTile,
        Icons.admin_panel_settings_outlined,
      );
      await tester.ensureVisible(openAdmin);
      await tester.pumpAndSettle();
      await tester.tap(openAdmin);
      await tester.pumpAndSettle();
      expect(find.byType(AdminPage), findsOneWidget);
      expect(find.byKey(const ValueKey('haq-bottom-navigation')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      appearance.dispose();
    },
  );

  testWidgets(
    'content-only publication is explicit and reports missing reviewed content without publishing the interface',
    (tester) async {
      admin = true;
      permissions.add('publish');
      languageRows.add({
        'locale': 'tr',
        'name': 'Türkçe',
        'revision': 1,
        'reviewed': 0,
        'total': 10,
        'release_id': null,
        'ui_release_id': null,
        'interface_ready': false,
      });
      rejectContentPublish = true;
      await tester.runAsync(
        () => session.login('test@example.test', 'password'),
      );
      await tester.runAsync(() => session.adminRequest('GET', 'languages'));
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: MaterialApp(home: AdminLanguagesPage(session: session)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A complete interface release is not available yet'),
        findsOneWidget,
      );
      Future<void> publish() async {
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Publish content only'));
        await tester.pumpAndSettle();
        expect(
          find.text(localization.text('admin.publishContentConfirm')),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
        await tester.pumpAndSettle();
      }

      expect(
        requests.where((request) => request.path.endsWith('/publish')),
        isEmpty,
      );
      await publish();
      expect(
        find.text(localization.text('admin.reviewedContentRequired')),
        findsOneWidget,
      );
      rejectContentPublish = false;
      await publish();
      final sent = requests
          .where((request) => request.path.endsWith('/publish'))
          .toList();
      expect(sent, hasLength(2));
      for (final request in sent) {
        expect(request.data, {'revision': 1, 'content_only': true});
      }
      expect(
        find.text('A complete interface release is not available yet'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'batch import requires preview of the current document and saves drafts without publishing',
    (tester) async {
      admin = true;
      await tester.runAsync(
        () => session.login('test@example.test', 'password'),
      );
      await tester.runAsync(() => session.adminRequest('GET', 'languages'));
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      addTearDown(localization.dispose);
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: MaterialApp(
            home: AdminTranslationExchangePage(
              session: session,
              locale: 'en',
              kind: 'ui',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final document = jsonEncode({
        'format': 'haq.translation.exchange',
        'schema': 1,
        'locale': 'en',
        'records': [
          {'key': 'ui/nav.home', 'revision': 1, 'value': 'Start'},
        ],
      });
      await tester.enterText(find.byType(TextField), document);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Validate batch'));
      await tester.tap(find.text('Validate batch'));
      await tester.pumpAndSettle();
      expect(
        requests.any((r) => r.path.endsWith('/translations/import')),
        true,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data)
            .join(' | '),
      );
      expect(requests.last.data['dry_run'], true);
      expect(find.textContaining('Valid batch: 1'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '$document ');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save batch as drafts'),
            )
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text('Validate batch'));
      await tester.tap(find.text('Validate batch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save batch as drafts'));
      await tester.pumpAndSettle();
      expect(requests.last.data['dry_run'], false);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      expect(requests.any((r) => r.path.endsWith('/publish')), false);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'editor retains a conflicting draft; logout immediately hides private editor content',
    (tester) async {
      admin = true;
      conflict = true;
      await tester.runAsync(
        () => session.login('test@example.test', 'password'),
      );
      final localization = AppLocalization(
        await SharedPreferences.getInstance(),
      );
      await localization.select('en');
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        LocalizationScope(
          controller: localization,
          child: MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.2)),
              child: child!,
            ),
            home: AdminEditorPage(
              session: session,
              locale: 'en',
              row: {
                'kind': 'ui',
                'key': 'ui/nav.home',
                'original': 'الرئيسية',
                'value': 'Home',
                'revision': 1,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'My unsaved translation');
      await tester.ensureVisible(find.text('Save draft'));
      await tester.tap(find.text('Save draft'));
      await tester.pumpAndSettle();
      expect(find.text(localization.text('admin.conflict')), findsOneWidget);
      expect(find.text('My unsaved translation'), findsOneWidget);
      await tester.runAsync(() => session.logout());
      await tester.pumpAndSettle();
      expect(find.text('My unsaved translation'), findsNothing);
      expect(find.text(localization.text('admin.denied')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      localization.dispose();
    },
  );
}
